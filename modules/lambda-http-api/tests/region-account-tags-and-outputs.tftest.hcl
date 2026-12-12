mock_provider "aws" {}

# Requirement: Region, account, tags and outputs (lambda-http-api-module).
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

run "invalid_account_id_is_rejected" {
  command = plan

  variables {
    account_id = "12345"
  }

  expect_failures = [var.account_id]
}

run "invalid_region_is_rejected" {
  command = plan

  variables {
    region = "EU West 2"
  }

  expect_failures = [var.region]
}

run "sam_marker_tags_are_reproduced" {
  command = plan

  variables {
    function_tags = { "lambda:createdBy" = "SAM" }
    api_tags      = { "httpapi:createdBy" = "SAM" }
  }

  assert {
    condition     = aws_lambda_function.this.tags == tomap({ "lambda:createdBy" = "SAM" })
    error_message = "The function must carry exactly the lambda:createdBy marker tag."
  }

  assert {
    condition     = aws_iam_role.this.tags == tomap({ "lambda:createdBy" = "SAM" })
    error_message = "The role must carry exactly the lambda:createdBy marker tag."
  }

  assert {
    condition     = aws_apigatewayv2_api.this.tags == tomap({ "httpapi:createdBy" = "SAM" })
    error_message = "The API must carry exactly the httpapi:createdBy marker tag."
  }

  assert {
    condition     = aws_apigatewayv2_stage.default.tags == tomap({ "httpapi:createdBy" = "SAM" })
    error_message = "The stage must carry exactly the httpapi:createdBy marker tag."
  }
}

# aws_lambda_permission has no tags argument, so the permission side of this scenario
# holds because the resource type cannot carry tags; the run checks that it is planned (design D5).
run "marker_tags_stay_off_the_log_groups_and_the_permission" {
  command = plan

  variables {
    function_tags = { "lambda:createdBy" = "SAM" }
    api_tags      = { "httpapi:createdBy" = "SAM" }
  }

  assert {
    condition     = try(length(aws_cloudwatch_log_group.function.tags), 0) == 0
    error_message = "The function log group must have no tags."
  }

  assert {
    condition     = try(length(aws_cloudwatch_log_group.access.tags), 0) == 0
    error_message = "The access log group must have no tags."
  }

  assert {
    condition     = aws_lambda_permission.api.statement_id == "greeter-http-dev-GreeterFunctionPostGreetingPermission-PAGq5ez8wSlg"
    error_message = "The invoke permission must be planned."
  }
}

run "function_and_api_tags_are_merged_over_the_common_tags" {
  command = plan

  variables {
    tags          = { service = "greeter-http", owner = "platform" }
    function_tags = { owner = "greeter" }
    api_tags      = { "httpapi:createdBy" = "SAM" }
  }

  assert {
    condition     = aws_lambda_function.this.tags == tomap({ service = "greeter-http", owner = "greeter" })
    error_message = "The function tags must be function_tags merged over tags."
  }

  assert {
    condition     = aws_iam_role.this.tags == tomap({ service = "greeter-http", owner = "greeter" })
    error_message = "The role tags must be function_tags merged over tags."
  }

  assert {
    condition     = aws_apigatewayv2_api.this.tags == tomap({ service = "greeter-http", owner = "platform", "httpapi:createdBy" = "SAM" })
    error_message = "The API tags must be api_tags merged over tags."
  }

  assert {
    condition     = aws_apigatewayv2_stage.default.tags == tomap({ service = "greeter-http", owner = "platform", "httpapi:createdBy" = "SAM" })
    error_message = "The stage tags must be api_tags merged over tags."
  }

  assert {
    condition     = aws_cloudwatch_log_group.function.tags == tomap({ service = "greeter-http", owner = "platform" })
    error_message = "The function log group must carry exactly var.tags."
  }

  assert {
    condition     = aws_cloudwatch_log_group.access.tags == tomap({ service = "greeter-http", owner = "platform" })
    error_message = "The access log group must carry exactly var.tags."
  }
}

run "outputs_expose_the_function_role_api_and_log_groups" {
  command = plan

  override_resource {
    target          = aws_lambda_function.this
    override_during = plan
    values = {
      arn = "arn:aws:lambda:eu-west-2:123456789012:function:greeter-http-dev-GreeterFunction-1InZLkwnskyH"
    }
  }

  override_resource {
    target          = aws_iam_role.this
    override_during = plan
    values = {
      arn = "arn:aws:iam::123456789012:role/greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"
    }
  }

  override_resource {
    target          = aws_apigatewayv2_api.this
    override_during = plan
    values = {
      id            = "q2ypn34esg"
      api_endpoint  = "https://q2ypn34esg.execute-api.eu-west-2.amazonaws.com"
      execution_arn = "arn:aws:execute-api:eu-west-2:123456789012:q2ypn34esg"
    }
  }

  assert {
    condition     = output.function_name == "greeter-http-dev-GreeterFunction-1InZLkwnskyH"
    error_message = "Output function_name must equal var.function_name."
  }

  assert {
    condition     = output.function_arn == "arn:aws:lambda:eu-west-2:123456789012:function:greeter-http-dev-GreeterFunction-1InZLkwnskyH"
    error_message = "Output function_arn must equal the function's ARN."
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::123456789012:role/greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"
    error_message = "Output role_arn must equal the role's ARN."
  }

  assert {
    condition     = output.role_name == "greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"
    error_message = "Output role_name must equal var.role_name."
  }

  assert {
    condition     = output.api_id == "q2ypn34esg"
    error_message = "Output api_id must equal the API's ID."
  }

  assert {
    condition     = output.api_endpoint == "https://q2ypn34esg.execute-api.eu-west-2.amazonaws.com"
    error_message = "Output api_endpoint must equal the API's endpoint."
  }

  assert {
    condition     = output.execution_arn == "arn:aws:execute-api:eu-west-2:123456789012:q2ypn34esg"
    error_message = "Output execution_arn must equal the API's execution ARN."
  }

  assert {
    condition     = output.function_log_group_name == "/aws/lambda/greeter-http-dev-GreeterFunction-1InZLkwnskyH"
    error_message = "Output function_log_group_name must be /aws/lambda/<function_name>."
  }

  assert {
    condition     = output.access_log_group_name == "/aws/apigateway/greeter-http-dev-access"
    error_message = "Output access_log_group_name must equal var.access_log_group_name."
  }
}
