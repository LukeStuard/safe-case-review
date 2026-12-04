# Safe Case Review: progress

## Decisions (Dec 2, 2026)

- Rebuild of a university portal's CPT approval workflow
- Terraform (not CDK); see docs/adr-001-terraform-over-cdk.md
- Region us-west-2; single AWS account "Experiment Zone" (production would use a separate workload account)
- Zero cost target: always-free services only; API via Lambda function URLs (no API Gateway); Identity Center single-Region instance with AWS owned key (no KMS charge)
- Minimal real frontend pages (student apply/status, staff review queue)
- A later, separate CDK project (Safe Sync) is planned after this one ships

## Account setup (done Dec 2)

- Root: MFA on, no access keys; expired card replaced
- Budget: zero-spend-alert (emails on first $0.01)
- IAM Identity Center (us-west-2, org instance, single-Region): user `luke`, AdministratorAccess permission set, 8h sessions
- Access portal: https://d-926630a8ea.awsapps.com/start
- CLI profile: `experiment-zone` (AWS_PROFILE set at user level; renew with `aws sso login`)
- Alerts: SNS to aws-alerts@shuraku.org (Cloudflare Email Routing) to Gmail

## Demo

- Live site: https://d22seqhf4j4pba.cloudfront.net
- Users (Cognito, @shuraku.org): ada.okafor and mateo.lindqvist (students), priya.halvorsen (staff)
- Password: SSM `/safe-case-review/demo-password`; `scripts\reset-demo-password.ps1 -Copy` puts it on the clipboard

## Phases

- [x] 0. Bootstrap: state bucket, repo skeleton, ADR 001, README stub
- [x] 1. Storage: DynamoDB, documents bucket, audit bucket (Object Lock)
  - Audit bucket: Object Lock COMPLIANCE, 7 days, plus a bucket policy denying deletes and denying writes to everyone except the write-audit role
- [x] 2. Identity: Cognito pool, groups, synthetic users
  - Cognito Essentials tier, student and staff groups, hand-written PKCE sign-in
- [x] 3. Workflow: Step Functions + submit/decision/PDF Lambdas
  - Function URLs (auth NONE) verify the Cognito access token in code: submit-case, list-cases, decide-case
  - Workflow: audit SUBMITTED, pause via `aws-sdk:dynamodb:updateItem.waitForTaskToken`, staff decision, record + history + audit; on approve, publish CaseApproved (EventBridge), approval PDF (pdf-lib), audit
  - Start dates can't be in the past (Pacific time)
- [x] 4. Frontend: CloudFront pages wired to function URLs
  - React + Vite in web/, deployed with `scripts\deploy-web.ps1`
- [x] 5. Sync: EventBridge, SQS, DLQ, alarm, redrive demo
  - EventBridge to SQS (DLQ after 3 receives) to sync-to-sis to idempotent mock-sis; outage switch in SSM (`scripts\set-sis-mode.ps1`)
  - Alarms: DLQ depth, workflow failures, and a log metric filter on failed sync attempts
  - Recovery scripts: `redrive-sis-dlq.ps1`, `restart-stuck-case.ps1`
- [x] 6. Hardening and publish
  - [x] IAM review: the only `"*"` left is SendTaskSuccess (no resource-level permissions exist for it)
  - [x] Checkov: 0 failed, 89 skipped, each with an inline `#checkov:skip` reason
  - [x] X-Ray tracing tried and reverted (see Gotchas)
  - [x] Evidence screenshots: docs/screenshots/ (15 JPGs, browser chrome cropped, index README.md)
  - [x] README: architecture diagram, security design, incidents found and fixed, cost, screenshot tour
  - [x] ADRs: callback-token pause, thin events, bundling the SDK, trying and reverting X-Ray
  - [x] GitHub repo LukeStuard/safe-case-review (private first, then public)
  - [x] LinkedIn post

## Incidents found and fixed

- ESM require crash: the bundled AWS SDK calls `require` inside an ESM bundle; fixed with an esbuild `createRequire` banner
- Sleeping-queue alarm gap: SQS stops sending metrics for queues idle 6+ hours, so a DLQ depth alarm alone can miss the first failure; added an early-warning log metric filter on failed sync attempts
- Demo-password redesign: Cognito invite emails weren't reaching anyone, so demo users are created without invites and the password lives in SSM behind a reset script
- Tracing revert: X-Ray only showed function-boundary traces, the X-Ray SDK reaches end of support Feb 2027, and OpenTelemetry doesn't auto-instrument bundled code, so it was reverted

## Gotchas

- PowerShell splits `-backend-config=backend.hcl` at the dot; quote it: `terraform init "-backend-config=backend.hcl"` (applies to any `-x=value` flag containing a dot)
- Terraform's AWS SDK needs the `sso_session` name in `~/.aws/config` to match an `[sso-session ...]` header exactly (no spaces)
- Any new `module` block needs `terraform init` before plan
- Cognito's default sender (`no-reply@verificationemail.com`) is silently dropped by UCR mail; demo users are created without invite emails
- On PowerShell 7, pass JSON to the AWS CLI with single quotes and no backslash escapes
- Deleting a Terraform block doesn't always reset the setting it controlled: removing the tracing config left tracing on in AWS; the fix sets tracing off explicitly
- SQS queue metrics go quiet after 6+ idle hours (see Incidents)

## 2026-12-03: Phase 6 complete

- README with two architecture diagrams, the workflow state diagram, security design, failure handling, four incidents found and fixed, cost ($0.00), screenshot tour, and "What it doesn't do"
- ADRs 002 to 005: callback-token pause, thin events, bundled SDK, X-Ray tried and reverted
- AuditExpired given the same retry as the other audit steps
- History rewritten before going public: commit email changed to the GitHub noreply address, employer name removed; repo made public
- LinkedIn post published, fourth in the Safe series
- Infrastructure left running as a live demo