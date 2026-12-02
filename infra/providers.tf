provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.project_name
      ManagedBy = "terraform"
      Repo      = "github.com/LukeStuard/safe-case-review"
    }
  }
}
