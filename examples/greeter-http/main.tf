# The greeter-http stack as one composition: key, table, function and API, and the
# observability resources, for the stack greeter-http-stage. Values are the ones in
# docs/inventory/greeter-http-dev.resources.json and the processed template, with
# the stack name changed to stage (the generated name suffixes are illustrative).
module "kms_key" {
  source = "../../modules/kms-key"

  region      = "eu-west-2"
  account_id  = "123456789012"
  description = "greeter-http CMK for logs and Lambda env var encryption."
}

module "counter" {
  source = "../../modules/dynamodb-counter"

  table_name = "greeter-http-stage-GreetingsTable-VR2GAUHCFMS2"

  # The SAM table sets no DeletionProtectionEnabled, so an adopted table has it off.
  deletion_protection_enabled = false
}

module "api" {
  source = "../../modules/lambda-http-api"

  region     = "eu-west-2"
  account_id = "123456789012"

  function_name         = "greeter-http-stage-GreeterFunction-1InZLkwnskyH"
  role_name             = "greeter-http-stage-GreeterFunctionRole-ZAinWKjFy4GR"
  data_policy_name      = "GreeterFunctionRolePolicy0"
  tracing_policy_name   = "GreeterFunctionRolePolicy1"
  api_name              = "greeter-http-stage"
  access_log_group_name = "/aws/apigateway/greeter-http-stage-access"
  statement_id          = "greeter-http-stage-GreeterFunctionPostGreetingPermission-PAGq5ez8wSlg"

  handler          = "lambda_function.handler"
  filename         = "lambda_function.zip"
  source_code_hash = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
  layers           = ["arn:aws:lambda:eu-west-2:901920570463:layer:aws-otel-collector-amd64-ver-0-156-0:4"]

  environment_variables = {
    GREETER_TABLE_NAME                 = module.counter.table_name
    GREETER_IDEMPOTENCY_TTL_SECONDS    = "86400"
    GREETER_DYNAMODB_ENDPOINT          = ""
    GREETER_STACK_NAME                 = "greeter-http-stage"
    OPENTELEMETRY_COLLECTOR_CONFIG_URI = "/var/task/collector.yaml"
    OTEL_SERVICE_NAME                  = "greeter-http"
    OTEL_EXPORTER_OTLP_ENDPOINT        = "http://localhost:4318"
  }

  kms_key_arn = module.kms_key.key_arn
  table_arn   = module.counter.table_arn

  managed_policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
    "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess",
  ]

  # The marker tags SAM adds, so an adopted stack plans no tag change.
  function_tags = { "lambda:createdBy" = "SAM" }
  api_tags      = { "httpapi:createdBy" = "SAM" }
}

module "observability" {
  source = "../../modules/observability"

  region     = "eu-west-2"
  account_id = "123456789012"
  stack_name = "greeter-http-stage"

  kms_key_arn  = module.kms_key.key_arn
  api_id       = module.api.api_id
  api_endpoint = module.api.api_endpoint

  topic_name                  = "greeter-http-stage-PagingTopic-jyIxyqpFdQuo"
  http_5xx_alarm_name         = "greeter-http-stage-Http5xxAlarm-b2Iikp0RQIxs"
  http_latency_p95_alarm_name = "greeter-http-stage-HttpLatencyP95Alarm-oz9l6L9fOWyq"
  fast_burn_long_alarm_name   = "greeter-http-stage-FastBurn1hAlarm-cReyXlUAWw8y"
  fast_burn_short_alarm_name  = "greeter-http-stage-FastBurn5mAlarm-UrfF9guph3oY"
  slow_burn_long_alarm_name   = "greeter-http-stage-SlowBurn6hAlarm-2C6EAhOn1ui8"
  slow_burn_short_alarm_name  = "greeter-http-stage-SlowBurn30mAlarm-BSs42FbypLSs"
  fast_burn_page_alarm_name   = "greeter-http-stage-FastBurnPageAlarm-rD57ln9f1sOd"
  slow_burn_ticket_alarm_name = "greeter-http-stage-SlowBurnTicketAlarm-MpPxIeb5VPHe"
  canary_success_alarm_name   = "greeter-http-stage-CanarySuccessAlarm-gspwr6gdXhvP"
  bucket_name                 = "greeter-http-stage-canaryartifactsbucket-3swuyf1tkpnx"
  canary_role_name            = "greeter-http-stage-CanaryRole-5TiEM3P8I6WB"
  canary_name                 = "greeter-http-stage"
}

output "api_endpoint" {
  description = "Endpoint URL of the greeter-http-stage API."
  value       = module.api.api_endpoint
}

output "topic_arn" {
  description = "ARN of the paging topic."
  value       = module.observability.topic_arn
}
