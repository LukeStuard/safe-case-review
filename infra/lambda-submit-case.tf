# ─── submit-case ─────────────────────────────────────────────────────────────
# Students submit a CPT application. Build first: `npm run build` in app/.

data "aws_iam_policy_document" "submit_case" {
  # Write the new case and its first history event (TransactWriteItems
  # is authorized as PutItem per item).
  statement {
    sid       = "WriteNewCase"
    actions   = ["dynamodb:PutItem"]
    resources = [aws_dynamodb_table.cases.arn]
  }

  # Start the review workflow for the new case (that state machine only).
  statement {
    sid       = "StartReview"
    actions   = ["states:StartExecution"]
    resources = [aws_sfn_state_machine.case_review.arn]
  }

  # Snapshot the student's name and email from the directory.
  statement {
    sid       = "ReadStudentProfile"
    actions   = ["cognito-idp:AdminGetUser"]
    resources = [aws_cognito_user_pool.main.arn]
  }
}

module "submit_case" {
  source = "./modules/lambda"

  name        = "${var.project_name}-submit-case"
  source_dir  = "${path.module}/../app/dist/submit-case"
  policy_json = data.aws_iam_policy_document.submit_case.json

  environment = {
    TABLE_NAME        = aws_dynamodb_table.cases.name
    USER_POOL_ID      = aws_cognito_user_pool.main.id
    CLIENT_ID         = aws_cognito_user_pool_client.web.id
    STATE_MACHINE_ARN = aws_sfn_state_machine.case_review.arn
  }
}

# Public URL; every request is authenticated in code with a Cognito access
# token. Terraform adds the two resource-policy permissions a NONE-auth URL
# needs (InvokeFunctionUrl, and InvokeFunction limited to calls via the URL).
resource "aws_lambda_function_url" "submit_case" {
  #checkov:skip=CKV_AWS_258:Public by design; every request must carry a Cognito access token, verified in code (signature, issuer, client, group)
  function_name      = module.submit_case.function_name
  authorization_type = "NONE"

  cors {
    allow_origins = concat(var.web_origins, [local.web_origin])
    allow_methods = ["POST"]
    allow_headers = ["authorization", "content-type"]
    max_age       = 300
  }
}
