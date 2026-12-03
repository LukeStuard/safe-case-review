// POST /  (student only)
// Validates a CPT application, snapshots the student's name and email from
// Cognito (never trusted from the request), and writes the case plus its
// first history event in one transaction.
//
// Then starts the approval workflow, named after the case ID so the same
// case can never get two workflows.

import { randomBytes } from "node:crypto";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, TransactWriteCommand } from "@aws-sdk/lib-dynamodb";
import { SFNClient, StartExecutionCommand } from "@aws-sdk/client-sfn";
import { requireCaller } from "../lib/auth.js";
import { profileOf } from "../lib/directory.js";
import { HttpError, json, parseJsonBody, withErrors } from "../lib/http.js";

const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const sfn = new SFNClient({});

const TABLE = process.env.TABLE_NAME!;
const STATE_MACHINE_ARN = process.env.STATE_MACHINE_ARN!;

const COURSE_CODES = ["INT501", "INT502", "INT503"] as const;

// "Today" means the institution's calendar day, not UTC: a student applying
// at 5 PM Pacific shouldn't be told tomorrow's date is the earliest start.
const INSTITUTION_TIME_ZONE = "America/Los_Angeles";

function todayAtInstitution(): string {
  // en-CA formats as YYYY-MM-DD, matching the request's date format.
  return new Date().toLocaleDateString("en-CA", { timeZone: INSTITUTION_TIME_ZONE });
}
const DATE = /^\d{4}-\d{2}-\d{2}$/;

interface Application {
  courseCode: (typeof COURSE_CODES)[number];
  employerName: string;
  jobTitle: string;
  startDate: string;
  endDate: string;
  hoursPerWeek: number;
}

function validate(body: Record<string, unknown>): Application {
  const { courseCode, employerName, jobTitle, startDate, endDate, hoursPerWeek } = body;

  if (typeof courseCode !== "string" || !COURSE_CODES.includes(courseCode as Application["courseCode"])) {
    throw new HttpError(400, `courseCode must be one of ${COURSE_CODES.join(", ")}`);
  }
  for (const [field, value] of Object.entries({ employerName, jobTitle })) {
    if (typeof value !== "string" || value.trim().length < 2 || value.length > 200) {
      throw new HttpError(400, `${field} must be 2 to 200 characters`);
    }
  }
  if (typeof startDate !== "string" || !DATE.test(startDate) || Number.isNaN(Date.parse(startDate))) {
    throw new HttpError(400, "startDate must be YYYY-MM-DD");
  }
  if (typeof endDate !== "string" || !DATE.test(endDate) || Number.isNaN(Date.parse(endDate))) {
    throw new HttpError(400, "endDate must be YYYY-MM-DD");
  }
  // CPT can't be authorized after the fact.
  if (startDate < todayAtInstitution()) throw new HttpError(400, "startDate can't be in the past");
  if (endDate <= startDate) throw new HttpError(400, "endDate must be after startDate");
  if (typeof hoursPerWeek !== "number" || !Number.isInteger(hoursPerWeek) || hoursPerWeek < 1 || hoursPerWeek > 40) {
    throw new HttpError(400, "hoursPerWeek must be a whole number from 1 to 40");
  }

  return {
    courseCode: courseCode as Application["courseCode"],
    employerName: (employerName as string).trim(),
    jobTitle: (jobTitle as string).trim(),
    startDate,
    endDate,
    hoursPerWeek,
  };
}

/** CPT-20261202-7F3A9C: date for humans, random suffix for uniqueness. */
function newCaseId(now: Date): string {
  const day = now.toISOString().slice(0, 10).replaceAll("-", "");
  return `CPT-${day}-${randomBytes(3).toString("hex").toUpperCase()}`;
}

export const handler = withErrors(async (event) => {
  if (event.requestContext.http.method !== "POST") throw new HttpError(405, "Use POST");

  const caller = await requireCaller(event, ["student"]);
  const app = validate(parseJsonBody(event));
  const student = await profileOf(caller.username);

  const now = new Date();
  const at = now.toISOString();
  const caseId = newCaseId(now);

  await ddb.send(
    new TransactWriteCommand({
      TransactItems: [
        {
          Put: {
            TableName: TABLE,
            Item: {
              pk: `CASE#${caseId}`,
              sk: "META",
              caseId,
              status: "SUBMITTED",
              ...app,
              studentUsername: caller.username,
              studentName: student.name,
              studentEmail: student.email,
              submittedAt: at,
              updatedAt: at,
              gsi1pk: "STATUS#SUBMITTED",
              gsi1sk: at,
              gsi2pk: `STUDENT#${caller.username}`,
              gsi2sk: at,
            },
            ConditionExpression: "attribute_not_exists(pk)",
          },
        },
        {
          Put: {
            TableName: TABLE,
            Item: {
              pk: `CASE#${caseId}`,
              sk: `EVENT#${at}`,
              type: "SUBMITTED",
              actor: caller.username,
              actorName: student.name,
              at,
            },
          },
        },
      ],
    }),
  );

  // If this fails, the case stays SUBMITTED with no workflow. The error is
  // logged (and alarmed in Phase 5); re-running StartExecution with the same
  // name is safe, so recovery is a retry.
  await sfn.send(
    new StartExecutionCommand({
      stateMachineArn: STATE_MACHINE_ARN,
      name: caseId,
      input: JSON.stringify({ caseId, studentUsername: caller.username, submittedAt: at }),
    }),
  );

  console.log(JSON.stringify({ msg: "case submitted", caseId, student: caller.username }));
  return json(201, { caseId, status: "SUBMITTED", submittedAt: at });
});
