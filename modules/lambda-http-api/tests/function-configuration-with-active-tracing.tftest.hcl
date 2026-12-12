mock_provider "aws" {}

# Requirement: Function configuration with active tracing (lambda-http-api-module).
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

run "defaults_match_the_template_globals" {
  command = plan

  assert {
    condition     = aws_lambda_function.this.runtime == "ruby3.3"
    error_message = "The runtime must default to ruby3.3."
  }

  assert {
    condition     = aws_lambda_function.this.timeout == 10
    error_message = "The timeout must default to 10."
  }

  assert {
    condition     = aws_lambda_function.this.memory_size == 256
    error_message = "The memory size must default to 256."
  }
}

run "function_inputs_are_applied" {
  command = plan

  override_resource {
    target          = aws_iam_role.this
    override_during = plan
    values = {
      arn = "arn:aws:iam::123456789012:role/greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"
    }
  }

  variables {
    runtime     = "ruby3.4"
    timeout     = 20
    memory_size = 512
    layers      = ["arn:aws:lambda:eu-west-2:901920570463:layer:aws-otel-collector-amd64-ver-0-156-0:4"]
    environment_variables = {
      GREETER_TABLE_NAME = "greeter-http-dev-GreetingsTable-ABC123"
      OTEL_SERVICE_NAME  = "greeter-http"
    }
    source_code_hash = "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB="
  }

  assert {
    condition     = aws_lambda_function.this.handler == "lambda_function.handler"
    error_message = "The handler must be var.handler."
  }

  assert {
    condition     = aws_lambda_function.this.runtime == "ruby3.4"
    error_message = "The runtime must be var.runtime."
  }

  assert {
    condition     = aws_lambda_function.this.timeout == 20
    error_message = "The timeout must be var.timeout."
  }

  assert {
    condition     = aws_lambda_function.this.memory_size == 512
    error_message = "The memory size must be var.memory_size."
  }

  assert {
    condition     = aws_lambda_function.this.layers == tolist(["arn:aws:lambda:eu-west-2:901920570463:layer:aws-otel-collector-amd64-ver-0-156-0:4"])
    error_message = "The layers must be var.layers."
  }

  assert {
    condition = aws_lambda_function.this.environment[0].variables == tomap({
      GREETER_TABLE_NAME = "greeter-http-dev-GreetingsTable-ABC123"
      OTEL_SERVICE_NAME  = "greeter-http"
    })
    error_message = "The environment variables must be var.environment_variables."
  }

  assert {
    condition     = aws_lambda_function.this.filename == "lambda_function.zip"
    error_message = "The package must be var.filename."
  }

  assert {
    condition     = aws_lambda_function.this.source_code_hash == "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB="
    error_message = "The code hash must be var.source_code_hash."
  }

  assert {
    condition     = aws_lambda_function.this.role == "arn:aws:iam::123456789012:role/greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"
    error_message = "The function must use the module's execution role."
  }
}

run "tracing_is_always_active" {
  command = plan

  variables {
    runtime     = "ruby3.4"
    timeout     = 20
    memory_size = 512
    layers      = ["arn:aws:lambda:eu-west-2:901920570463:layer:aws-otel-collector-amd64-ver-0-156-0:4"]
    environment_variables = {
      OTEL_SERVICE_NAME = "greeter-http"
    }
    retention_in_days = 30
    routes            = ["POST /greetings", "GET /greetings"]
    throttle_burst    = 100
    throttle_rate     = 40
    tags              = { service = "greeter-http" }
    function_tags     = { owner = "greeter" }
    api_tags          = { owner = "api" }
  }

  assert {
    condition     = aws_lambda_function.this.tracing_config[0].mode == "Active"
    error_message = "Tracing mode must be Active whatever the optional inputs are."
  }
}

run "out_of_range_timeout_and_memory_are_rejected" {
  command = plan

  variables {
    timeout     = 0
    memory_size = 64
  }

  expect_failures = [
    var.timeout,
    var.memory_size,
  ]
}
