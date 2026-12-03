# Moves every message in the SIS sync dead-letter queue back to the main
# queue, where sync-to-sis retries it. Safe to run more than once: the sync
# is idempotent, so a case is never recorded twice.
#
# Usage (from the repo root, after fixing whatever made the syncs fail):
#   .\scripts\redrive-sis-dlq.ps1

$dlqArn = terraform -chdir=infra output -raw sis_sync_dlq_arn
if (-not $dlqArn) { throw "Couldn't read sis_sync_dlq_arn from Terraform outputs" }

# With no destination given, SQS returns messages to the queue they came from.
aws sqs start-message-move-task --source-arn $dlqArn
if ($LASTEXITCODE -ne 0) { throw "Redrive failed to start" }
Write-Host "Redrive started. Check progress with:"
Write-Host "  aws sqs list-message-move-tasks --source-arn $dlqArn"
