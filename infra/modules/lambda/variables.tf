variable "name" {
  description = "Function name (also used for the role and log group)."
  type        = string
}

variable "source_dir" {
  description = "Folder holding the bundled index.mjs."
  type        = string
}

variable "policy_json" {
  description = "IAM policy for everything the function does besides logging."
  type        = string
}

variable "environment" {
  description = "Environment variables."
  type        = map(string)
  default     = {}
}

variable "memory_mb" {
  type    = number
  default = 256
}

variable "timeout_seconds" {
  type    = number
  default = 10
}

variable "log_retention_days" {
  type    = number
  default = 14
}
