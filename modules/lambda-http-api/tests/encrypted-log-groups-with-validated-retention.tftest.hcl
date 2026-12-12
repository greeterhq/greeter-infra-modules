mock_provider "aws" {}

# Requirement: Encrypted log groups with validated retention (lambda-http-api-module).
# One run per scenario; run names are the scenario slugs with "-" turned into "_".

variables {
  region                = "eu-west-2"
  account_id            = "123456789012"
  function_name         = "greeter-http-dev-GreeterFunction-1InZLkwnskyH"
  role_name             = "greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"
  data_policy_name      = "GreeterFunctionRolePolicy0"
  tracing_policy_name   = "GreeterFunctionRolePolicy1"
  api_name              = "greeter-http-dev"
  access_log_group_name = "/aws/apigateway/greeter-http-dev-access"
  statement_id          = "greeter-http-dev-GreeterFunctionPostGreetingPermission-PAGq5ez8wSlg"
  handler               = "lambda_function.handler"
  filename              = "lambda_function.zip"
  source_code_hash      = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
  kms_key_arn           = "arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"
  table_arn             = "arn:aws:dynamodb:eu-west-2:123456789012:table/greeter-http-dev-GreetingsTable-ABC123"
  managed_policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
    "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess",
  ]
}

run "both_log_groups_are_encrypted_with_the_key" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.function.kms_key_id == "arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"
    error_message = "The function log group must be encrypted with var.kms_key_arn."
  }

  assert {
    condition     = aws_cloudwatch_log_group.access.kms_key_id == "arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"
    error_message = "The access log group must be encrypted with var.kms_key_arn."
  }
}

run "retention_defaults_to_14_days" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.function.retention_in_days == 14
    error_message = "The function log group must retain logs for 14 days by default."
  }

  assert {
    condition     = aws_cloudwatch_log_group.access.retention_in_days == 14
    error_message = "The access log group must retain logs for 14 days by default."
  }
}

run "retention_can_be_changed" {
  command = plan

  variables {
    retention_in_days = 30
  }

  assert {
    condition     = aws_cloudwatch_log_group.function.retention_in_days == 30
    error_message = "The function log group must use var.retention_in_days."
  }

  assert {
    condition     = aws_cloudwatch_log_group.access.retention_in_days == 30
    error_message = "The access log group must use var.retention_in_days."
  }
}

run "unsupported_retention_is_rejected" {
  command = plan

  variables {
    retention_in_days = 0
  }

  expect_failures = [var.retention_in_days]
}
