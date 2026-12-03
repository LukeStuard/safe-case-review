variable "region" {
  description = "AWS region for all resources."
  type        = string
  default     = "us-west-2"
}

variable "project_name" {
  description = "Prefix for resource names and the Project tag."
  type        = string
  default     = "safe-case-review"
}

variable "audit_retention_days" {
  description = "Object Lock COMPLIANCE retention for audit records. Short for the demo; production would use years."
  type        = number
  default     = 7
}

variable "auth_callback_urls" {
  description = "Extra places Cognito may redirect after sign-in (local dev). The CloudFront URL is always added."
  type        = list(string)
  default     = ["http://localhost:5173/"]
}

variable "auth_logout_urls" {
  description = "Extra places Cognito may redirect after sign-out (local dev). The CloudFront URL is always added."
  type        = list(string)
  default     = ["http://localhost:5173/"]
}

variable "web_origins" {
  description = "Extra browser origins allowed to call the API (local dev). The CloudFront origin is always added."
  type        = list(string)
  default     = ["http://localhost:5173"]
}

variable "review_timeout_days" {
  description = "How long a case waits for a staff decision before it expires."
  type        = number
  default     = 14
}

variable "alert_email" {
  description = "Where alarm emails go. Set in terraform.tfvars (gitignored)."
  type        = string
}
