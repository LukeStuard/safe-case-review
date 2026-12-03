# ─── list-cases ──────────────────────────────────────────────────────────────
# Read-only: students see their own cases, staff see the review queue.

data "aws_iam_policy_document" "list_cases" {
  statement {
    sid     = "ReadCases"
    actions = ["dynamodb:Query"]
    resources = [
      aws_dynamodb_table.cases.arn,
      "${aws_dynamodb_table.cases.arn}/index/gsi1-status",
      "${aws_dynamodb_table.cases.arn}/index/gsi2-student",
    ]
  }

  # Sign short-lived download links for approval letters only.
  statement {
    sid       = "ReadApprovalLetters"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.documents.arn}/cases/*/approval-*.pdf"]
  }
}

module "list_cases" {
  source = "./modules/lambda"

  name        = "${var.project_name}-list-cases"
  source_dir  = "${path.module}/../app/dist/list-cases"
  policy_json = data.aws_iam_policy_document.list_cases.json

  environment = {
    TABLE_NAME       = aws_dynamodb_table.cases.name
    DOCUMENTS_BUCKET = aws_s3_bucket.documents.bucket
    USER_POOL_ID     = aws_cognito_user_pool.main.id
    CLIENT_ID        = aws_cognito_user_pool_client.web.id
  }
}

resource "aws_lambda_function_url" "list_cases" {
  #checkov:skip=CKV_AWS_258:Public by design; every request must carry a Cognito access token, verified in code (signature, issuer, client, group)
  function_name      = module.list_cases.function_name
  authorization_type = "NONE"

  cors {
    allow_origins = concat(var.web_origins, [local.web_origin])
    allow_methods = ["GET"]
    allow_headers = ["authorization"]
    max_age       = 300
  }
}
