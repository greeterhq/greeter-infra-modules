variable "region" {
  type        = string
  description = "AWS region of the stack. Scopes the canary role's log group ARN and the dashboard widgets."

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", var.region))
    error_message = "region must be an AWS region name of the form <area>-<direction>-<number>."
  }
}

variable "account_id" {
  type        = string
  description = "12-digit ID of the AWS account that owns the stack. Scopes the canary role's log group ARN."

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be a 12-digit AWS account ID."
  }
}

variable "stack_name" {
  type        = string
  description = "Name of the stack. It is the Stack dimension of the request metrics, and the default dashboard name is <stack_name>-slo."

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{0,127}$", var.stack_name))
    error_message = "stack_name must start with a letter and have at most 128 letters, digits or hyphens."
  }
}

variable "kms_key_arn" {
  type        = string
  description = "ARN of the KMS key that encrypts the paging topic and the canary artifacts bucket. The canary role is granted kms:GenerateDataKey and kms:Decrypt on it."

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<id>), not an alias."
  }
}

variable "api_id" {
  type        = string
  description = "ID of the HTTP API that the 5xx and latency alarms and the latency widget read."

  validation {
    condition     = can(regex("^[a-z0-9]{10}$", var.api_id))
    error_message = "api_id must be a 10-character API Gateway API ID of lowercase letters and digits."
  }
}

variable "api_endpoint" {
  type        = string
  description = "Endpoint URL of the HTTP API. The canary reads it as GREETER_BASE_URL."

  validation {
    condition     = can(regex("^https://[^ ]+$", var.api_endpoint))
    error_message = "api_endpoint must be an https:// URL with no spaces."
  }
}

variable "topic_name" {
  type        = string
  description = "Name of the paging SNS topic."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,256}$", var.topic_name))
    error_message = "topic_name must be 1 to 256 letters, digits, hyphens or underscores."
  }
}

variable "topic_display_name" {
  type        = string
  description = "Display name of the paging topic."
  default     = "greeter-http paging alarms"

  validation {
    condition     = length(trimspace(var.topic_display_name)) > 0
    error_message = "topic_display_name must not be blank."
  }
}

variable "alarm_email" {
  type        = string
  description = "Email address subscribed to the paging topic. Leave empty to create the topic with no subscription. It is personal data, so the variable is sensitive and stays out of plan output; the state still holds it."
  default     = ""
  sensitive   = true

  validation {
    condition     = var.alarm_email == "" || can(regex("^[^@ ]+@[^@ ]+\\.[^@ ]+$", var.alarm_email))
    error_message = "alarm_email must be empty or an email address of the form name@domain.tld."
  }
}

variable "http_5xx_alarm_name" {
  type        = string
  description = "Name of the HTTP API 5xx alarm."

  validation {
    condition     = length(trimspace(var.http_5xx_alarm_name)) > 0 && length(var.http_5xx_alarm_name) <= 255
    error_message = "http_5xx_alarm_name must be 1 to 255 characters and not blank."
  }
}

variable "http_latency_p95_alarm_name" {
  type        = string
  description = "Name of the HTTP API p95 latency alarm."

  validation {
    condition     = length(trimspace(var.http_latency_p95_alarm_name)) > 0 && length(var.http_latency_p95_alarm_name) <= 255
    error_message = "http_latency_p95_alarm_name must be 1 to 255 characters and not blank."
  }
}

variable "fast_burn_long_alarm_name" {
  type        = string
  description = "Name of the long-window fast-burn alarm (1 hour by default)."

  validation {
    condition     = length(trimspace(var.fast_burn_long_alarm_name)) > 0 && length(var.fast_burn_long_alarm_name) <= 255
    error_message = "fast_burn_long_alarm_name must be 1 to 255 characters and not blank."
  }

  validation {
    condition     = !can(regex("[\"\\\\]", var.fast_burn_long_alarm_name))
    error_message = "fast_burn_long_alarm_name must not contain a double quote or a backslash, because the composite alarm rule quotes the name."
  }
}

