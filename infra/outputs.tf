output "caller_arn" {
  description = "Identity Terraform is running as (should be the SSO role, never root)."
  value       = data.aws_caller_identity.current.arn
}

output "region" {
  description = "Region Terraform is deploying to."
  value       = data.aws_region.current.region
}

output "cases_table_name" {
  value = aws_dynamodb_table.cases.name
}

output "documents_bucket" {
  value = aws_s3_bucket.documents.bucket
}

output "audit_bucket" {
  value = aws_s3_bucket.audit.bucket
}
