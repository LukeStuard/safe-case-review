# Lists cases as the signed-in user, or shows one case with its history.
#
# Usage (from the repo root):
#   .\scripts\test-list.ps1 -Token $token                         # my cases / review queue
#   .\scripts\test-list.ps1 -Token $token -Status APPROVED        # staff only
#   .\scripts\test-list.ps1 -Token $token -CaseId CPT-20261202-ABC123

param(
    [Parameter(Mandatory = $true)]
    [string]$Token,
    [string]$Status,
    [string]$CaseId
)

Push-Location (Join-Path $PSScriptRoot "..\infra")
$url = terraform output -raw list_cases_url
Pop-Location

if ($CaseId)     { $url += "?caseId=$CaseId" }
elseif ($Status) { $url += "?status=$Status" }

try {
    $res = Invoke-RestMethod -Method Get -Uri $url -Headers @{ Authorization = "Bearer $Token" }
    $res | ConvertTo-Json -Depth 6
}
catch {
    Write-Host "HTTP $($_.Exception.Response.StatusCode.value__)"
    Write-Host $_.ErrorDetails.Message
}
