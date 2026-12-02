# Submits a sample CPT application as a signed-in student.
#
# Usage (from the repo root):
#   $token = .\scripts\get-demo-token.ps1 -Email "ada.okafor@example.org"
#   .\scripts\test-submit.ps1 -Token $token

param(
    [Parameter(Mandatory = $true)]
    [string]$Token
)

Push-Location (Join-Path $PSScriptRoot "..\infra")
$url = terraform output -raw submit_case_url
Pop-Location

$body = @{
    courseCode   = "INT501"
    employerName = "Northwind Analytics"
    jobTitle     = "Data Analyst Intern"
    startDate    = "2027-01-11"
    endDate      = "2027-05-07"
    hoursPerWeek = 20
} | ConvertTo-Json

try {
    Invoke-RestMethod -Method Post -Uri $url -ContentType "application/json" `
        -Headers @{ Authorization = "Bearer $Token" } -Body $body
}
catch {
    Write-Host "HTTP $($_.Exception.Response.StatusCode.value__)"
    Write-Host $_.ErrorDetails.Message
}
