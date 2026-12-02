# Creates synthetic demo users in the Cognito pool, sets a permanent password
# for each, and puts them in groups. No invitation emails are sent, so the
# addresses don't need a real mailbox.
#
# Usage (from the repo root, after `terraform apply`):
#   .\scripts\create-demo-users.ps1 -Domain "example.org"
# You'll be prompted once for the password to give all three demo users.

param(
    [Parameter(Mandatory = $true)]
    [string]$Domain
)

$ErrorActionPreference = "Continue"

Push-Location (Join-Path $PSScriptRoot "..\infra")
$poolId = terraform output -raw user_pool_id
Pop-Location
if ($LASTEXITCODE -ne 0 -or -not $poolId) { throw "Couldn't read user_pool_id from Terraform outputs" }

$secure   = Read-Host "Password for the demo users (12+ chars, upper, lower, number, symbol)" -AsSecureString
$password = [System.Net.NetworkCredential]::new("", $secure).Password

# Synthetic people only.
$users = @(
    @{ Local = "ada.okafor";      Name = "Ada Okafor";      Group = "student" },
    @{ Local = "mateo.lindqvist"; Name = "Mateo Lindqvist"; Group = "student" },
    @{ Local = "priya.halvorsen"; Name = "Priya Halvorsen"; Group = "staff" }
)

foreach ($u in $users) {
    $email = "$($u.Local)@$Domain"
    Write-Host "Creating $email ($($u.Group))"

    aws cognito-idp admin-create-user `
        --user-pool-id $poolId `
        --username $email `
        --user-attributes "Name=email,Value=$email" "Name=email_verified,Value=true" "Name=name,Value=$($u.Name)" `
        --message-action SUPPRESS | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Warning "  create failed (already exists?)" }

    aws cognito-idp admin-set-user-password `
        --user-pool-id $poolId `
        --username $email `
        --password $password `
        --permanent
    if ($LASTEXITCODE -ne 0) { Write-Warning "  set-password failed (check the password policy)" }

    aws cognito-idp admin-add-user-to-group `
        --user-pool-id $poolId `
        --username $email `
        --group-name $u.Group
    if ($LASTEXITCODE -ne 0) { Write-Warning "  add-to-group failed" }
}

Write-Host "Done. All three users can sign in with the password you entered."
