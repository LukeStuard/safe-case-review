# One Lambda function with its own log group and its own IAM role.
# The caller passes the role's permissions as a policy document, so every
# function's access is written out explicitly where it's used.

terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    archive = {
      source = "hashicorp/archive"
    }
  }
}

data "archive_file" "this" {
  type        = "zip"
  source_dir  = var.source_dir
  output_path = "${path.root}/.build/${var.name}.zip"
}

resource "aws_cloudwatch_log_group" "this" {
  #checkov:skip=CKV_AWS_158:Encrypted at rest by CloudWatch by default; a customer managed KMS key costs $1/month per key, outside this zero-cost demo
  #checkov:skip=CKV_AWS_338:14-day retention for a demo; production retention would follow the institution's records policy
  name              = "/aws/lambda/${var.name}"
  retention_in_days = var.log_retention_days
}

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "${var.name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

# Logging: this function's own log group only.
data "aws_iam_policy_document" "logs" {
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.this.arn}:*"]
  }
}

resource "aws_iam_role_policy" "logs" {
  name   = "logs"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.logs.json
}

resource "aws_iam_role_policy" "app" {
  name   = "app"
  role   = aws_iam_role.this.id
  policy = var.policy_json
}

resource "aws_lambda_function" "this" {
  #checkov:skip=CKV_AWS_116:Never invoked asynchronously (function URLs, Step Functions, and an SQS mapping with its own DLQ), so a function-level DLQ would never receive anything
  #checkov:skip=CKV_AWS_117:No VPC resources to reach; a VPC would add NAT gateway cost and cold-start latency with no security benefit here
  #checkov:skip=CKV_AWS_115:Reserved concurrency is limited on new/low-usage accounts; the SQS consumer is capped with maximum_concurrency instead
  #checkov:skip=CKV_AWS_173:Environment variables hold only resource names and IDs, no secrets; secrets live in SSM Parameter Store
  #checkov:skip=CKV_AWS_272:Code signing (AWS Signer) is out of scope for the demo; builds are reproducible from package-lock.json
  #checkov:skip=CKV_AWS_50:Tried and reverted. Lambda's built-in tracing only records function boundaries; tracing calls to other services needs the X-Ray SDK (end of support Feb 2027) or OpenTelemetry, which doesn't auto-instrument pre-bundled code. Not worth two extra "*" IAM statements
  function_name    = var.name
  role             = aws_iam_role.this.arn
  runtime          = "nodejs24.x"
  architectures    = ["arm64"]
  handler          = "index.handler"
  filename         = data.archive_file.this.output_path
  source_code_hash = data.archive_file.this.output_base64sha256
  memory_size      = var.memory_mb
  timeout          = var.timeout_seconds

  environment {
    variables = var.environment
  }

  # Explicit, because omitting the block leaves a previously enabled
  # setting in place (tracing was tried and reverted; see CKV_AWS_50 above).
  tracing_config {
    mode = "PassThrough"
  }

  logging_config {
    log_format            = "JSON"
    log_group             = aws_cloudwatch_log_group.this.name
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  depends_on = [
    aws_iam_role_policy.logs,
    aws_cloudwatch_log_group.this,
  ]
}
