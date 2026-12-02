// Invoked by the workflow (not over HTTP). Writes one immutable audit record
// per state change to the Object Lock bucket. This is the only principal the
// bucket policy allows to write there.
//
// Object Lock requires an integrity checksum on every upload, so the
// checksum algorithm is set explicitly rather than relying on SDK defaults.

import { PutObjectCommand, S3Client } from "@aws-sdk/client-s3";

const s3 = new S3Client({});
const BUCKET = process.env.AUDIT_BUCKET!;

interface AuditInput {
  caseId: string;
  event: string;
  detail: Record<string, unknown>;
}

const SAFE = /^[A-Z0-9_-]+$/i;

export async function handler(input: AuditInput): Promise<{ key: string; versionId?: string }> {
  if (!SAFE.test(input.caseId) || !SAFE.test(input.event)) {
    throw new Error("Invalid caseId or event for audit key");
  }

  const recordedAt = new Date().toISOString();
  const key = `cases/${input.caseId}/${recordedAt}-${input.event}.json`;

  // Belt and braces: the workflow never passes the callback token here, but
  // strip it if it ever shows up.
  const { taskToken: _drop, ...detail } = input.detail ?? {};

  const res = await s3.send(
    new PutObjectCommand({
      Bucket: BUCKET,
      Key: key,
      Body: JSON.stringify({ caseId: input.caseId, event: input.event, recordedAt, detail }, null, 2),
      ContentType: "application/json",
      ChecksumAlgorithm: "SHA256",
    }),
  );

  return { key, versionId: res.VersionId };
}
