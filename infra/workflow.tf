# ─── Case review workflow ────────────────────────────────────────────────────
# Standard workflow (Express can't wait for a callback). The definition lives
# in workflows/case-review.asl.json.

data "aws_iam_policy_document" "workflow_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }

    # Only state machines in this account may assume the role.
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "workflow" {
  name               = "${var.project_name}-workflow-role"
  assume_role_policy = data.aws_iam_policy_document.workflow_assume.json
}

data "aws_iam_policy_document" "workflow" {
  statement {
    sid       = "UpdateCases"
    actions   = ["dynamodb:UpdateItem", "dynamodb:PutItem"]
    resources = [aws_dynamodb_table.cases.arn]
  }

  statement {
    sid       = "PublishEvents"
    actions   = ["events:PutEvents"]
    resources = [aws_cloudwatch_event_bus.cases.arn]
  }

  statement {
    sid     = "InvokeWorkflowFunctions"
    actions = ["lambda:InvokeFunction"]
    resources = [
      module.write_audit.function_arn,
      module.generate_approval_pdf.function_arn,
    ]
  }
}

resource "aws_iam_role_policy" "workflow" {
  name   = "workflow"
  role   = aws_iam_role.workflow.id
  policy = data.aws_iam_policy_document.workflow.json
}

resource "aws_sfn_state_machine" "case_review" {
  name     = "${var.project_name}-case-review"
  type     = "STANDARD"
  role_arn = aws_iam_role.workflow.arn

  definition = templatefile("${path.module}/workflows/case-review.asl.json", {
    table_name             = aws_dynamodb_table.cases.name
    write_audit_arn        = module.write_audit.function_arn
    generate_pdf_arn       = module.generate_approval_pdf.function_arn
    event_bus_name         = aws_cloudwatch_event_bus.cases.name
    review_timeout_seconds = var.review_timeout_days * 86400
  })

  depends_on = [aws_iam_role_policy.workflow]
}
