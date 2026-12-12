module "observability" {
  source = "../../modules/observability"

  region     = "eu-west-2"
  account_id = "123456789012"
  stack_name = "greeter-http-dev"

  kms_key_arn  = "arn:aws:kms:eu-west-2:123456789012:key/00000000-0000-0000-0000-000000000000"
  api_id       = "q2ypn34esg"
  api_endpoint = "https://q2ypn34esg.execute-api.eu-west-2.amazonaws.com"

  topic_name                  = "greeter-http-dev-PagingTopic-EXAMPLE"
  http_5xx_alarm_name         = "greeter-http-dev-Http5xxAlarm-EXAMPLE"
  http_latency_p95_alarm_name = "greeter-http-dev-HttpLatencyP95Alarm-EXAMPLE"
  fast_burn_long_alarm_name   = "greeter-http-dev-FastBurn1hAlarm-EXAMPLE"
  fast_burn_short_alarm_name  = "greeter-http-dev-FastBurn5mAlarm-EXAMPLE"
  slow_burn_long_alarm_name   = "greeter-http-dev-SlowBurn6hAlarm-EXAMPLE"
  slow_burn_short_alarm_name  = "greeter-http-dev-SlowBurn30mAlarm-EXAMPLE"
  fast_burn_page_alarm_name   = "greeter-http-dev-FastBurnPageAlarm-EXAMPLE"
  slow_burn_ticket_alarm_name = "greeter-http-dev-SlowBurnTicketAlarm-EXAMPLE"
  canary_success_alarm_name   = "greeter-http-dev-CanarySuccessAlarm-EXAMPLE"
  bucket_name                 = "greeter-http-dev-canaryartifactsbucket-example"
  canary_role_name            = "greeter-http-dev-CanaryRole-EXAMPLE"
  canary_name                 = "greeter-http-dev"
}

output "topic_arn" {
  description = "ARN of the example paging topic."
  value       = module.observability.topic_arn
}
