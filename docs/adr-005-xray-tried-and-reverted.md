# ADR 005: Trying, and reverting, X-Ray tracing

**Status:** Accepted (December 2026)

## Context

I wanted end-to-end traces of a case: the function URL call, the workflow steps, and each AWS call inside each function. AWS X-Ray was the obvious first try, since Lambda and Step Functions can both turn on tracing with a single setting.

I enabled active tracing on every Lambda and tracing on the state machine, then ran cases through the workflow.

## What happened

- **Traces stopped at function boundaries.** The trace map showed each function and the workflow, but not the DynamoDB, S3, or EventBridge calls inside the functions.
- **Going deeper meant instrumenting the SDK.** That needs either the X-Ray SDK, which reaches end of support in February 2027, or OpenTelemetry, which AWS now recommends.
- **OpenTelemetry's auto-instrumentation can't reach bundled code.** It works by patching modules as Node loads them. With the SDK inlined by esbuild (ADR 004), there's nothing to patch. Manual instrumentation would work, but it adds code to every call site for a demo-sized system.

## Decision

Remove tracing from Lambda and Step Functions, and set it off explicitly in Terraform.

## Reasons

1. **The traces didn't answer any question the existing tools couldn't.** Step Functions keeps a full execution history with each state's input and output for 90 days. The functions write structured JSON logs. Alarms cover the failure paths.
2. **Building on the X-Ray SDK now would mean migrating off it within months.**
3. **Manual OpenTelemetry instrumentation costs more than it returns** at this size.

## When I would revisit this

More services or more teams, where a request crosses boundaries that execution history doesn't cover. At that point, OpenTelemetry with manual spans around the SDK calls, sent to X-Ray or another backend.

## Consequences

- **Deleting a Terraform block doesn't reset its setting.** Removing the tracing blocks left tracing on in AWS. The provider treats an omitted block as "no opinion", not "off". Both resources now set tracing off explicitly, with a comment explaining why.
- Checkov's tracing checks (`CKV_AWS_50` for Lambda, `CKV_AWS_284` for Step Functions) are skipped, with the reason inline.
- The trace map from before the revert is kept as evidence: `docs/screenshots/15-xray-trace-map-before-revert.jpg`.
