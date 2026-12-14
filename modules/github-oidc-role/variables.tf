variable "role_name" {
  type        = string
  description = "Name of the IAM role. Pass the existing role's name exactly when adopting it with an import block."

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.role_name))
    error_message = "role_name must be 1 to 64 characters of letters, digits and +=,.@_-"
  }
}

variable "oidc_provider_arn" {
  type        = string
  description = "ARN of the account's existing GitHub OIDC provider. The module trusts it and never creates it."

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:oidc-provider/token\\.actions\\.githubusercontent\\.com$", var.oidc_provider_arn))
    error_message = "oidc_provider_arn must be the ARN of an IAM OIDC provider for token.actions.githubusercontent.com."
  }
}

variable "subjects" {
  type        = list(string)
  description = "GitHub OIDC subjects (the sub claim) allowed to assume the role, for example repo:<owner>/<repo>:ref:refs/heads/main. Matched exactly with StringEquals."

  validation {
    condition     = length(var.subjects) > 0
    error_message = "subjects must contain at least one subject."
  }

  validation {
    condition     = alltrue([for subject in var.subjects : startswith(subject, "repo:")])
    error_message = "Every subject must start with repo:."
  }

  validation {
    condition     = alltrue([for subject in var.subjects : !strcontains(subject, "*")])
    error_message = "A subject must not contain *: wildcard subjects are not allowed."
  }

  validation {
    condition     = alltrue([for subject in var.subjects : !strcontains(subject, "$${")])
    error_message = "A subject must not contain $${: IAM policy variables are not allowed in subjects."
  }
}

variable "policy_name" {
  type        = string
  description = "Name of the inline policy on the role. Pass the existing policy's name exactly when adopting it with an import block."

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", var.policy_name))
    error_message = "policy_name must be 1 to 128 characters of letters, digits and +=,.@_-"
  }
}

variable "policy_json" {
  type        = string
  description = "The role's permissions as an IAM policy document in JSON, attached as one inline policy. Build it with jsonencode()."

  validation {
    condition     = can(jsondecode(var.policy_json))
    error_message = "policy_json must be a valid JSON policy document."
  }

  validation {
    condition     = try(!anytrue([for statement in flatten([jsondecode(var.policy_json).Statement]) : try(statement.Effect == "Allow" && statement.NotAction != null, false)]), true)
    error_message = "policy_json must not have an Allow statement that uses NotAction."
  }
}

variable "max_session_duration" {
  type        = number
  description = "Maximum session duration in seconds for the role."
  default     = 3600

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200 seconds."
  }
}

variable "permissions_boundary_arn" {
  type        = string
  description = "ARN of the IAM policy used as the role's permissions boundary. None by default."
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy."
  }
}

variable "path" {
  type        = string
  description = "IAM path of the role. Pass the existing role's path exactly when adopting it with an import block."
  default     = "/"

  validation {
    condition     = can(regex("^(/|/[!-~]+/)$", var.path))
    error_message = "path must be / or begin and end with / and contain only printable characters."
  }
}

variable "description" {
  type        = string
  description = "Role description. None by default; pass the existing role's description exactly when adopting it with an import block."
  default     = null

  validation {
    condition     = var.description == null || length(var.description) <= 1000
    error_message = "description must be 1000 characters or fewer."
  }
}

variable "tags" {
  type        = map(string)
  description = "Tags to apply to the role."
  default     = {}
}
