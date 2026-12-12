mock_provider "aws" {}

# Requirement: Invoke permission scoped to this API (lambda-http-api-module).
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

run "a_single_route_scopes_the_permission_to_that_route" {
  command = plan

  override_resource {
    target          = aws_apigatewayv2_api.this
    override_during = plan
    values = {
      id = "q2ypn34esg"
    }
  }

  assert {
    condition     = aws_lambda_permission.api.principal == "apigateway.amazonaws.com"
    error_message = "The principal must be apigateway.amazonaws.com."
  }

  assert {
    condition     = aws_lambda_permission.api.action == "lambda:InvokeFunction"
    error_message = "The action must be lambda:InvokeFunction."
  }

  assert {
    condition     = aws_lambda_permission.api.function_name == "greeter-http-dev-GreeterFunction-1InZLkwnskyH"
    error_message = "The permission must name the function."
  }

  assert {
    condition     = aws_lambda_permission.api.source_arn == "arn:aws:execute-api:eu-west-2:123456789012:q2ypn34esg/*/POST/greetings"
    error_message = "The source ARN must be scoped to the one route."
  }
}

run "several_routes_scope_the_permission_to_the_api" {
  command = plan

  override_resource {
    target          = aws_apigatewayv2_api.this
    override_during = plan
    values = {
      id = "q2ypn34esg"
    }
  }

  variables {
    routes = ["POST /greetings", "GET /greetings"]
  }

  assert {
    condition     = aws_lambda_permission.api.source_arn == "arn:aws:execute-api:eu-west-2:123456789012:q2ypn34esg/*/*"
    error_message = "The source ARN must be scoped to the whole API."
  }
}
