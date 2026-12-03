# Safe Case Review

A serverless approval workflow on AWS, rebuilt from a real one. At the graduate business school where I work, international students apply for Curricular Practical Training (CPT) authorization, staff review each application, and an approval has to reach the student information system (SIS). This project rebuilds that workflow on AWS with **synthetic data only**, with the guardrails I'd want in production: a tamper-proof audit trail, least-privilege IAM, idempotent downstream sync, and alarms that fire before anyone has to ask.

**Live demo:** https://d22seqhf4j4pba.cloudfront.net (demo accounts on request)

**Stack:** Terraform · AWS Lambda (TypeScript, esbuild) · Step Functions · DynamoDB · S3 Object Lock · Cognito · EventBridge · SQS · CloudFront · CloudWatch · SNS · React + Vite

## What it does

1. A student signs in and submits a CPT application (course, employer, job title, dates, hours per week).
2. A Step Functions workflow records the submission in an Object Lock audit bucket, then **pauses** until a staff member decides.
3. A staff reviewer sees the queue, approves or denies with a note, and the workflow resumes.
4. On approval, the workflow publishes a `CaseApproved` event, generates an approval letter PDF, and audits each step.
5. The event flows through SQS to an SIS sync function that writes to a mock SIS. Failed writes are retried and alarmed, and they can be redriven.
6. If no one decides within the review window, the case is marked **EXPIRED** and audited.

## Architecture

**Requests and the workflow**

```mermaid
flowchart TB
    B[Browser]
    CF[CloudFront + S3<br/>static site]
    COG[Cognito<br/>student / staff groups]

    subgraph API["Lambda function URLs (token verified in code)"]
        SUB[submit-case]
        LIST[list-cases]
        DEC[decide-case]
    end

    SF[Step Functions<br/>case-review]
    WA[write-audit]
    PDF[generate-approval-pdf]
    DDB[(DynamoDB<br/>cases + history)]
    AUD[(S3 audit<br/>Object Lock COMPLIANCE)]
    DOCS[(S3 documents)]
    EB{{EventBridge<br/>CaseApproved}}

    B --> CF
    B -- PKCE sign-in --> COG
    B -- access token --> API

    SUB -- "case + first event (one transaction)" --> DDB
    SUB -- "StartExecution (name = case ID)" --> SF
    LIST -- read --> DDB
    DEC -- SendTaskSuccess --> SF

    SF -- "pause with token, record decision" --> DDB
    SF --> WA -- only writer allowed --> AUD
    SF --> PDF --> DOCS
    SF -- on approval --> EB
```

**SIS sync and alerting**

```mermaid
flowchart LR
    EB{{EventBridge}} --> Q[[SQS]] --> SYNC[sync-to-sis] --> SIS[mock SIS<br/>outage switch in SSM]
    Q -- after 3 receives --> DLQ[[DLQ]]
    SYNC -- read case --> DDB[(DynamoDB)]
    SYNC --> WA[write-audit]

    DLQ -. depth alarm .-> CW[CloudWatch alarms]
    SYNC -. failed-attempt metric .-> CW
    SF[Step Functions] -. failed executions .-> CW
    CW --> SNS[SNS] --> MAIL[Email]
```

### The workflow

```mermaid
stateDiagram-v2
    [*] --> AuditSubmitted
    AuditSubmitted --> AwaitDecision
    AwaitDecision --> RecordDecision: staff decision (SendTaskSuccess)
    AwaitDecision --> MarkExpired: review window times out
    RecordDecision --> AddDecisionEvent
    AddDecisionEvent --> AuditDecision
    AuditDecision --> PublishCaseApproved: APPROVED
    AuditDecision --> Denied: DENIED
    PublishCaseApproved --> GenerateApprovalPdf
    GenerateApprovalPdf --> AttachApprovalPdf
    GenerateApprovalPdf --> ApprovalPdfFailed: error after retries
    AttachApprovalPdf --> AuditApprovalPdf
    AuditApprovalPdf --> Approved
    MarkExpired --> AuditExpired
    AuditExpired --> Expired
    Approved --> [*]
    Denied --> [*]
    Expired --> [*]
    ApprovalPdfFailed --> [*]
```

The pause is a single state: `AwaitDecision` uses the `aws-sdk:dynamodb:updateItem.waitForTaskToken` integration. In one step, it moves the case to `PENDING_REVIEW` and stores the callback token on the case record, so no Lambda is needed just to hand off the token. When staff decide, `decide-case` reads the token from the case and calls `SendTaskSuccess`. The workflow is a Standard workflow because Express workflows can't wait for a callback.

## Security design

**Identity and authorization**
- Cognito user pool with `student` and `staff` groups; the frontend signs in with a hand-written PKCE flow (no client secret in the browser).
- Lambda function URLs use auth type `NONE` because each handler verifies the Cognito access token and group itself. Function URLs don't support Cognito authorizers, and this keeps the project off API Gateway.
- A student's name and email come from Cognito on the server, never from the request body.

