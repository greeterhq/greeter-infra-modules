variable "table_name" {
  type        = string
  description = "Physical name of the table. Pass the existing table's name exactly when adopting it with an import block."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]{3,255}$", var.table_name))
    error_message = "table_name must be 3 to 255 characters of letters, digits, _, - or ."
  }
}

variable "ttl_attribute" {
  type        = string
  description = "Name of the item attribute that holds the TTL expiry time (epoch seconds)."
  default     = "expires_at"

  validation {
    condition     = length(trimspace(var.ttl_attribute)) > 0
    error_message = "ttl_attribute must not be empty."
  }
}

variable "deletion_protection_enabled" {
  type        = bool
  description = "Whether the table has deletion protection. Defaults to true."
  default     = true
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to the table."
  default     = {}
}
