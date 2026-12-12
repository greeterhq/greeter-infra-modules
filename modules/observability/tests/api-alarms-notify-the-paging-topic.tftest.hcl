mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: API alarms notify the paging topic (observability-module).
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

run "the_5xx_alarm_matches_the_template" {
  command = plan

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_5xx.namespace == "AWS/ApiGateway" && aws_cloudwatch_metric_alarm.http_5xx.metric_name == "5xx"
    error_message = "The 5xx alarm must read metric 5xx in AWS/ApiGateway."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_5xx.dimensions == tomap({ ApiId = "q2ypn34esg" })
    error_message = "The 5xx alarm must have the single dimension ApiId = api_id."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_5xx.statistic == "Average" && aws_cloudwatch_metric_alarm.http_5xx.extended_statistic == null
    error_message = "The 5xx alarm must use the Average statistic."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_5xx.period == 60 && aws_cloudwatch_metric_alarm.http_5xx.evaluation_periods == 5
    error_message = "The 5xx alarm must use period 60 and 5 evaluation periods."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_5xx.threshold == 0.05 && aws_cloudwatch_metric_alarm.http_5xx.comparison_operator == "GreaterThanThreshold"
    error_message = "The 5xx alarm must alarm above 0.05."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_5xx.treat_missing_data == "notBreaching"
    error_message = "The 5xx alarm must treat missing data as notBreaching."
  }
}

run "the_latency_alarm_matches_the_template" {
  command = plan

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_latency_p95.namespace == "AWS/ApiGateway" && aws_cloudwatch_metric_alarm.http_latency_p95.metric_name == "Latency"
    error_message = "The latency alarm must read metric Latency in AWS/ApiGateway."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_latency_p95.dimensions == tomap({ ApiId = "q2ypn34esg" })
    error_message = "The latency alarm must have the single dimension ApiId = api_id."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_latency_p95.extended_statistic == "p95" && aws_cloudwatch_metric_alarm.http_latency_p95.statistic == null
    error_message = "The latency alarm must use the extended statistic p95 and no plain statistic."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_latency_p95.period == 60 && aws_cloudwatch_metric_alarm.http_latency_p95.evaluation_periods == 5
    error_message = "The latency alarm must use period 60 and 5 evaluation periods."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_latency_p95.threshold == 300 && aws_cloudwatch_metric_alarm.http_latency_p95.comparison_operator == "GreaterThanThreshold"
    error_message = "The latency alarm must alarm above 300."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_latency_p95.treat_missing_data == "notBreaching"
    error_message = "The latency alarm must treat missing data as notBreaching."
  }
}

run "thresholds_can_be_changed" {
  command = plan

  variables {
    http_5xx_threshold       = 0.1
    latency_p95_threshold_ms = 500
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_5xx.threshold == 0.1
    error_message = "The 5xx threshold must follow http_5xx_threshold."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.http_latency_p95.threshold == 500
    error_message = "The latency threshold must follow latency_p95_threshold_ms."
  }
}

run "both_alarms_notify_the_paging_topic_on_alarm_and_ok" {
  command = plan

  override_resource {
    target          = aws_sns_topic.paging
    override_during = plan
    values = {
      arn = "arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
    }
  }

  assert {
    condition = alltrue([
      for alarm in [aws_cloudwatch_metric_alarm.http_5xx, aws_cloudwatch_metric_alarm.http_latency_p95] :
      alarm.alarm_actions == toset(["arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"])
    ])
    error_message = "Both alarms must have the paging topic as their only alarm action."
  }

  assert {
    condition = alltrue([
      for alarm in [aws_cloudwatch_metric_alarm.http_5xx, aws_cloudwatch_metric_alarm.http_latency_p95] :
      alarm.ok_actions == toset(["arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"])
    ])
    error_message = "Both alarms must have the paging topic as their only OK action."
  }
}
