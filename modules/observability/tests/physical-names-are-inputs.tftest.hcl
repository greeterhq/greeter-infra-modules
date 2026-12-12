mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: Physical names are inputs (observability-module).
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

run "names_are_applied_unchanged" {
  command = plan

  variables {
    dashboard_name = "greeter-http-dev-slo"
  }

  assert {
    condition     = aws_sns_topic.paging.name == "greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
    error_message = "The topic must carry topic_name unchanged."
  }

  assert {
    condition     = aws_s3_bucket.artifacts.bucket == "greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx"
    error_message = "The bucket must carry bucket_name unchanged."
  }

  assert {
    condition     = aws_iam_role.canary.name == "greeter-http-dev-CanaryRole-5TiEM3P8I6WB"
    error_message = "The role must carry canary_role_name unchanged."
  }

  assert {
    condition     = aws_synthetics_canary.health.name == "greeter-http-dev"
    error_message = "The canary must carry canary_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_dashboard.slo.dashboard_name == "greeter-http-dev-slo"
    error_message = "The dashboard must carry dashboard_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_5xx.alarm_name == "greeter-http-dev-Http5xxAlarm-b2Iikp0RQIxs"
    error_message = "The 5xx alarm must carry http_5xx_alarm_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_latency_p95.alarm_name == "greeter-http-dev-HttpLatencyP95Alarm-oz9l6L9fOWyq"
    error_message = "The latency alarm must carry http_latency_p95_alarm_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.fast_burn_long.alarm_name == "greeter-http-dev-FastBurn1hAlarm-cReyXlUAWw8y"
    error_message = "The long fast-burn alarm must carry fast_burn_long_alarm_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.fast_burn_short.alarm_name == "greeter-http-dev-FastBurn5mAlarm-UrfF9guph3oY"
    error_message = "The short fast-burn alarm must carry fast_burn_short_alarm_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.slow_burn_long.alarm_name == "greeter-http-dev-SlowBurn6hAlarm-2C6EAhOn1ui8"
    error_message = "The long slow-burn alarm must carry slow_burn_long_alarm_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.slow_burn_short.alarm_name == "greeter-http-dev-SlowBurn30mAlarm-BSs42FbypLSs"
    error_message = "The short slow-burn alarm must carry slow_burn_short_alarm_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.fast_burn_page.alarm_name == "greeter-http-dev-FastBurnPageAlarm-rD57ln9f1sOd"
    error_message = "The page alarm must carry fast_burn_page_alarm_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.slow_burn_ticket.alarm_name == "greeter-http-dev-SlowBurnTicketAlarm-MpPxIeb5VPHe"
    error_message = "The ticket alarm must carry slow_burn_ticket_alarm_name unchanged."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.canary_success.alarm_name == "greeter-http-dev-CanarySuccessAlarm-gspwr6gdXhvP"
    error_message = "The canary success alarm must carry canary_success_alarm_name unchanged."
  }
}

run "empty_names_are_rejected" {
  command = plan

  variables {
    topic_name                  = ""
    dashboard_name              = ""
    bucket_name                 = ""
    canary_role_name            = ""
    canary_name                 = ""
    http_5xx_alarm_name         = ""
    http_latency_p95_alarm_name = ""
    fast_burn_long_alarm_name   = ""
    fast_burn_short_alarm_name  = ""
    slow_burn_long_alarm_name   = ""
    slow_burn_short_alarm_name  = ""
    fast_burn_page_alarm_name   = ""
    slow_burn_ticket_alarm_name = ""
    canary_success_alarm_name   = ""
  }

  expect_failures = [
    var.topic_name,
    var.dashboard_name,
    var.bucket_name,
    var.canary_role_name,
    var.canary_name,
    var.http_5xx_alarm_name,
    var.http_latency_p95_alarm_name,
    var.fast_burn_long_alarm_name,
    var.fast_burn_short_alarm_name,
    var.slow_burn_long_alarm_name,
    var.slow_burn_short_alarm_name,
    var.fast_burn_page_alarm_name,
    var.slow_burn_ticket_alarm_name,
    var.canary_success_alarm_name,
  ]
}

run "a_22_character_canary_name_is_rejected" {
  command = plan

  variables {
    canary_name = "greeter-http-stage-abc"
  }

  expect_failures = [
    var.canary_name,
  ]
}

run "a_canary_name_with_an_uppercase_letter_is_rejected" {
  command = plan

  variables {
    canary_name = "Greeter-http"
  }

  expect_failures = [
    var.canary_name,
  ]
}

run "a_canary_name_with_a_space_is_rejected" {
  command = plan

  variables {
    canary_name = "greeter http"
  }

  expect_failures = [
    var.canary_name,
  ]
}

run "window_alarm_names_that_would_break_a_composite_rule_are_rejected" {
  command = plan

  variables {
    fast_burn_long_alarm_name  = "a\") OR ALARM(\"b"
    fast_burn_short_alarm_name = "a\") OR ALARM(\"b"
    slow_burn_long_alarm_name  = "a\") OR ALARM(\"b"
    slow_burn_short_alarm_name = "a\") OR ALARM(\"b"
  }

  expect_failures = [
    var.fast_burn_long_alarm_name,
    var.fast_burn_short_alarm_name,
    var.slow_burn_long_alarm_name,
    var.slow_burn_short_alarm_name,
  ]
}
