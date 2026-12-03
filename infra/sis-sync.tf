# ─── Approval → student information system sync ─────────────────────────────
#
#   workflow ──CaseApproved──▶ EventBridge bus ──rule──▶ SQS queue ──▶ sync-to-sis ──▶ mock SIS
#                                                           │
#                                                           └─ 3 failed receives ─▶ dead-letter queue ─▶ alarm

resource "aws_cloudwatch_event_bus" "cases" {
  name = "${var.project_name}-events"
}

resource "aws_cloudwatch_event_rule" "case_approved" {
  name           = "${var.project_name}-case-approved"
  event_bus_name = aws_cloudwatch_event_bus.cases.name
  description    = "Approved cases go to the SIS sync queue"

  event_pattern = jsonencode({
    source        = ["safe-case-review.workflow"]
    "detail-type" = ["CaseApproved"]
  })
}

resource "aws_sqs_queue" "sis_sync_dlq" {
  name                      = "${var.project_name}-sis-sync-dlq"
  message_retention_seconds = 1209600 # 14 days, the maximum
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "sis_sync" {
  name                       = "${var.project_name}-sis-sync"
  visibility_timeout_seconds = 120 # well above the function timeout, so in-flight messages aren't redelivered
  message_retention_seconds  = 345600
  sqs_managed_sse_enabled    = true

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.sis_sync_dlq.arn
    maxReceiveCount     = 3
  })
}

# Let the DLQ accept redrives back to its source queue.
resource "aws_sqs_queue_redrive_allow_policy" "sis_sync_dlq" {
  queue_url = aws_sqs_queue.sis_sync_dlq.id

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.sis_sync.arn]
  })
}

# Only this one EventBridge rule may send to the queue.
data "aws_iam_policy_document" "sis_sync_queue" {
  statement {
    sid       = "FromCaseApprovedRule"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.sis_sync.arn]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_cloudwatch_event_rule.case_approved.arn]
    }
  }
}

resource "aws_sqs_queue_policy" "sis_sync" {
  queue_url = aws_sqs_queue.sis_sync.id
  policy    = data.aws_iam_policy_document.sis_sync_queue.json
}

resource "aws_cloudwatch_event_target" "case_approved_to_queue" {
  rule           = aws_cloudwatch_event_rule.case_approved.name
  event_bus_name = aws_cloudwatch_event_bus.cases.name
  target_id      = "sis-sync-queue"
  arn            = aws_sqs_queue.sis_sync.arn
}

# ─── Mock student information system ────────────────────────────────────────

resource "aws_dynamodb_table" "mock_sis" {
  #checkov:skip=CKV2_AWS_16:Fixed capacity on purpose, inside the always-free allowance
  #checkov:skip=CKV_AWS_119:Mock system with synthetic data; AWS owned key encryption
  #checkov:skip=CKV_AWS_28:Mock system; nothing to recover
  name           = "${var.project_name}-mock-sis"
  billing_mode   = "PROVISIONED"
  read_capacity  = 1 # cases table + indexes use 15 of the 25 always-free units
  write_capacity = 1
  hash_key       = "caseId"

  attribute {
    name = "caseId"
    type = "S"
  }
}

# "up" or "down". Flip with scripts/set-sis-mode.ps1 to simulate an outage.
resource "aws_ssm_parameter" "mock_sis_mode" {
  #checkov:skip=CKV2_AWS_34:Holds "up" or "down", not a secret
  name  = "/${var.project_name}/mock-sis-mode"
  type  = "String"
  value = "up"

  # The demo script changes this; don't fight it on the next apply.
  lifecycle {
    ignore_changes = [value]
  }
}

data "aws_iam_policy_document" "mock_sis" {
  statement {
    sid       = "StudentRecords"
    actions   = ["dynamodb:PutItem", "dynamodb:GetItem"]
    resources = [aws_dynamodb_table.mock_sis.arn]
  }

  statement {
    sid       = "ReadOutageSwitch"
    actions   = ["ssm:GetParameter"]
    resources = [aws_ssm_parameter.mock_sis_mode.arn]
  }
}

module "mock_sis" {
  source = "./modules/lambda"

  name        = "${var.project_name}-mock-sis"
  source_dir  = "${path.module}/../app/dist/mock-sis"
  policy_json = data.aws_iam_policy_document.mock_sis.json

  environment = {
    SIS_TABLE_NAME = aws_dynamodb_table.mock_sis.name
    MODE_PARAMETER = aws_ssm_parameter.mock_sis_mode.name
  }
}

# ─── sync-to-sis ─────────────────────────────────────────────────────────────

data "aws_iam_policy_document" "sync_to_sis" {
  statement {
    sid       = "ConsumeQueue"
    actions   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
    resources = [aws_sqs_queue.sis_sync.arn]
  }

  statement {
    sid       = "ReadAndMarkCase"
    actions   = ["dynamodb:GetItem", "dynamodb:UpdateItem", "dynamodb:PutItem"]
    resources = [aws_dynamodb_table.cases.arn]
  }

  statement {
    sid     = "CallSisAndAudit"
    actions = ["lambda:InvokeFunction"]
    resources = [
      module.mock_sis.function_arn,
      module.write_audit.function_arn,
    ]
  }
}

module "sync_to_sis" {
  source = "./modules/lambda"

  name            = "${var.project_name}-sync-to-sis"
  source_dir      = "${path.module}/../app/dist/sync-to-sis"
  policy_json     = data.aws_iam_policy_document.sync_to_sis.json
  timeout_seconds = 20

  environment = {
    TABLE_NAME          = aws_dynamodb_table.cases.name
    SIS_FUNCTION_NAME   = module.mock_sis.function_name
    AUDIT_FUNCTION_NAME = module.write_audit.function_name
  }
}

resource "aws_lambda_event_source_mapping" "sis_sync" {
  event_source_arn        = aws_sqs_queue.sis_sync.arn
  function_name           = module.sync_to_sis.function_arn
  batch_size              = 5
  function_response_types = ["ReportBatchItemFailures"]

  scaling_config {
    maximum_concurrency = 2
  }

  # Lambda checks the role's SQS permissions when the mapping is created, so
  # the module's policies must exist first.
  depends_on = [module.sync_to_sis]
}
