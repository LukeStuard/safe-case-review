# Signs in a demo user and returns a Cognito access token, for testing the
# API from the terminal. The demo password is read from SSM Parameter Store
# (see reset-demo-password.ps1), so nothing is typed. Uses the admin
# (server-side) sign-in flow, so it needs your AWS SSO session.
#
# Usage (from the repo root):
#   $token = .\scripts\get-demo-token.ps1 -Email "ada.okafor@example.org"

param(
    [Parameter(Mandatory = $true)]
    [string]$Email
)

$ErrorActionPreference = "Continue"

Push-Location (Join-Path $PSScriptRoot "..\infra")
$poolId   = terraform output -raw user_pool_id
$clientId = terraform output -raw web_client_id
Pop-Location
if (-not $poolId -or -not $clientId) { throw "Couldn't read Cognito IDs from Terraform outputs" }

$password = aws ssm get-parameter --name "/safe-case-review/demo-password" --with-decryption --query "Parameter.Value" --output text
if ($LASTEXITCODE -ne 0 -or -not $password) { throw "Couldn't read the demo password from SSM. Run reset-demo-password.ps1 first." }

# Pass parameters as a JSON file so special characters in the password
# survive PowerShell's argument quoting.
$tmp = New-TemporaryFile
try {
    @{ USERNAME = $Email; PASSWORD = $password } | ConvertTo-Json -Compress |
        Set-Content -Path $tmp -Encoding ascii -NoNewline

    $token = aws cognito-idp admin-initiate-auth `
        --user-pool-id $poolId `
        --client-id $clientId `
        --auth-flow ADMIN_USER_PASSWORD_AUTH `
        --auth-parameters "file://$($tmp.FullName)" `
        --query "AuthenticationResult.AccessToken" `
        --output text
}
finally {
    Remove-Item $tmp -Force
}

if ($LASTEXITCODE -ne 0 -or -not $token -or $token -eq "None") { throw "Sign-in failed" }
$token
