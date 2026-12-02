data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  # S3 bucket names are global, so suffix them with the account ID.
  documents_bucket_name = "${var.project_name}-documents-${local.account_id}"
  audit_bucket_name     = "${var.project_name}-audit-${local.account_id}"
}