variable "fast_burn_short_alarm_name" {
  type        = string
  description = "Name of the short-window fast-burn alarm (5 minutes by default)."

  validation {
    condition     = length(trimspace(var.fast_burn_short_alarm_name)) > 0 && length(var.fast_burn_short_alarm_name) <= 255
    error_message = "fast_burn_short_alarm_name must be 1 to 255 characters and not blank."
  }

  validation {
    condition     = !can(regex("[\"\\\\]", var.fast_burn_short_alarm_name))
    error_message = "fast_burn_short_alarm_name must not contain a double quote or a backslash, because the composite alarm rule quotes the name."
  }
}

variable "slow_burn_long_alarm_name" {
  type        = string
  description = "Name of the long-window slow-burn alarm (6 hours by default)."

  validation {
    condition     = length(trimspace(var.slow_burn_long_alarm_name)) > 0 && length(var.slow_burn_long_alarm_name) <= 255
    error_message = "slow_burn_long_alarm_name must be 1 to 255 characters and not blank."
  }

  validation {
    condition     = !can(regex("[\"\\\\]", var.slow_burn_long_alarm_name))
    error_message = "slow_burn_long_alarm_name must not contain a double quote or a backslash, because the composite alarm rule quotes the name."
  }
}

variable "slow_burn_short_alarm_name" {
  type        = string
  description = "Name of the short-window slow-burn alarm (30 minutes by default)."

  validation {
    condition     = length(trimspace(var.slow_burn_short_alarm_name)) > 0 && length(var.slow_burn_short_alarm_name) <= 255
    error_message = "slow_burn_short_alarm_name must be 1 to 255 characters and not blank."
  }

  validation {
    condition     = !can(regex("[\"\\\\]", var.slow_burn_short_alarm_name))
    error_message = "slow_burn_short_alarm_name must not contain a double quote or a backslash, because the composite alarm rule quotes the name."
  }
}

variable "fast_burn_page_alarm_name" {
  type        = string
  description = "Name of the composite alarm that pages when both fast-burn windows are in ALARM."

  validation {
    condition     = length(trimspace(var.fast_burn_page_alarm_name)) > 0 && length(var.fast_burn_page_alarm_name) <= 255
    error_message = "fast_burn_page_alarm_name must be 1 to 255 characters and not blank."
  }
}

variable "slow_burn_ticket_alarm_name" {
  type        = string
  description = "Name of the composite alarm that raises a ticket when both slow-burn windows are in ALARM."

  validation {
    condition     = length(trimspace(var.slow_burn_ticket_alarm_name)) > 0 && length(var.slow_burn_ticket_alarm_name) <= 255
    error_message = "slow_burn_ticket_alarm_name must be 1 to 255 characters and not blank."
  }
}

variable "canary_success_alarm_name" {
  type        = string
  description = "Name of the alarm on the canary's success percentage."

  validation {
    condition     = length(trimspace(var.canary_success_alarm_name)) > 0 && length(var.canary_success_alarm_name) <= 255
    error_message = "canary_success_alarm_name must be 1 to 255 characters and not blank."
  }
}

variable "dashboard_name" {
  type        = string
  description = "Name of the SLO dashboard. Defaults to <stack_name>-slo when null."
  default     = null

  validation {
    condition     = var.dashboard_name == null ? true : can(regex("^[a-zA-Z0-9_-]{1,255}$", var.dashboard_name))
    error_message = "dashboard_name must be null or 1 to 255 letters, digits, hyphens or underscores."
  }
}

variable "bucket_name" {
  type        = string
  description = "Name of the canary artifacts bucket."

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must be an S3 bucket name: 3 to 63 lowercase letters, digits, dots or hyphens, starting and ending with a letter or digit."
  }
}

variable "canary_role_name" {
  type        = string
  description = "Name of the canary's IAM execution role."

  validation {
    condition     = can(regex("^[a-zA-Z0-9+=,.@_-]{1,64}$", var.canary_role_name))
    error_message = "canary_role_name must be 1 to 64 letters, digits or the characters +=,.@_-."
  }
}

variable "canary_name" {
  type        = string
  description = "Name of the Synthetics canary. CloudWatch Synthetics limits it to 21 characters."

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,21}$", var.canary_name))
    error_message = "canary_name must be 1 to 21 characters of lowercase letters, digits, hyphens or underscores."
  }
}

