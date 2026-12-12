variable "region" {
  type        = string
  description = "AWS region the API and function live in. Used to build the invoke permission's source ARN."

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", var.region))
    error_message = "region must be an AWS region name of the form <area>-<direction>-<number>."
  }
}

variable "account_id" {
  type        = string
  description = "12-digit ID of the AWS account that owns the API. Used to build the invoke permission's source ARN."

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be a 12-digit AWS account ID."
  }
}

variable "function_name" {
  type        = string
  description = "Name of the Lambda function. The function log group is named /aws/lambda/<function_name>."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,64}$", var.function_name))
    error_message = "function_name must be 1 to 64 letters, digits, hyphens or underscores."
  }
}

variable "role_name" {
  type        = string
  description = "Name of the function's IAM execution role."

  validation {
    condition     = can(regex("^[a-zA-Z0-9+=,.@_-]{1,64}$", var.role_name))
    error_message = "role_name must be 1 to 64 letters, digits or the characters +=,.@_-."
  }
}

variable "data_policy_name" {
  type        = string
  description = "Name of the inline role policy that grants access to the table and the key."

  validation {
    condition     = can(regex("^[a-zA-Z0-9+=,.@_-]{1,128}$", var.data_policy_name))
    error_message = "data_policy_name must be 1 to 128 letters, digits or the characters +=,.@_-."
  }
}

variable "tracing_policy_name" {
  type        = string
  description = "Name of the inline role policy that grants the X-Ray write actions."

  validation {
    condition     = can(regex("^[a-zA-Z0-9+=,.@_-]{1,128}$", var.tracing_policy_name))
    error_message = "tracing_policy_name must be 1 to 128 letters, digits or the characters +=,.@_-."
  }
}

variable "api_name" {
  type        = string
  description = "Name of the HTTP API."

  validation {
    condition     = length(var.api_name) >= 1 && length(var.api_name) <= 128 && length(trimspace(var.api_name)) > 0
    error_message = "api_name must be 1 to 128 characters and not blank."
  }
}

variable "access_log_group_name" {
  type        = string
  description = "Name of the CloudWatch Logs group that receives the API's access logs."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_./#-]{1,512}$", var.access_log_group_name))
    error_message = "access_log_group_name must be 1 to 512 letters, digits or the characters _./#-."
  }
}

variable "statement_id" {
  type        = string
  description = "Statement ID of the permission that lets the API invoke the function."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,100}$", var.statement_id))
    error_message = "statement_id must be 1 to 100 letters, digits, hyphens or underscores."
  }
}

variable "handler" {
  type        = string
  description = "Function handler, for example lambda_function.handler."

  validation {
    condition     = length(trimspace(var.handler)) > 0
    error_message = "handler must not be blank."
  }
}

variable "runtime" {
  type        = string
  description = "Lambda runtime identifier."
  default     = "ruby3.3"

  validation {
    condition     = length(trimspace(var.runtime)) > 0
    error_message = "runtime must not be blank."
  }
}

variable "timeout" {
  type        = number
  description = "Function timeout in seconds."
  default     = 10

  validation {
    condition     = floor(var.timeout) == var.timeout && var.timeout >= 1 && var.timeout <= 900
    error_message = "timeout must be a whole number of seconds from 1 to 900."
  }
}

variable "memory_size" {
  type        = number
  description = "Function memory in MB."
  default     = 256

  validation {
    condition     = floor(var.memory_size) == var.memory_size && var.memory_size >= 128 && var.memory_size <= 10240
    error_message = "memory_size must be a whole number of MB from 128 to 10240."
  }
}

variable "layers" {
  type        = list(string)
  description = "Lambda layer version ARNs to attach to the function. Layer code runs with the role's credentials, so pass only layers you trust, pinned to a version."
  default     = []

  validation {
    condition     = alltrue([for layer in var.layers : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:layer:[a-zA-Z0-9_-]+:[0-9]+$", layer))])
    error_message = "Each entry in layers must be a Lambda layer version ARN ending in :layer:<name>:<version>."
  }
}

variable "environment_variables" {
  type        = map(string)
  description = "Environment variables of the function, for configuration only. The values are stored in plaintext in the Terraform plan and state, so secrets do not belong here: keep them in AWS Secrets Manager or SSM Parameter Store and pass only their names or ARNs."
  default     = {}
}

variable "filename" {
  type        = string
  description = "Path to the function's deployment package (zip)."

  validation {
    condition     = length(trimspace(var.filename)) > 0
    error_message = "filename must not be blank."
  }
}

variable "source_code_hash" {
  type        = string
  description = "Base64-encoded SHA-256 of the deployment package."

  validation {
    condition     = can(regex("^[A-Za-z0-9+/]{43}=$", var.source_code_hash))
    error_message = "source_code_hash must be a base64-encoded SHA-256 (43 base64 characters followed by =)."
  }
}

variable "kms_key_arn" {
  type        = string
  description = "ARN of the KMS key that encrypts the function's environment variables and both log groups. The role is granted kms:Decrypt on it."

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<id>), not an alias."
  }
}

