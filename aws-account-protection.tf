# AWS account protection
# Value supplied through TF_VAR_aws_account_id.

variable "aws_account_id" {
  description = "Allowed AWS account ID for Terraform deployment"
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "AWS account ID must contain exactly 12 digits."
  }
}
