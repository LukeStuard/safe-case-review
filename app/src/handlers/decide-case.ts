// POST /  (staff only)   body: { caseId, decision: "APPROVED" | "DENIED", note? }
// Resumes the paused workflow for a case. The workflow, not this function,
// records the decision, so the database, history, and audit trail are all
// written by the same path no matter who decides.
//
// The callback token is single-use: if two reviewers decide at once, the
// second SendTaskSuccess fails and gets a 409.

import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, GetCommand } from "@aws-sdk/lib-dynamodb";
import { SendTaskSuccessCommand, SFNClient } from "@aws-sdk/client-sfn";
import { requireCaller } from "../lib/auth.js";
import { profileOf } from "../lib/directory.js";
import { HttpError, json, parseJsonBody, withErrors } from "../lib/http.js";

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const sfn = new SFNClient({});

const TABLE = process.env.TABLE_NAME!;
const CASE_ID = /^CPT-\d{8}-[0-9A-F]{6}$/;

export const handler = withErrors(async (event) => {
  if (event.requestContext.http.method !== "POST") throw new HttpError(405, "Use POST");

  const caller = await requireCaller(event, ["staff"]);
  const body = parseJsonBody(event);

  const { caseId, decision, note } = body;
  if (typeof caseId !== "string" || !CASE_ID.test(caseId)) throw new HttpError(400, "caseId is invalid");
  if (decision !== "APPROVED" && decision !== "DENIED") throw new HttpError(400, "decision must be APPROVED or DENIED");
  if (note !== undefined && (typeof note !== "string" || note.length > 1000)) {
    throw new HttpError(400, "note must be text up to 1000 characters");
  }
  if (decision === "DENIED" && (typeof note !== "string" || note.trim().length === 0)) {
    throw new HttpError(400, "A note explaining the denial is required");
  }

  const { Item } = await ddb.send(
    new GetCommand({ TableName: TABLE, Key: { pk: `CASE#${caseId}`, sk: "META" }, ConsistentRead: true }),
  );
  if (!Item) throw new HttpError(404, "Case not found");
  if (Item.status !== "PENDING_REVIEW" || typeof Item.taskToken !== "string") {
    throw new HttpError(409, `Case is ${String(Item.status)}, not awaiting review`);
  }

  const reviewer = await profileOf(caller.username);
  const decidedAt = new Date().toISOString();

  try {
    await sfn.send(
      new SendTaskSuccessCommand({
        taskToken: Item.taskToken,
        output: JSON.stringify({
          decision,
          note: typeof note === "string" ? note.trim() : "",
          reviewerUsername: caller.username,
          reviewerName: reviewer.name,
          decidedAt,
        }),
      }),
    );
  } catch (err) {
    const name = (err as { name?: string }).name;
    if (name === "TaskTimedOut" || name === "InvalidToken" || name === "TaskDoesNotExist") {
      throw new HttpError(409, "This case was already decided or has expired");
    }
    throw err;
  }

  console.log(JSON.stringify({ msg: "decision sent", caseId, decision, reviewer: caller.username }));
  return json(202, { caseId, decision, decidedAt });
});