variable "table_arn" {
  type        = string
  description = "ARN of the DynamoDB table the function reads and writes."

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[a-zA-Z0-9_.-]{3,255}$", var.table_arn))
    error_message = "table_arn must be a DynamoDB table ARN (arn:<partition>:dynamodb:<region>:<account>:table/<name>)."
  }
}

variable "managed_policy_arns" {
  type        = list(string)
  description = "AWS-managed policy ARNs to attach to the role. Include AWSLambdaBasicExecutionRole so the function can write its logs."

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::aws:policy/.+$", arn))])
    error_message = "Each entry in managed_policy_arns must be an AWS-managed policy ARN (arn:<partition>:iam::aws:policy/<name>)."
  }

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : !can(regex("/(AdministratorAccess[^/]*|PowerUserAccess[^/]*|[^/]*FullAccess)$", arn))])
    error_message = "managed_policy_arns must not include broad policies: no policy whose name starts with AdministratorAccess or PowerUserAccess or ends with FullAccess."
  }
}

variable "retention_in_days" {
  type        = number
  description = "Retention of both log groups, in days."
  default     = 14

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.retention_in_days)
    error_message = "retention_in_days must be one of the values CloudWatch Logs accepts: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653."
  }
}

variable "routes" {
  type        = list(string)
  description = "Route keys of the API, each \"<METHOD> /<path>\". Every route gets its own AWS_PROXY integration to the function."
  default     = ["POST /greetings"]

  validation {
    condition = (
      length(var.routes) > 0 &&
      length(distinct(var.routes)) == length(var.routes) &&
      alltrue([for route in var.routes : can(regex("^(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS|ANY) /[^ ]*$", route))])
    )
    error_message = "routes must be a non-empty list of distinct route keys, each an HTTP method (or ANY), one space and a path starting with /."
  }
}

variable "throttle_burst" {
  type        = number
  description = "Default route throttling burst limit of the $default stage."
  default     = 50

  validation {
    condition     = floor(var.throttle_burst) == var.throttle_burst && var.throttle_burst >= 0
    error_message = "throttle_burst must be a whole number of at least 0."
  }
}

variable "throttle_rate" {
  type        = number
  description = "Default route throttling rate limit of the $default stage, in requests per second."
  default     = 25

  validation {
    condition     = var.throttle_rate >= 0
    error_message = "throttle_rate must be at least 0."
  }
}

variable "access_log_format" {
  type        = string
  description = "Access log format of the $default stage: a JSON object of $context variables that includes $context.requestId. Formats that log a body or $input are rejected."
  default     = "{\"requestId\":\"$context.requestId\",\"ip\":\"$context.identity.sourceIp\", \"requestTime\":\"$context.requestTime\",\"httpMethod\":\"$context.httpMethod\", \"routeKey\":\"$context.routeKey\",\"status\":\"$context.status\", \"protocol\":\"$context.protocol\",\"responseLength\":\"$context.responseLength\", \"integrationLatency\":\"$context.integrationLatency\"}"

  validation {
    condition     = can(keys(jsondecode(var.access_log_format))) && strcontains(var.access_log_format, "$context.requestId")
    error_message = "access_log_format must be a JSON object that includes $context.requestId."
  }

  validation {
    condition     = !strcontains(var.access_log_format, "$input") && !strcontains(lower(var.access_log_format), "body")
    error_message = "access_log_format must not log a request or response body: $input and the word body are not allowed."
  }

  # Client-written values such as $context.identity.userAgent are written into the
  # JSON line unescaped and could forge log fields, so only server-set variables
  # are allowed (design D4, security review S10).
  validation {
    condition = alltrue([
      for reference in regexall("\\$context\\.[A-Za-z.]+", var.access_log_format) : contains([
        "requestId", "extendedRequestId", "identity.sourceIp", "requestTime", "requestTimeEpoch",
        "httpMethod", "routeKey", "status", "protocol", "responseLength", "responseLatency",
        "integrationLatency", "integrationStatus", "integration.status", "integration.latency",
        "integration.requestId", "apiId", "stage",
      ], trimprefix(reference, "$context."))
    ])
    error_message = "access_log_format may reference only server-set $context variables (requestId, extendedRequestId, identity.sourceIp, requestTime, requestTimeEpoch, httpMethod, routeKey, status, protocol, responseLength, responseLatency, integrationLatency, integrationStatus, integration.status, integration.latency, integration.requestId, apiId, stage); client-supplied values such as identity.userAgent, path or error.message are not allowed."
  }
}

variable "tags" {
  type        = map(string)
  description = "Tags for every taggable resource: the function, the role, both log groups, the API and the stage."
  default     = {}
}

variable "function_tags" {
  type        = map(string)
  description = "Extra tags for the function and the role only, merged over tags."
  default     = {}
}

variable "api_tags" {
  type        = map(string)
  description = "Extra tags for the API and the stage only, merged over tags."
  default     = {}
}
