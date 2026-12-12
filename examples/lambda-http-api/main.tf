module "api" {
  source = "../../modules/lambda-http-api"

  region     = "eu-west-2"
  account_id = "123456789012"

  function_name         = "greeter-http-dev-GreeterFunction-EXAMPLE"
  role_name             = "greeter-http-dev-GreeterFunctionRole-EXAMPLE"
  data_policy_name      = "GreeterFunctionRolePolicy0"
  tracing_policy_name   = "GreeterFunctionRolePolicy1"
  api_name              = "greeter-http-dev"
  access_log_group_name = "/aws/apigateway/greeter-http-dev-access"
  statement_id          = "greeter-http-dev-GreeterFunctionPostGreetingPermission-EXAMPLE"

  handler          = "lambda_function.handler"
  filename         = "lambda_function.zip"
  source_code_hash = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
  layers           = ["arn:aws:lambda:eu-west-2:901920570463:layer:aws-otel-collector-amd64-ver-0-156-0:4"]

  environment_variables = {
    GREETER_TABLE_NAME                 = "greeter-http-dev-GreetingsTable-EXAMPLE"
    GREETER_IDEMPOTENCY_TTL_SECONDS    = "86400"
    GREETER_DYNAMODB_ENDPOINT          = ""
    GREETER_STACK_NAME                 = "greeter-http-dev"
    OPENTELEMETRY_COLLECTOR_CONFIG_URI = "/var/task/collector.yaml"
    OTEL_SERVICE_NAME                  = "greeter-http"
    OTEL_EXPORTER_OTLP_ENDPOINT        = "http://localhost:4318"
  }

  kms_key_arn = "arn:aws:kms:eu-west-2:123456789012:key/00000000-0000-0000-0000-000000000000"
  table_arn   = "arn:aws:dynamodb:eu-west-2:123456789012:table/greeter-http-dev-GreetingsTable-EXAMPLE"

  managed_policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
    "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess",
  ]

  # The marker tags SAM adds, so an adopted stack plans no tag change.
  function_tags = { "lambda:createdBy" = "SAM" }
  api_tags      = { "httpapi:createdBy" = "SAM" }
}

output "api_endpoint" {
  description = "Endpoint URL of the example API."
  value       = module.api.api_endpoint
}
