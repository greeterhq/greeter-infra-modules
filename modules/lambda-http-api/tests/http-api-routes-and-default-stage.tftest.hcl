mock_provider "aws" {}

# Requirement: HTTP API, routes and default stage (lambda-http-api-module).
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

run "the_default_route_is_post_greetings" {
  command = plan

  assert {
    condition     = aws_apigatewayv2_api.this.protocol_type == "HTTP"
    error_message = "The API protocol must be HTTP."
  }

  assert {
    condition     = length(aws_apigatewayv2_route.this) == 1
    error_message = "The default routes must plan exactly one route."
  }

  assert {
    condition     = toset([for route in aws_apigatewayv2_route.this : route.route_key]) == toset(["POST /greetings"])
    error_message = "The default route must be POST /greetings."
  }
}

run "each_route_has_a_proxy_integration_to_the_function" {
  command = plan

  override_resource {
    target          = aws_lambda_function.this
    override_during = plan
    values = {
      invoke_arn = "arn:aws:apigateway:eu-west-2:lambda:path/2015-03-31/functions/arn:aws:lambda:eu-west-2:123456789012:function:greeter-http-dev-GreeterFunction-1InZLkwnskyH/invocations"
    }
  }

  override_resource {
    target          = aws_apigatewayv2_integration.this["POST /greetings"]
    override_during = plan
    values = {
      id = "int-post"
    }
  }

  override_resource {
    target          = aws_apigatewayv2_integration.this["GET /greetings"]
    override_during = plan
    values = {
      id = "int-get"
    }
  }

  variables {
    routes = ["POST /greetings", "GET /greetings"]
  }

  assert {
    condition     = length(aws_apigatewayv2_route.this) == 2
    error_message = "Two routes must be planned."
  }

  assert {
    condition     = aws_apigatewayv2_route.this["POST /greetings"].target == "integrations/int-post"
    error_message = "POST /greetings must target its own integration."
  }

  assert {
    condition     = aws_apigatewayv2_route.this["GET /greetings"].target == "integrations/int-get"
    error_message = "GET /greetings must target its own integration."
  }

  assert {
    condition     = alltrue([for route in aws_apigatewayv2_route.this : route.authorization_type == "NONE"])
    error_message = "Routes must have no authorizer."
  }

  assert {
    condition     = alltrue([for integration in aws_apigatewayv2_integration.this : integration.integration_type == "AWS_PROXY"])
    error_message = "Every integration must be AWS_PROXY."
  }

  assert {
    condition     = alltrue([for integration in aws_apigatewayv2_integration.this : integration.integration_method == "POST"])
    error_message = "Every integration must use method POST."
  }

  assert {
    condition     = alltrue([for integration in aws_apigatewayv2_integration.this : integration.payload_format_version == "2.0"])
    error_message = "Every integration must use payload format version 2.0."
  }

  assert {
    condition     = alltrue([for integration in aws_apigatewayv2_integration.this : integration.integration_uri == "arn:aws:apigateway:eu-west-2:lambda:path/2015-03-31/functions/arn:aws:lambda:eu-west-2:123456789012:function:greeter-http-dev-GreeterFunction-1InZLkwnskyH/invocations"])
    error_message = "Every integration URI must be the function's invoke ARN."
  }
}

run "the_default_stage_auto_deploys_with_route_throttling" {
  command = plan

  assert {
    condition     = aws_apigatewayv2_stage.default.name == "$default"
    error_message = "The stage must be named $default."
  }

  assert {
    condition     = aws_apigatewayv2_stage.default.auto_deploy == true
    error_message = "The stage must auto-deploy."
  }

  assert {
    condition     = aws_apigatewayv2_stage.default.default_route_settings[0].throttling_burst_limit == 50
    error_message = "The default burst limit must be 50."
  }

  assert {
    condition     = aws_apigatewayv2_stage.default.default_route_settings[0].throttling_rate_limit == 25
    error_message = "The default rate limit must be 25."
  }
}

run "throttling_can_be_changed" {
  command = plan

  variables {
    throttle_burst = 100
    throttle_rate  = 40
  }

  assert {
    condition     = aws_apigatewayv2_stage.default.default_route_settings[0].throttling_burst_limit == 100
    error_message = "The burst limit must be var.throttle_burst."
  }

  assert {
    condition     = aws_apigatewayv2_stage.default.default_route_settings[0].throttling_rate_limit == 40
    error_message = "The rate limit must be var.throttle_rate."
  }
}

run "access_logs_use_the_template_format_by_default" {
  command = plan

  override_resource {
    target          = aws_cloudwatch_log_group.access
    override_during = plan
    values = {
      arn = "arn:aws:logs:eu-west-2:123456789012:log-group:/aws/apigateway/greeter-http-dev-access"
    }
  }

  assert {
    condition     = aws_apigatewayv2_stage.default.access_log_settings[0].destination_arn == "arn:aws:logs:eu-west-2:123456789012:log-group:/aws/apigateway/greeter-http-dev-access"
    error_message = "The access log destination must be the access log group's ARN."
  }

  # The AccessLogSettings.Format of HttpApiApiGatewayDefaultStage in docs/inventory/greeter-http-dev.processed.json.
  assert {
    condition     = aws_apigatewayv2_stage.default.access_log_settings[0].format == "{\"requestId\":\"$context.requestId\",\"ip\":\"$context.identity.sourceIp\", \"requestTime\":\"$context.requestTime\",\"httpMethod\":\"$context.httpMethod\", \"routeKey\":\"$context.routeKey\",\"status\":\"$context.status\", \"protocol\":\"$context.protocol\",\"responseLength\":\"$context.responseLength\", \"integrationLatency\":\"$context.integrationLatency\"}"
    error_message = "The access log format must default to the template's format, byte for byte."
  }
}

run "access_log_format_with_a_body_is_rejected" {
  command = plan

  variables {
    access_log_format = "{\"requestId\":\"$context.requestId\",\"body\":\"$input.body\"}"
  }

  expect_failures = [var.access_log_format]
}

run "access_log_format_with_a_client_supplied_value_is_rejected" {
  command = plan

  variables {
    # The template's format with one client-written field added, so only the $context allowlist can reject it.
    access_log_format = "{\"requestId\":\"$context.requestId\",\"ip\":\"$context.identity.sourceIp\", \"requestTime\":\"$context.requestTime\",\"httpMethod\":\"$context.httpMethod\", \"routeKey\":\"$context.routeKey\",\"status\":\"$context.status\", \"protocol\":\"$context.protocol\",\"responseLength\":\"$context.responseLength\", \"integrationLatency\":\"$context.integrationLatency\",\"userAgent\":\"$context.identity.userAgent\"}"
  }

  expect_failures = [var.access_log_format]
}

run "malformed_route_is_rejected" {
  command = plan

  variables {
    routes = ["greetings"]
  }

  expect_failures = [var.routes]
}
