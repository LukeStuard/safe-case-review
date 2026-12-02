terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.74"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.8"
    }
  }

  # Partial backend config: bucket and region come from backend.hcl
  # (gitignored; see backend.hcl.example), so the account ID stays out of the repo.
  backend "s3" {
    key          = "safe-case-review/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}