variable "http_5xx_threshold" {
  type        = number
  description = "The 5xx alarm fires when the average of the 5xx metric is above this value."
  default     = 0.05

  validation {
    condition     = var.http_5xx_threshold >= 0
    error_message = "http_5xx_threshold must be at least 0."
  }
}

variable "latency_p95_threshold_ms" {
  type        = number
  description = "The p95 latency alarm fires above this many milliseconds. It is also the latency objective on the SLO dashboard."
  default     = 300

  validation {
    condition     = var.latency_p95_threshold_ms > 0
    error_message = "latency_p95_threshold_ms must be greater than 0."
  }
}

variable "error_budget" {
  type        = number
  description = "Error budget of the availability SLO, as a fraction of requests (0.001 is 99.9 percent availability)."
  default     = 0.001

  validation {
    condition     = var.error_budget > 0 && var.error_budget < 1
    error_message = "error_budget must be greater than 0 and less than 1."
  }
}

variable "fast_burn_rate" {
  type        = number
  description = "Burn rate, as a multiple of the error budget, at which the fast-burn alarms fire."
  default     = 14.4

  validation {
    condition     = var.fast_burn_rate > 0
    error_message = "fast_burn_rate must be greater than 0."
  }
}

variable "slow_burn_rate" {
  type        = number
  description = "Burn rate, as a multiple of the error budget, at which the slow-burn alarms fire."
  default     = 6

  validation {
    condition     = var.slow_burn_rate > 0
    error_message = "slow_burn_rate must be greater than 0."
  }
}

variable "fast_burn_long_period" {
  type        = number
  description = "Period in seconds of the long fast-burn window."
  default     = 3600

  validation {
    condition     = floor(var.fast_burn_long_period) == var.fast_burn_long_period && var.fast_burn_long_period >= 60 && var.fast_burn_long_period % 60 == 0
    error_message = "fast_burn_long_period must be a whole number of seconds that is a multiple of 60."
  }
}

variable "fast_burn_short_period" {
  type        = number
  description = "Period in seconds of the short fast-burn window."
  default     = 300

  validation {
    condition     = floor(var.fast_burn_short_period) == var.fast_burn_short_period && var.fast_burn_short_period >= 60 && var.fast_burn_short_period % 60 == 0
    error_message = "fast_burn_short_period must be a whole number of seconds that is a multiple of 60."
  }
}

variable "slow_burn_long_period" {
  type        = number
  description = "Period in seconds of the long slow-burn window."
  default     = 21600

  validation {
    condition     = floor(var.slow_burn_long_period) == var.slow_burn_long_period && var.slow_burn_long_period >= 60 && var.slow_burn_long_period % 60 == 0
    error_message = "slow_burn_long_period must be a whole number of seconds that is a multiple of 60."
  }
}

variable "slow_burn_short_period" {
  type        = number
  description = "Period in seconds of the short slow-burn window."
  default     = 1800

  validation {
    condition     = floor(var.slow_burn_short_period) == var.slow_burn_short_period && var.slow_burn_short_period >= 60 && var.slow_burn_short_period % 60 == 0
    error_message = "slow_burn_short_period must be a whole number of seconds that is a multiple of 60."
  }
}

variable "artifact_expiration_days" {
  type        = number
  description = "Number of days after which canary artifacts expire."
  default     = 30

  validation {
    condition     = floor(var.artifact_expiration_days) == var.artifact_expiration_days && var.artifact_expiration_days >= 1
    error_message = "artifact_expiration_days must be a whole number of at least 1."
  }
}

variable "schedule_expression" {
  type        = string
  description = "How often the canary runs, as a rate() or cron() expression."
  default     = "rate(5 minutes)"

  validation {
    condition     = can(regex("^(rate|cron)\\(.+\\)$", var.schedule_expression))
    error_message = "schedule_expression must be a rate(...) or cron(...) expression."
  }
}

variable "runtime_version" {
  type        = string
  description = "CloudWatch Synthetics runtime version of the canary."
  default     = "syn-nodejs-puppeteer-9.0"

  validation {
    condition     = can(regex("^syn-[a-z0-9.-]+$", var.runtime_version))
    error_message = "runtime_version must be a Synthetics runtime version such as syn-nodejs-puppeteer-9.0."
  }
}
