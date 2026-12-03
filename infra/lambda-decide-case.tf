# ─── decide-case ─────────────────────────────────────────────────────────────
# Staff approve or deny a case by resuming its paused workflow.

data "aws_iam_policy_document" "decide_case" {
  statement {
    sid       = "ReadCase"
    actions   = ["dynamodb:GetItem"]
    resources = [aws_dynamodb_table.cases.arn]
  }

  statement {
    sid       = "ReadReviewerProfile"
    actions   = ["cognito-idp:AdminGetUser"]
    resources = [aws_cognito_user_pool.main.arn]
  }

  # SendTaskSuccess has no resource-level permissions in IAM, so this can't
  # be scoped to one state machine. The single-use callback token is the
  # real authorization: this function only ever reads tokens from its own
  # table, and only for cases awaiting review.
  statement {
    sid       = "ResumeWorkflow"
    actions   = ["states:SendTaskSuccess"]
    resources = ["*"]
  }
}

module "decide_case" {
  source = "./modules/lambda"

  name        = "${var.project_name}-decide-case"
  source_dir  = "${path.module}/../app/dist/decide-case"
  policy_json = data.aws_iam_policy_document.decide_case.json

  environment = {
    TABLE_NAME   = aws_dynamodb_table.cases.name
    USER_POOL_ID = aws_cognito_user_pool.main.id
    CLIENT_ID    = aws_cognito_user_pool_client.web.id
  }
}

resource "aws_lambda_function_url" "decide_case" {
  #checkov:skip=CKV_AWS_258:Public by design; every request must carry a Cognito access token, verified in code (signature, issuer, client, group)
  function_name      = module.decide_case.function_name
  authorization_type = "NONE"

  cors {
    allow_origins = concat(var.web_origins, [local.web_origin])
    allow_methods = ["POST"]
    allow_headers = ["authorization", "content-type"]
    max_age       = 300
  }
}
