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
