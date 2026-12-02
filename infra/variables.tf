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
  description = "Where Cognito may redirect after sign-in. Localhost for now; the CloudFront URL is added in Phase 4."
  type        = list(string)
  default     = ["http://localhost:5173/callback"]
}

variable "auth_logout_urls" {
  description = "Where Cognito may redirect after sign-out."
  type        = list(string)
  default     = ["http://localhost:5173/"]
}

variable "web_origins" {
  description = "Browser origins allowed to call the API (CORS). Localhost for now; CloudFront is added in Phase 4."
  type        = list(string)
  default     = ["http://localhost:5173"]
}

variable "review_timeout_days" {
  description = "How long a case waits for a staff decision before it expires."
  type        = number
  default     = 14
}
