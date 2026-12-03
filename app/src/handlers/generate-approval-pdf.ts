// Invoked by the workflow on the approve branch (not over HTTP).
// Reads the case from DynamoDB (not from workflow state, so the letter
// always reflects the stored record), renders a one-page approval letter
// with pdf-lib, and saves it to the documents bucket.

import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, GetCommand } from "@aws-sdk/lib-dynamodb";
import { PutObjectCommand, S3Client } from "@aws-sdk/client-s3";
import { PDFDocument, StandardFonts, rgb } from "pdf-lib";

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const s3 = new S3Client({});

const TABLE = process.env.TABLE_NAME!;
const BUCKET = process.env.DOCUMENTS_BUCKET!;
const CASE_ID = /^CPT-\d{8}-[0-9A-F]{6}$/;

const COURSE_NAMES: Record<string, string> = {
  INT501: "INT501 Internship (first attempt)",
  INT502: "INT502 Internship (second attempt)",
  INT503: "INT503 Internship (third attempt)",
};

function longDate(iso: string): string {
  return new Date(iso).toLocaleDateString("en-US", { year: "numeric", month: "long", day: "numeric", timeZone: "UTC" });
}

export async function handler(input: { caseId: string }): Promise<{ key: string }> {
  if (!CASE_ID.test(input.caseId)) throw new Error("Invalid caseId");

  const { Item: c } = await ddb.send(
    new GetCommand({ TableName: TABLE, Key: { pk: `CASE#${input.caseId}`, sk: "META" }, ConsistentRead: true }),
  );
  if (!c) throw new Error(`Case ${input.caseId} not found`);
  if (c.status !== "APPROVED") throw new Error(`Case ${input.caseId} is ${c.status}, not APPROVED`);

  const pdf = await PDFDocument.create();
  pdf.setTitle(`CPT Authorization ${c.caseId}`);
  pdf.setAuthor("Safe Case Review");
  pdf.setSubject("Curricular Practical Training approval (synthetic demo data)");

  const page = pdf.addPage([612, 792]); // US Letter, points
  const regular = await pdf.embedFont(StandardFonts.Helvetica);
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold);
  const ink = rgb(0.1, 0.1, 0.12);
  const muted = rgb(0.4, 0.4, 0.45);

  const left = 72;
  let y = 720;

  page.drawText("Curricular Practical Training Authorization", { x: left, y, size: 18, font: bold, color: ink });
  y -= 22;
  page.drawText("Safe Case Review  |  SYNTHETIC DEMO DATA", { x: left, y, size: 10, font: regular, color: muted });
  y -= 40;

  page.drawText(`Approved ${longDate(String(c.decidedAt))}`, { x: left, y, size: 12, font: bold, color: ink });
  y -= 30;

  const rows: [string, string][] = [
    ["Case", String(c.caseId)],
    ["Student", String(c.studentName)],
    ["Course", COURSE_NAMES[String(c.courseCode)] ?? String(c.courseCode)],
    ["Employer", String(c.employerName)],
    ["Position", String(c.jobTitle)],
    ["Authorized dates", `${longDate(String(c.startDate))} to ${longDate(String(c.endDate))}`],
    ["Hours per week", String(c.hoursPerWeek)],
    ["Reviewed by", String(c.reviewerName)],
  ];

  for (const [label, value] of rows) {
    page.drawText(label, { x: left, y, size: 11, font: bold, color: ink });
    page.drawText(value, { x: left + 140, y, size: 11, font: regular, color: ink });
    y -= 20;
  }

  if (typeof c.reviewNote === "string" && c.reviewNote.length > 0) {
    y -= 10;
    page.drawText("Reviewer note", { x: left, y, size: 11, font: bold, color: ink });
    y -= 18;
    page.drawText(c.reviewNote, { x: left, y, size: 11, font: regular, color: ink, maxWidth: 468, lineHeight: 14 });
  }

  page.drawText(
    "Work outside the authorized dates, employer, or hours requires a new authorization.",
    { x: left, y: 96, size: 9, font: regular, color: muted },
  );
  page.drawText(`Generated ${new Date().toISOString()} by Safe Case Review. All names and organizations are fictional.`, {
    x: left,
    y: 82,
    size: 9,
    font: regular,
    color: muted,
  });

  const bytes = await pdf.save();
  const key = `cases/${c.caseId}/approval-${c.caseId}.pdf`;

  await s3.send(
    new PutObjectCommand({
      Bucket: BUCKET,
      Key: key,
      Body: bytes,
      ContentType: "application/pdf",
      ContentDisposition: `inline; filename="approval-${c.caseId}.pdf"`,
    }),
  );

  console.log(JSON.stringify({ msg: "approval pdf saved", caseId: c.caseId, key }));
  return { key };
}
