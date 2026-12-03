# ADR 002: Pausing the workflow with a callback token

**Status:** Accepted (December 2026)

## Context

A CPT application waits for a human decision that may take days. The workflow has to stop at that point, hold its place, and continue only when a staff member approves or denies. If no one decides within the review window, the case should expire on its own.

Step Functions offers several ways to wait for something outside the workflow:

- **Callback token (`.waitForTaskToken`).** A task hands out a token and pauses until someone calls `SendTaskSuccess` or `SendTaskFailure` with it.
- **Polling loop.** A `Wait` state and a check that repeat until the case has a decision.
- **Activity task.** A worker process polls Step Functions for work.
- **End and restart.** Finish the workflow at submission and start a second one when the decision comes in.

## Decision

Pause with a callback token, using the `aws-sdk:dynamodb:updateItem.waitForTaskToken` integration. A single state (`AwaitDecision`) sets the case to `PENDING_REVIEW`, stores the token on the case record, and pauses. `decide-case` reads the token from the case and calls `SendTaskSuccess` with the decision. A `TimeoutSeconds` on the same state sends the case to `MarkExpired` if no decision arrives.

## Reasons

1. **One workflow per case, start to finish.** The whole history of a case (submitted, waited, decided, published, letter generated) is one execution with one execution history.
2. **No glue Lambda.** The SDK integration writes the token straight to DynamoDB, so there's no function whose only job is to save it.
3. **Nothing runs while waiting.** A paused task costs nothing and uses no state transitions. A polling loop would burn transitions every cycle and add latency between the decision and the workflow noticing it.
4. **Timeouts are built in.** Expiry is a `Catch` on `States.Timeout`, not a scheduled job that scans for old cases.
5. **Guarded transitions.** The pause only happens if the case is still `SUBMITTED`, and the decision is only recorded if the case is still `PENDING_REVIEW` (condition expressions), so a replayed or late decision can't overwrite a newer state.

## What the alternatives would have done better

- **Polling** needs no stored token and no `SendTaskSuccess` permission.
- **End and restart** avoids long-running executions entirely, and each half is simpler to test alone.
- **Activity tasks** fit when a long-lived worker already exists. Here, one doesn't.

## Consequences

- The workflow must be a **Standard** workflow. Express workflows can't wait for a callback and are limited to five minutes.
- The token is a credential: anyone holding it and `states:SendTaskSuccess` can resume the execution. It lives only on the case record, is read server-side by `decide-case`, and is removed when the decision is recorded or the case expires.
- `states:SendTaskSuccess` has no resource-level permissions in IAM, so `decide-case` is granted it on `"*"`. This is the only wildcard resource in the repo.
- A case saved without a running workflow can't be decided. `scripts/restart-stuck-case.ps1` starts the missing execution, named after the case ID so it can only exist once.
