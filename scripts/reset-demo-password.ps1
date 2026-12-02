# Generates a strong random password for the demo users, stores it in SSM
# Parameter Store (SecureString, free standard tier), and sets it on every
# user in the pool. Nobody ever has to type it: scripts read it from SSM,
# and -Copy puts it on the clipboard for browser sign-in.
#
# Usage (from the repo root):
#   .\scripts\reset-demo-password.ps1          # reset all demo users
#   .\scripts\reset-demo-password.ps1 -Copy    # just copy the current password

param(
    [switch]$Copy
)

$ErrorActionPreference = "Continue"
$paramName = "/safe-case-review/demo-password"

if ($Copy) {
    $pw = aws ssm get-parameter --name $paramName --with-decryption --query "Parameter.Value" --output text
    if ($LASTEXITCODE -ne 0) { throw "Couldn't read $paramName" }
    Set-Clipboard -Value $pw
    Write-Host "Demo password copied to the clipboard."
    return
}

Push-Location (Join-Path $PSScriptRoot "..\infra")
$poolId = terraform output -raw user_pool_id
Pop-Location
if (-not $poolId) { throw "Couldn't read user_pool_id from Terraform outputs" }

# 24 characters with at least one of each class the pool policy requires.
$sets = @(
    "ABCDEFGHJKLMNPQRSTUVWXYZ",
    "abcdefghijkmnopqrstuvwxyz",
    "23456789",
    "!#%+?@^_"
)
$all   = -join $sets
$chars = [System.Collections.Generic.List[char]]::new()
foreach ($s in $sets) { $chars.Add($s[[System.Security.Cryptography.RandomNumberGenerator]::GetInt32($s.Length)]) }
while ($chars.Count -lt 24) { $chars.Add($all[[System.Security.Cryptography.RandomNumberGenerator]::GetInt32($all.Length)]) }
$password = -join ($chars | Sort-Object { [System.Security.Cryptography.RandomNumberGenerator]::GetInt32([int]::MaxValue) })

aws ssm put-parameter --name $paramName --type SecureString "--value=$password" --overwrite | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Couldn't store the password in SSM" }

$usernames = aws cognito-idp list-users --user-pool-id $poolId --query "Users[].Username" --output text
foreach ($u in ($usernames -split "\s+" | Where-Object { $_ })) {
    aws cognito-idp admin-set-user-password --user-pool-id $poolId --username $u "--password=$password" --permanent
    if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to set password for $u" } else { Write-Host "Reset $u" }
}

Write-Host "Done. Stored in SSM as $paramName. Use -Copy to put it on the clipboard."
