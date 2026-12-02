# Creates the S3 bucket that holds Terraform state. Run once per account,
# before the first `terraform init`. Terraform can't create its own state
# bucket, so this one piece lives outside Terraform.
#
# Usage (with AWS_PROFILE set to your SSO profile):
#   .\scripts\bootstrap-state.ps1

# Native-command failures are checked via $LASTEXITCODE (works in PowerShell 5.1 and 7).
$ErrorActionPreference = "Continue"

$region    = "us-west-2"
$accountId = (aws sts get-caller-identity --query Account --output text)
if ($LASTEXITCODE -ne 0) { throw "Not signed in. Run: aws sso login" }

$bucket = "safe-case-review-tfstate-$accountId"
Write-Host "State bucket: $bucket ($region)"

aws s3api head-bucket --bucket $bucket 2>$null
if ($LASTEXITCODE -eq 0) {
    Write-Host "Bucket already exists, skipping create."
} else {
    aws s3api create-bucket --bucket $bucket --region $region `
        --create-bucket-configuration LocationConstraint=$region | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "create-bucket failed" }
    Write-Host "Created."
}

# Versioning: lets you recover an earlier state file if one gets corrupted.
aws s3api put-bucket-versioning --bucket $bucket `
    --versioning-configuration Status=Enabled
if ($LASTEXITCODE -ne 0) { throw "put-bucket-versioning failed" }

# Block all public access (new buckets default to this; set explicitly anyway).
aws s3api put-public-access-block --bucket $bucket `
    --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
if ($LASTEXITCODE -ne 0) { throw "put-public-access-block failed" }

# Write the gitignored backend config for `terraform init`.
# Written without a byte-order mark so Terraform parses it cleanly on PowerShell 5.1 too.
$backendFile = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\infra\backend.hcl"))
$backendText = "bucket = `"$bucket`"`nregion = `"$region`"`n"
[System.IO.File]::WriteAllText($backendFile, $backendText)

Write-Host "Wrote infra\backend.hcl. Next: cd infra; terraform init `"-backend-config=backend.hcl`""
