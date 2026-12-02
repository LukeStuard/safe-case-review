# Approves or denies a case as the signed-in staff user.
#
# Usage (from the repo root):
#   .\scripts\test-decide.ps1 -Token $token -CaseId CPT-20261202-ABC123 -Decision APPROVED
#   .\scripts\test-decide.ps1 -Token $token -CaseId CPT-20261202-ABC123 -Decision DENIED -Note "Offer letter missing"

param(
    [Parameter(Mandatory = $true)]
    [string]$Token,
    [Parameter(Mandatory = $true)]
    [string]$CaseId,
    [Parameter(Mandatory = $true)]
    [ValidateSet("APPROVED", "DENIED")]
    [string]$Decision,
    [string]$Note = ""
)

Push-Location (Join-Path $PSScriptRoot "..\infra")
$url = terraform output -raw decide_case_url
Pop-Location

$body = @{ caseId = $CaseId; decision = $Decision; note = $Note } | ConvertTo-Json

try {
    Invoke-RestMethod -Method Post -Uri $url -ContentType "application/json" `
        -Headers @{ Authorization = "Bearer $Token" } -Body $body
}
catch {
    Write-Host "HTTP $($_.Exception.Response.StatusCode.value__)"
    Write-Host $_.ErrorDetails.Message
}
