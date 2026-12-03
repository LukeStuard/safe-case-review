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

output "user_pool_id" {
  value = aws_cognito_user_pool.main.id
}

output "web_client_id" {
  value = aws_cognito_user_pool_client.web.id
}

output "auth_domain" {
  description = "Managed login base URL."
  value       = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${var.region}.amazoncognito.com"
}

output "submit_case_url" {
  value = aws_lambda_function_url.submit_case.function_url
}

output "decide_case_url" {
  value = aws_lambda_function_url.decide_case.function_url
}

output "list_cases_url" {
  value = aws_lambda_function_url.list_cases.function_url
}

output "state_machine_arn" {
  value = aws_sfn_state_machine.case_review.arn
}

output "web_url" {
  value = local.web_origin
}

output "web_bucket" {
  value = aws_s3_bucket.web.bucket
}

output "web_distribution_id" {
  value = aws_cloudfront_distribution.web.id
}

output "web_config_json" {
  description = "Same content as /config.json; deploy-web.ps1 copies it for local dev."
  value       = aws_s3_object.web_config.content
}

output "sis_sync_dlq_arn" {
  value = aws_sqs_queue.sis_sync_dlq.arn
}
