# ─── generate-approval-pdf ───────────────────────────────────────────────────
# Called only by the workflow, on the approve branch.

data "aws_iam_policy_document" "generate_approval_pdf" {
  statement {
    sid       = "ReadCase"
    actions   = ["dynamodb:GetItem"]
    resources = [aws_dynamodb_table.cases.arn]
  }

  statement {
    sid       = "SaveApprovalLetter"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.documents.arn}/cases/*"]
  }
}

module "generate_approval_pdf" {
  source = "./modules/lambda"

  name        = "${var.project_name}-generate-approval-pdf"
  source_dir  = "${path.module}/../app/dist/generate-approval-pdf"
  policy_json = data.aws_iam_policy_document.generate_approval_pdf.json

  memory_mb       = 512
  timeout_seconds = 20

  environment = {
    TABLE_NAME       = aws_dynamodb_table.cases.name
    DOCUMENTS_BUCKET = aws_s3_bucket.documents.bucket
  }
}
