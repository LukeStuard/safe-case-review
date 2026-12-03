# Starts the review workflow for a case that was saved but never got one
# (e.g. StartExecution failed right after the database write).
#
# Safe by design: executions are named after the case ID, so if a workflow
# already exists for this case, Step Functions refuses to start a second.
#
# Usage (from the repo root):
#   .\scripts\restart-stuck-case.ps1 -CaseId CPT-20261202-ABC123

param(
    [Parameter(Mandatory = $true)]
    [string]$CaseId
)

$table = terraform -chdir=infra output -raw cases_table_name
$smArn = terraform -chdir=infra output -raw state_machine_arn

$key = @{ pk = @{ S = "CASE#$CaseId" }; sk = @{ S = "META" } } | ConvertTo-Json -Compress
$item = aws dynamodb get-item --table-name $table --key $key --consistent-read --output json | ConvertFrom-Json
if (-not $item.Item) { throw "Case $CaseId not found" }

$status = $item.Item.status.S
if ($status -ne "SUBMITTED") { throw "Case $CaseId is $status; only SUBMITTED cases are waiting for a workflow" }

$executionInput = @{
    caseId          = $CaseId
    studentUsername = $item.Item.studentUsername.S
    submittedAt     = $item.Item.submittedAt.S
} | ConvertTo-Json -Compress

aws stepfunctions start-execution --state-machine-arn $smArn --name $CaseId --input $executionInput
if ($LASTEXITCODE -ne 0) { throw "Couldn't start the workflow (it may already exist for this case)" }
Write-Host "Workflow started for $CaseId."