**Least privilege**
- Each Lambda has its own role scoped to the specific table, bucket, queue, or parameter it uses.
- The workflow role can touch one table, one event bus, and two functions. Only state machines in this account can assume it (`aws:SourceAccount` condition).
- The only `"*"` resource in the repo is `states:SendTaskSuccess`, which has no resource-level permissions in IAM.

**Tamper-proof audit trail**
- The audit bucket uses S3 Object Lock in **COMPLIANCE** mode (7-day retention in the demo). No one, including the account root, can delete or overwrite an audit record before retention ends.
- A bucket policy also denies deletes outright, and denies writes from every principal except the write-audit role. The workflow can't write audit records directly; it has to go through `write-audit`.

**Integrity of the workflow**
- `submit-case` writes the case and its first history event in one DynamoDB transaction, then starts the execution **named after the case ID**. A case can never get two workflows, and retrying a failed start is safe.
- Status transitions are guarded by DynamoDB condition expressions (`SUBMITTED` to `PENDING_REVIEW` to a decision), so a stale or replayed decision can't overwrite a newer state.
- Denials require a reviewer note, and approval letters are only reachable through 5-minute presigned links.
- Start dates are checked against the institution's calendar day (Pacific time), not UTC, because CPT can't be authorized retroactively.

**Downstream sync**
- `CaseApproved` is a thin event (case ID and timestamp only); the consumer reads details from DynamoDB, so the event bus never carries student data.
- The mock SIS is idempotent, so a redelivered or redriven message can't create a duplicate record.

**Static analysis**
- Checkov: 0 failed checks. Every skipped check (89) carries an inline `#checkov:skip` comment explaining why it doesn't apply or what was traded off.

## Failure handling and observability

| Failure | What happens | How it surfaces |
|---|---|---|
| SIS is down | SQS retries; after 3 receives the message moves to the DLQ | Log metric filter on failed sync attempts (early warning), then DLQ depth alarm |
| Workflow step fails | Lambda invocations retry with backoff; unrecoverable errors fail the execution | Workflow failure alarm |
| Approval PDF can't be generated | Case stays APPROVED; execution fails as `ApprovalPdfFailed` | Workflow failure alarm; letter can be regenerated |
| No staff decision in time | Case marked EXPIRED and audited | Visible in the staff queue and audit trail |

Alarms publish to SNS, which emails an alerts address.

Operational scripts in `scripts/`:
- `set-sis-mode.ps1`: flips the mock SIS between up and down (SSM parameter) to demonstrate an outage
- `redrive-sis-dlq.ps1`: moves DLQ messages back to the main queue once the SIS recovers
- `restart-stuck-case.ps1`: starts the workflow for a case that was saved but never got one, using the case ID as the execution name so it can't run twice

## Incidents found and fixed

These were real problems I hit while building, and each one changed the design.

**1. ESM `require` crash.** The Lambdas are bundled as ESM with the AWS SDK included. The SDK's CommonJS code still calls `require` for Node built-ins, which doesn't exist in an ES module, so every function failed on cold start (`Dynamic require of "node:https" is not supported`) and the site returned 502s. The fix was an esbuild banner that defines `require` via `createRequire(import.meta.url)`. Lesson: a clean build doesn't prove the bundle runs; deploy and invoke early.

**2. The sleeping-queue alarm gap.** While testing the outage path, the DLQ alarm was slow to fire. SQS stops sending CloudWatch metrics for queues that have been idle for six hours or more, so the first failure after a quiet period could go unnoticed until the queue woke up. I added a CloudWatch Logs metric filter on failed sync attempts. It fires from the function's own logs, regardless of queue activity, and gives an early warning before anything reaches the DLQ.

**3. Demo-password redesign.** Cognito's default email sender was silently dropped by the mail system I tested with, so invite emails never arrived. Demo users are now created without invites, the demo password lives in SSM Parameter Store, and a reset script copies it to the clipboard. The password is never stored in the repo, and resetting it needs no typing at a hidden prompt.

**4. Trying, and reverting, X-Ray tracing.** I enabled X-Ray across Lambda and Step Functions to see end-to-end traces. Since the SDK is bundled, traces stopped at function boundaries and showed nothing about the calls inside. The X-Ray SDK reaches end of support in February 2027, and OpenTelemetry's auto-instrumentation doesn't reach bundled code, so I reverted. Deleting the tracing blocks from Terraform left tracing **on** in AWS. Omitting a block doesn't reset a setting that was already applied, so the fix sets tracing off explicitly.

## Cost

Designed to run at $0 with always-free allowances: Lambda function URLs instead of API Gateway, Standard workflows at demo volume, on-demand DynamoDB, Cognito Essentials, and IAM Identity Center with an AWS-owned key. A zero-spend budget emails on the first cent.

