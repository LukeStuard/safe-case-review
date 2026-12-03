// GET /            students: their own cases, newest first
//                  staff: the review queue (PENDING_REVIEW), oldest first
// GET /?status=X   staff only: cases in status X
// GET /?caseId=X   one case with its history (students: only their own),
//                  plus a 5-minute download link for the approval letter

import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, QueryCommand } from "@aws-sdk/lib-dynamodb";
import { GetObjectCommand, S3Client } from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { requireCaller } from "../lib/auth.js";
import { publicView, STATUSES, type Status } from "../lib/cases.js";
import { HttpError, json, withErrors } from "../lib/http.js";

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const s3 = new S3Client({});
const TABLE = process.env.TABLE_NAME!;
const DOCUMENTS_BUCKET = process.env.DOCUMENTS_BUCKET!;
const CASE_ID = /^CPT-\d{8}-[0-9A-F]{6}$/;

export const handler = withErrors(async (event) => {
  if (event.requestContext.http.method !== "GET") throw new HttpError(405, "Use GET");

  const caller = await requireCaller(event, ["student", "staff"]);
  const isStaff = caller.groups.includes("staff");
  const params = event.queryStringParameters ?? {};

  // ─── One case with its history ───────────────────────────────────────────
  if (params.caseId !== undefined) {
    if (!CASE_ID.test(params.caseId)) throw new HttpError(400, "caseId is invalid");

    const { Items = [] } = await ddb.send(
      new QueryCommand({
        TableName: TABLE,
        KeyConditionExpression: "pk = :pk",
        ExpressionAttributeValues: { ":pk": `CASE#${params.caseId}` },
      }),
    );
    const meta = Items.find((i) => i.sk === "META");
    // Same 404 whether the case doesn't exist or belongs to someone else.
    if (!meta || (!isStaff && meta.studentUsername !== caller.username)) {
      throw new HttpError(404, "Case not found");
    }
    const history = Items.filter((i) => typeof i.sk === "string" && i.sk.startsWith("EVENT#")).map(publicView);

    // Short-lived link, generated only after the ownership check above.
    let approvalLetterUrl: string | undefined;
    if (meta.status === "APPROVED" && typeof meta.approvalPdfKey === "string") {
      approvalLetterUrl = await getSignedUrl(
        s3,
        new GetObjectCommand({ Bucket: DOCUMENTS_BUCKET, Key: meta.approvalPdfKey }),
        { expiresIn: 300 },
      );
    }

    const { approvalPdfKey: _key, ...rest } = publicView(meta);
    return json(200, { case: rest, history, approvalLetterUrl });
  }

  // ─── Lists ───────────────────────────────────────────────────────────────
  if (isStaff) {
    const status = (params.status ?? "PENDING_REVIEW") as Status;
    if (!STATUSES.includes(status)) throw new HttpError(400, `status must be one of ${STATUSES.join(", ")}`);

    const { Items = [] } = await ddb.send(
      new QueryCommand({
        TableName: TABLE,
        IndexName: "gsi1-status",
        KeyConditionExpression: "gsi1pk = :s",
        ExpressionAttributeValues: { ":s": `STATUS#${status}` },
        ScanIndexForward: status === "PENDING_REVIEW", // queue: oldest first
        Limit: 100,
      }),
    );
    return json(200, { cases: Items.map(publicView) });
  }

  if (params.status !== undefined) throw new HttpError(403, "Only staff can filter by status");

  const { Items = [] } = await ddb.send(
    new QueryCommand({
      TableName: TABLE,
      IndexName: "gsi2-student",
      KeyConditionExpression: "gsi2pk = :u",
      ExpressionAttributeValues: { ":u": `STUDENT#${caller.username}` },
      ScanIndexForward: false,
      Limit: 100,
    }),
  );
  return json(200, { cases: Items.map(publicView) });
});
