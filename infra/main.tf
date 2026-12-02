# Phase 0: no resources yet. These data sources confirm Terraform can reach
# the account through the SSO profile. Phase 1 adds storage.

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}
