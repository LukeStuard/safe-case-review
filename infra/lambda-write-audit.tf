# ─── write-audit ─────────────────────────────────────────────────────────────
# Called only by the workflow. The only principal allowed to write to the
# audit bucket (enforced by the bucket policy in s3.tf).

data "aws_iam_policy_document" "write_audit" {
  statement {
    sid       = "AppendAuditRecords"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.audit.arn}/cases/*"]
  }
}

module "write_audit" {
  source = "./modules/lambda"

  name        = "${var.project_name}-write-audit"
  source_dir  = "${path.module}/../app/dist/write-audit"
  policy_json = data.aws_iam_policy_document.write_audit.json

  environment = {
    AUDIT_BUCKET = aws_s3_bucket.audit.bucket
  }
}
