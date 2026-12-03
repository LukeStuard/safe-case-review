# ─── Alerts ──────────────────────────────────────────────────────────────────
# CloudWatch alarms → SNS → email. The subscription stays "pending" until the
# confirmation link AWS emails is clicked.
#
# The topic is unencrypted on purpose: CloudWatch can't publish to a topic
# encrypted with the AWS-managed SNS key, and alarm messages carry no case data.

resource "aws_sns_topic" "alerts" {
  #checkov:skip=CKV_AWS_26:CloudWatch alarms can't publish to a topic encrypted with the AWS-managed SNS key, and a customer managed key costs $1/month; alarm messages contain no case data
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

# Early warning that doesn't depend on SQS metrics. A dead-letter queue sits
# idle most of the time, and SQS stops sending metrics for a queue after six
# hours without activity, so the DLQ alarm above can lag by up to 15 minutes
# the first time a message lands. This fires on the first failed attempt.
resource "aws_cloudwatch_log_metric_filter" "sis_sync_failures" {
  name           = "${var.project_name}-sis-sync-failures"
  log_group_name = module.sync_to_sis.log_group_name
  pattern        = "\"SIS sync failed\""

  metric_transformation {
    name      = "SisSyncFailures"
    namespace = "SafeCaseReview"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "sis_sync_failures" {
  alarm_name          = "${var.project_name}-sis-sync-failing"
  alarm_description   = "SIS sync attempts are failing. SQS will retry; after 3 failures the case moves to the dead-letter queue."
  namespace           = "SafeCaseReview"
  metric_name         = aws_cloudwatch_log_metric_filter.sis_sync_failures.metric_transformation[0].name
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
}
