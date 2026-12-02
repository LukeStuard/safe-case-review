output "caller_arn" {
  description = "Identity Terraform is running as (should be the SSO role, never root)."
  value       = data.aws_caller_identity.current.arn
}

output "region" {
  description = "Region Terraform is deploying to."
  value       = data.aws_region.current.region
}
