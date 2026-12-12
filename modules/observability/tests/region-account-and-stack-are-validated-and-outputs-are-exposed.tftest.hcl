mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: Region, account and stack are validated and outputs are exposed (observability-module).
# One run per scenario; run names are the scenario slugs with "-" turned into "_".

variables {
  region                      = "eu-west-2"
  account_id                  = "123456789012"
  stack_name                  = "greeter-http-dev"
  kms_key_arn                 = "arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"
  api_id                      = "q2ypn34esg"
  api_endpoint                = "https://q2ypn34esg.execute-api.eu-west-2.amazonaws.com"
  topic_name                  = "greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
  http_5xx_alarm_name         = "greeter-http-dev-Http5xxAlarm-b2Iikp0RQIxs"
  http_latency_p95_alarm_name = "greeter-http-dev-HttpLatencyP95Alarm-oz9l6L9fOWyq"
  fast_burn_long_alarm_name   = "greeter-http-dev-FastBurn1hAlarm-cReyXlUAWw8y"
  fast_burn_short_alarm_name  = "greeter-http-dev-FastBurn5mAlarm-UrfF9guph3oY"
  slow_burn_long_alarm_name   = "greeter-http-dev-SlowBurn6hAlarm-2C6EAhOn1ui8"
  slow_burn_short_alarm_name  = "greeter-http-dev-SlowBurn30mAlarm-BSs42FbypLSs"
  fast_burn_page_alarm_name   = "greeter-http-dev-FastBurnPageAlarm-rD57ln9f1sOd"
  slow_burn_ticket_alarm_name = "greeter-http-dev-SlowBurnTicketAlarm-MpPxIeb5VPHe"
  canary_success_alarm_name   = "greeter-http-dev-CanarySuccessAlarm-gspwr6gdXhvP"
  bucket_name                 = "greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx"
  canary_role_name            = "greeter-http-dev-CanaryRole-5TiEM3P8I6WB"
  canary_name                 = "greeter-http-dev"
}

run "an_invalid_region_is_rejected" {
  command = plan

  variables {
    region = "london"
  }

  expect_failures = [
    var.region,
  ]
}

run "an_invalid_account_id_is_rejected" {
  command = plan

  variables {
    account_id = "12345"
  }

  expect_failures = [
    var.account_id,
  ]
}

run "an_invalid_stack_name_is_rejected" {
  command = plan

  variables {
    stack_name = "greeter http"
  }

  expect_failures = [
    var.stack_name,
  ]
}

run "outputs_expose_the_topic_canary_dashboard_and_alarms" {
  command = plan

  override_resource {
    target          = aws_sns_topic.paging
    override_during = plan
    values = {
      arn = "arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
    }
  }

  assert {
    condition     = output.topic_arn == "arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
    error_message = "topic_arn must be the paging topic's ARN."
  }

  assert {
    condition     = output.canary_name == "greeter-http-dev" && output.dashboard_name == "greeter-http-dev-slo"
    error_message = "canary_name and dashboard_name must be the canary's and the dashboard's names."
  }

  assert {
    condition = (
      output.http_5xx_alarm_name == "greeter-http-dev-Http5xxAlarm-b2Iikp0RQIxs" &&
      output.http_latency_p95_alarm_name == "greeter-http-dev-HttpLatencyP95Alarm-oz9l6L9fOWyq" &&
      output.fast_burn_long_alarm_name == "greeter-http-dev-FastBurn1hAlarm-cReyXlUAWw8y" &&
      output.fast_burn_short_alarm_name == "greeter-http-dev-FastBurn5mAlarm-UrfF9guph3oY" &&
      output.slow_burn_long_alarm_name == "greeter-http-dev-SlowBurn6hAlarm-2C6EAhOn1ui8" &&
      output.slow_burn_short_alarm_name == "greeter-http-dev-SlowBurn30mAlarm-BSs42FbypLSs"
    )
    error_message = "The API and window alarm names must be output."
  }

  assert {
    condition = (
      output.fast_burn_page_alarm_name == "greeter-http-dev-FastBurnPageAlarm-rD57ln9f1sOd" &&
      output.slow_burn_ticket_alarm_name == "greeter-http-dev-SlowBurnTicketAlarm-MpPxIeb5VPHe" &&
      output.canary_success_alarm_name == "greeter-http-dev-CanarySuccessAlarm-gspwr6gdXhvP"
    )
    error_message = "The composite alarm and canary alarm names must be output."
  }
}
