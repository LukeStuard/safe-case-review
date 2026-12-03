// A stand-in for the student information system (Populi at the real school).
// Registers an approved CPT authorization against the student's record.
//
// Idempotent by design: the case ID is the idempotency key. A repeat request
// for the same case returns the original record instead of creating another,
// so retries and redelivered messages are always safe.
//
// Outage switch: if the SSM parameter /safe-case-review/mock-sis-mode is
// "down", every request fails, to demonstrate retries and the dead-letter queue.

import { randomBytes } from "node:crypto";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, GetCommand, PutCommand } from "@aws-sdk/lib-dynamodb";
import { GetParameterCommand, SSMClient } from "@aws-sdk/client-ssm";

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const ssm = new SSMClient({});

const TABLE = process.env.SIS_TABLE_NAME!;
const MODE_PARAM = process.env.MODE_PARAMETER!;

export interface SisRequest {
  caseId: string;
  studentUsername: string;
  studentName: string;
  courseCode: string;
  employerName: string;
  startDate: string;
  endDate: string;
}

export interface SisResponse {
  sisRecordId: string;
  duplicate: boolean;
}

export async function handler(req: SisRequest): Promise<SisResponse> {
  const mode = await ssm.send(new GetParameterCommand({ Name: MODE_PARAM }));
  if (mode.Parameter?.Value === "down") {
    throw new Error("Student information system unavailable (simulated outage)");
  }

  const sisRecordId = `SIS-${randomBytes(4).toString("hex").toUpperCase()}`;

  try {
    await ddb.send(
      new PutCommand({
        TableName: TABLE,
        Item: { ...req, sisRecordId, registeredAt: new Date().toISOString() },
        ConditionExpression: "attribute_not_exists(caseId)",
      }),
    );
    return { sisRecordId, duplicate: false };
  } catch (err) {
    if ((err as { name?: string }).name !== "ConditionalCheckFailedException") throw err;
    const { Item } = await ddb.send(new GetCommand({ TableName: TABLE, Key: { caseId: req.caseId }, ConsistentRead: true }));
    return { sisRecordId: String(Item?.sisRecordId), duplicate: true };
  }
}
