variable "region" {
  type        = string
  description = "AWS region the key lives in. Scopes the CloudWatch Logs service principal and encryption context in the key policy."

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", var.region))
    error_message = "region must be an AWS region name of the form <area>-<direction>-<number>."
  }
}

variable "account_id" {
  type        = string
  description = "12-digit ID of the AWS account that owns the key. Used for the root principal and the log-group encryption context."

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be a 12-digit AWS account ID."
  }
}

variable "description" {
  type        = string
  description = "Key description. Pass the existing key's description exactly when adopting it with an import block."

  validation {
    condition     = length(trimspace(var.description)) > 0
    error_message = "description must not be empty."
  }
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to the key."
  default     = {}
}
