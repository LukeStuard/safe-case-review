# ADR 003: Thin events for downstream sync

**Status:** Accepted (December 2026)

## Context

When a case is approved, the student information system (SIS) has to record it. The workflow publishes a `CaseApproved` event to EventBridge, which routes it through SQS to `sync-to-sis`.

An event can carry the whole record (a "fat" event, with student name, email, employer, and dates) or only enough to identify it (a "thin" event).

## Decision

Publish a thin event: `caseId` and `approvedAt`. The consumer reads everything else from DynamoDB when it processes the message.

## Reasons

1. **Student data stays out of the event path.** Events pass through EventBridge, SQS, the dead-letter queue, and possibly logs and archives. With thin events, none of those places ever hold personal data, so none of them need the same protection as the case table.
2. **The consumer always sees current state.** A message can sit in the DLQ for hours during an outage. When it's redriven, the consumer reads the case as it is now, not as it was when the event was published.
3. **A smaller contract.** Adding a field to the case doesn't change the event schema, so producers and consumers don't need to change together.

## What fat events would have done better

- **No extra read.** Each message costs one DynamoDB read that a fat event would avoid.
- **Looser coupling to storage.** The consumer needs read access to the case table and knowledge of its key format. A fat event's consumer needs neither.
- **Self-contained replays.** A fat event is a complete record of what happened at that moment.

## When I would choose fat events instead

Consumers in another account or organization that shouldn't have access to the source table, or high-volume streams where the extra read per event adds up.

## Consequences

- `sync-to-sis` has read access to the case table, scoped to that table.
- Duplicates are stopped at both ends. `sync-to-sis` skips a case that already has `sisSyncedAt` and sets that field with a condition, so two concurrent deliveries can't both record the sync. The SIS side is keyed on case ID, so a repeat returns the original record (flagged as a duplicate) instead of creating another.
- `sync-to-sis` reads the case with a consistent read and refuses any case that isn't `APPROVED`.
- Failures are reported per message (partial batch response), so one bad case doesn't retry the rest of its batch.