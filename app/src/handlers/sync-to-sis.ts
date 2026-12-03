// Consumes CaseApproved events from the SQS queue and registers each approval
// in the student information system.
//
//   EventBridge (CaseApproved) -> SQS -> this function -> mock SIS
//
// The event is deliberately thin (just the case ID); the details are read
// from DynamoDB, the source of truth. Failed messages are reported one by one
// (partial batch response), so one bad case doesn't retry the whole batch.
// After 3 failed attempts SQS moves a message to the dead-letter queue, which
// raises an alarm. In production the SIS call is an HTTPS request to Populi;
// here it's a direct invoke of the mock.

import type { SQSBatchResponse, SQSEvent } from "aws-lambda";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, GetCommand, PutCommand, UpdateCommand } from "@aws-sdk/lib-dynamodb";
import { InvokeCommand, LambdaClient } from "@aws-sdk/client-lambda";
import type { SisRequest, SisResponse } from "./mock-sis.js";

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const lambda = new LambdaClient({});

const TABLE = process.env.TABLE_NAME!;
const SIS_FUNCTION = process.env.SIS_FUNCTION_NAME!;
const AUDIT_FUNCTION = process.env.AUDIT_FUNCTION_NAME!;

async function invoke<T>(functionName: string, payload: unknown): Promise<T> {
  const res = await lambda.send(
    new InvokeCommand({ FunctionName: functionName, Payload: new TextEncoder().encode(JSON.stringify(payload)) }),
  );
  const text = res.Payload ? new TextDecoder().decode(res.Payload) : "null";
  if (res.FunctionError) throw new Error(`${functionName} failed: ${text}`);
  return JSON.parse(text) as T;
}

async function syncCase(caseId: string): Promise<void> {
  const { Item: c } = await ddb.send(
    new GetCommand({ TableName: TABLE, Key: { pk: `CASE#${caseId}`, sk: "META" }, ConsistentRead: true }),
  );
  if (!c) throw new Error(`Case ${caseId} not found`);
  if (c.status !== "APPROVED") throw new Error(`Case ${caseId} is ${c.status}, not APPROVED`);
  if (c.sisSyncedAt) {
    console.log(JSON.stringify({ msg: "already synced, skipping", caseId }));
    return;
  }

  const sis = await invoke<SisResponse>(SIS_FUNCTION, {
    caseId,
    studentUsername: c.studentUsername,
    studentName: c.studentName,
    courseCode: c.courseCode,
    employerName: c.employerName,
    startDate: c.startDate,
    endDate: c.endDate,
  } satisfies SisRequest);

  const at = new Date().toISOString();
  try {
    await ddb.send(
      new UpdateCommand({
        TableName: TABLE,
        Key: { pk: `CASE#${caseId}`, sk: "META" },
        UpdateExpression: "SET sisSyncStatus = :synced, sisRecordId = :rid, sisSyncedAt = :at",
        ConditionExpression: "attribute_not_exists(sisSyncedAt)",
        ExpressionAttributeValues: { ":synced": "SYNCED", ":rid": sis.sisRecordId, ":at": at },
      }),
    );
  } catch (err) {
    // A concurrent delivery got here first; nothing left to do.
    if ((err as { name?: string }).name === "ConditionalCheckFailedException") return;
    throw err;
  }

  await ddb.send(
    new PutCommand({
      TableName: TABLE,
      Item: {
        pk: `CASE#${caseId}`,
        sk: `EVENT#${at}`,
        type: "SIS_SYNCED",
        actor: "system",
        actorName: "Registrar sync",
        note: `Student record ${sis.sisRecordId}`,
        at,
      },
    }),
  );

  await invoke(AUDIT_FUNCTION, {
    caseId,
    event: "SIS_SYNCED",
    detail: { sisRecordId: sis.sisRecordId, duplicateAtSis: sis.duplicate, syncedAt: at },
  });

  console.log(JSON.stringify({ msg: "synced to SIS", caseId, sisRecordId: sis.sisRecordId, duplicate: sis.duplicate }));
}

export async function handler(event: SQSEvent): Promise<SQSBatchResponse> {
  const failures: SQSBatchResponse["batchItemFailures"] = [];

  for (const record of event.Records) {
    try {
      // The message body is the EventBridge event; our payload is in `detail`.
      const envelope = JSON.parse(record.body) as { detail?: { caseId?: string } };
      const caseId = envelope.detail?.caseId;
      if (typeof caseId !== "string" || !/^CPT-\d{8}-[0-9A-F]{6}$/.test(caseId)) {
        throw new Error("Message has no valid caseId");
      }
      await syncCase(caseId);
    } catch (err) {
      console.error(JSON.stringify({ msg: "SIS sync failed", messageId: record.messageId, error: String(err) }));
      failures.push({ itemIdentifier: record.messageId });
    }
  }

  return { batchItemFailures: failures };
}