Actual cost to date: **$0.00** (AWS Billing console estimate, as of December 3, 2026, covering the project from its start on December 2). See [screenshot 16](docs/screenshots/16-billing-zero.jpg).

## Screenshot tour

All people, organizations, and cases are fictional. The full index with every screenshot is in [docs/screenshots](docs/screenshots/README.md).

**The happy path.** A new application sits in the staff queue while the workflow waits on its callback token ([05](docs/screenshots/05-staff-review-queue.jpg)). A denial shows the reviewer's required note and no letter ([06](docs/screenshots/06-student-denied-case-with-reviewer-note.jpg)). An approval produces a letter generated by the workflow and opened through a short-lived signed link ([07](docs/screenshots/07-approval-letter-pdf-via-signed-link.jpg)), and the approval reaches the mock SIS within seconds ([08](docs/screenshots/08-approved-case-recorded-in-sis.jpg)).

![Staff review queue](docs/screenshots/05-staff-review-queue.jpg)

**An SIS outage, end to end.** With the mock SIS switched off, the approval stands and the sync shows as pending ([09](docs/screenshots/09-approved-case-sync-pending-during-outage.jpg)). After three failed attempts, the message lands in the DLQ and CloudWatch emails an alarm ([10](docs/screenshots/10-alarm-email-dead-letter-queue.jpg)). Once the SIS is back, a redrive empties the DLQ, the alarm clears ([11](docs/screenshots/11-ok-email-dead-letter-queue-cleared.jpg)), and the case is recorded ([12](docs/screenshots/12-case-recorded-after-redrive.jpg)). The early-warning alarm added after the sleeping-queue finding fires on the first failed attempt ([13](docs/screenshots/13-alarm-email-sync-failing-early-warning.jpg)).

![Dead-letter queue alarm email](docs/screenshots/10-alarm-email-dead-letter-queue.jpg)

**Incidents and recovery.** The 502 from the ESM `require` crash ([03](docs/screenshots/03-incident-502-esm-require-crash.jpg)) and the same page working after the fix ([04](docs/screenshots/04-staff-approved-tab-after-fix.jpg)). A case saved before its workflow started, recovered with an execution named after the case ID, then approved and synced through a second outage without a redrive ([14](docs/screenshots/14-stuck-case-recovered-and-synced.jpg)). The X-Ray trace map that led to reverting tracing ([15](docs/screenshots/15-xray-trace-map-before-revert.jpg)).

**Cost controls.** The single-Region Identity Center instance with an AWS owned key, which avoids a KMS charge ([01](docs/screenshots/01-identity-center-single-region-aws-owned-key.jpg)), the zero-spend budget ([02](docs/screenshots/02-zero-spend-budget.jpg)), and the bill at $0.00 ([16](docs/screenshots/16-billing-zero.jpg)).

## What it doesn't do

This is a portfolio build, not a production system. The gaps are deliberate, and each is where I'd go next:

- **Synthetic data only.** Every student, employer, and case is fictional.
- **A mock SIS, not the real one.** In production, `sync-to-sis` would make an HTTPS call to the student information system's API. Here it invokes a stand-in that behaves the same way, idempotency included.
- **No document upload.** A real CPT request includes an employer offer letter. The form here collects the job details only.
- **No notification emails.** Students see decisions by signing in; nothing emails them.
- **Nothing touches SEVIS.** The designated school official still records the authorization in SEVIS by hand.
- **One AWS account.** Production would separate workloads, logs, and audit storage into their own accounts under AWS Organizations, with service control policies.
- **Seven-day audit retention.** Long enough to prove Object Lock works. Real records would be retained for the period the school's records policy requires.
- **No WAF or rate limiting** in front of the function URLs. Every request is authenticated, but nothing throttles a flood of them.
- **No distributed tracing.** See ADR 005.

## Repository layout

```
infra/       Terraform (state in S3, one module per Lambda)
  workflows/ Step Functions definition (ASL)
app/         TypeScript Lambdas, bundled with esbuild
web/         React + Vite frontend
scripts/     PowerShell scripts for deploy, demo, and recovery
docs/        ADRs and screenshots
```

## Design decisions

- [ADR 001: Terraform over CDK](docs/adr-001-terraform-over-cdk.md)
- [ADR 002: Pausing the workflow with a callback token](docs/adr-002-callback-token-pause.md)
- [ADR 003: Thin events for downstream sync](docs/adr-003-thin-events.md)
- [ADR 004: Bundling the AWS SDK into each Lambda](docs/adr-004-bundle-aws-sdk.md)
- [ADR 005: Trying, and reverting, X-Ray tracing](docs/adr-005-xray-tried-and-reverted.md)

## Related

Part of a series of "Safe" portfolio projects on building integrations around student data with guardrails: [Safe Agent Gateway](https://github.com/LukeStuard/safe-agent-gateway), [Safe Document Intake](https://github.com/LukeStuard/safe-document-intake), [Safe Identity Lifecycle](https://github.com/LukeStuard/safe-identity-lifecycle).