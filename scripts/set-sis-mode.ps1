# Simulates an outage of the mock student information system (or ends one).
#
# Usage (from the repo root):
#   .\scripts\set-sis-mode.ps1 -Mode down
#   .\scripts\set-sis-mode.ps1 -Mode up

param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("up", "down")]
    [string]$Mode
)

aws ssm put-parameter --name "/safe-case-review/mock-sis-mode" --value $Mode --overwrite | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Couldn't update the SIS mode" }
Write-Host "Mock SIS is now $Mode."
