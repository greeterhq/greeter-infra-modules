mock_provider "aws" {}

# Requirement: Physical names are inputs (lambda-http-api-module).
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

run "names_are_applied_unchanged" {
  command = plan

  assert {
    condition     = aws_lambda_function.this.function_name == "greeter-http-dev-GreeterFunction-1InZLkwnskyH"
    error_message = "The function must be named by var.function_name."
  }

  assert {
    condition     = aws_iam_role.this.name == "greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"
    error_message = "The role must be named by var.role_name."
  }

  assert {
    condition     = aws_iam_role_policy.data.name == "GreeterFunctionRolePolicy0"
    error_message = "The data policy must be named by var.data_policy_name."
  }

  assert {
    condition     = aws_iam_role_policy.tracing.name == "GreeterFunctionRolePolicy1"
    error_message = "The tracing policy must be named by var.tracing_policy_name."
  }

  assert {
    condition     = aws_apigatewayv2_api.this.name == "greeter-http-dev"
    error_message = "The API must be named by var.api_name."
  }

  assert {
    condition     = aws_cloudwatch_log_group.access.name == "/aws/apigateway/greeter-http-dev-access"
    error_message = "The access log group must be named by var.access_log_group_name."
  }

  assert {
    condition     = aws_lambda_permission.api.statement_id == "greeter-http-dev-GreeterFunctionPostGreetingPermission-PAGq5ez8wSlg"
    error_message = "The invoke permission must use var.statement_id."
  }

  assert {
    condition     = aws_cloudwatch_log_group.function.name == "/aws/lambda/greeter-http-dev-GreeterFunction-1InZLkwnskyH"
    error_message = "The function log group must be named /aws/lambda/<function_name>."
  }
}

run "empty_names_are_rejected" {
  command = plan

  variables {
    function_name         = ""
    role_name             = ""
    data_policy_name      = ""
    tracing_policy_name   = ""
    api_name              = ""
    access_log_group_name = ""
    statement_id          = ""
  }

  expect_failures = [
    var.function_name,
    var.role_name,
    var.data_policy_name,
    var.tracing_policy_name,
    var.api_name,
    var.access_log_group_name,
    var.statement_id,
  ]
}
