# ─── Alerts ──────────────────────────────────────────────────────────────────
# CloudWatch alarms → SNS → email. The subscription stays "pending" until the
# confirmation link AWS emails is clicked.
#
# The topic is unencrypted on purpose: CloudWatch can't publish to a topic
# encrypted with the AWS-managed SNS key, and alarm messages carry no case data.

resource "aws_sns_topic" "alerts" {
  name = "${var.project_name}-alerts"
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Any message in the DLQ means an approval never reached the SIS.
resource "aws_cloudwatch_metric_alarm" "sis_sync_dlq" {
  alarm_name          = "${var.project_name}-sis-sync-dead-letters"
  alarm_description   = "Approved cases failed to sync to the student information system. Fix the cause, then run scripts/redrive-sis-dlq.ps1."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = aws_sqs_queue.sis_sync_dlq.name }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# A failed execution means a case stopped partway (e.g. ApprovalPdfFailed).
resource "aws_cloudwatch_metric_alarm" "workflow_failed" {
  alarm_name          = "${var.project_name}-workflow-failed"
  alarm_description   = "A case review workflow execution failed. Check the execution in the Step Functions console."
  namespace           = "AWS/States"
  metric_name         = "ExecutionsFailed"
  dimensions          = { StateMachineArn = aws_sfn_state_machine.case_review.arn }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}
