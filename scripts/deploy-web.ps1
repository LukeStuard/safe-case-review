# Builds the React app and publishes it to the web bucket behind CloudFront.
# config.json is managed by Terraform and left alone here.
#
# Usage (from the repo root, after `terraform apply`):
#   .\scripts\deploy-web.ps1

$ErrorActionPreference = "Continue"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")

Push-Location (Join-Path $root "infra")
$bucket = terraform output -raw web_bucket
$distId = terraform output -raw web_distribution_id
$webUrl = terraform output -raw web_url
$configJson = terraform output -raw web_config_json
Pop-Location
if (-not $bucket -or -not $distId) { throw "Couldn't read web outputs from Terraform" }

# Same config for local dev (`npm run dev`); gitignored.
New-Item -ItemType Directory -Force -Path (Join-Path $root "web\public") | Out-Null
$configPath = Join-Path $root "web\public\config.json"
[System.IO.File]::WriteAllText($configPath, $configJson)

Push-Location (Join-Path $root "web")
npm run build
$buildOk = $LASTEXITCODE -eq 0
Pop-Location
if (-not $buildOk) { throw "Web build failed" }

$dist = Join-Path $root "web\dist"

# Hashed asset files never change, so browsers may cache them for a year.
aws s3 sync "$dist\assets" "s3://$bucket/assets" --delete --cache-control "public, max-age=31536000, immutable"
if ($LASTEXITCODE -ne 0) { throw "Asset upload failed" }

# index.html must always be revalidated so new asset hashes are picked up.
aws s3 cp "$dist\index.html" "s3://$bucket/index.html" --cache-control "no-cache" --content-type "text/html; charset=utf-8"
if ($LASTEXITCODE -ne 0) { throw "index.html upload failed" }

# Clear any copy CloudFront cached before the first deploy.
aws cloudfront create-invalidation --distribution-id $distId --paths "/" "/index.html" | Out-Null

Write-Host "Deployed. Open $webUrl"
