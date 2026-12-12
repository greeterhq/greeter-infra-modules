mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: Burn-rate alarms page through composite alarms (observability-module).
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

run "window_alarms_read_the_request_metric_of_this_stack" {
  command = plan

  assert {
    condition = alltrue([
      for alarm in [
        aws_cloudwatch_metric_alarm.fast_burn_long,
        aws_cloudwatch_metric_alarm.fast_burn_short,
        aws_cloudwatch_metric_alarm.slow_burn_long,
        aws_cloudwatch_metric_alarm.slow_burn_short,
        ] : (
        length([for q in alarm.metric_query : q if q.id == "ratio"]) == 1 &&
        [for q in alarm.metric_query : q.expression if q.id == "ratio"][0] == "IF(total > 0, FILL(errors, 0) / total, 0)" &&
        [for q in alarm.metric_query : q.label if q.id == "ratio"][0] == "error ratio" &&
        [for q in alarm.metric_query : q.return_data if q.id == "ratio"][0] == true
      )
    ])
    error_message = "Each window alarm must return the ratio expression IF(total > 0, FILL(errors, 0) / total, 0)."
  }

  assert {
    condition = alltrue([
      for alarm in [
        aws_cloudwatch_metric_alarm.fast_burn_long,
        aws_cloudwatch_metric_alarm.fast_burn_short,
        aws_cloudwatch_metric_alarm.slow_burn_long,
        aws_cloudwatch_metric_alarm.slow_burn_short,
        ] : (
        [for q in alarm.metric_query : q.metric[0].namespace if q.id == "errors"][0] == "greeterHQ/greeter-http" &&
        [for q in alarm.metric_query : q.metric[0].metric_name if q.id == "errors"][0] == "Requests" &&
        [for q in alarm.metric_query : q.metric[0].stat if q.id == "errors"][0] == "Sum" &&
        [for q in alarm.metric_query : q.return_data if q.id == "errors"][0] == false &&
        [for q in alarm.metric_query : q.metric[0].dimensions if q.id == "errors"][0] == tomap({
          Service   = "greeter-http"
          Stack     = "greeter-http-dev"
          Synthetic = "false"
          Outcome   = "server_error"
        })
      )
    ])
    error_message = "The errors query of each window alarm must sum Requests for this stack with Outcome server_error."
  }

  assert {
    condition = alltrue([
      for alarm in [
        aws_cloudwatch_metric_alarm.fast_burn_long,
        aws_cloudwatch_metric_alarm.fast_burn_short,
        aws_cloudwatch_metric_alarm.slow_burn_long,
        aws_cloudwatch_metric_alarm.slow_burn_short,
        ] : (
        [for q in alarm.metric_query : q.metric[0].namespace if q.id == "total"][0] == "greeterHQ/greeter-http" &&
        [for q in alarm.metric_query : q.metric[0].metric_name if q.id == "total"][0] == "Requests" &&
        [for q in alarm.metric_query : q.metric[0].stat if q.id == "total"][0] == "Sum" &&
        [for q in alarm.metric_query : q.return_data if q.id == "total"][0] == false &&
        [for q in alarm.metric_query : q.metric[0].dimensions if q.id == "total"][0] == tomap({
          Service   = "greeter-http"
          Stack     = "greeter-http-dev"
          Synthetic = "false"
        })
      )
    ])
    error_message = "The total query of each window alarm must sum Requests for this stack without an Outcome dimension."
  }
}

run "default_windows_and_thresholds_match_the_template" {
  command = plan

  assert {
    condition = (
      [for q in aws_cloudwatch_metric_alarm.fast_burn_long.metric_query : q.metric[0].period if q.id == "errors"][0] == 3600 &&
      [for q in aws_cloudwatch_metric_alarm.fast_burn_short.metric_query : q.metric[0].period if q.id == "errors"][0] == 300 &&
      [for q in aws_cloudwatch_metric_alarm.slow_burn_long.metric_query : q.metric[0].period if q.id == "errors"][0] == 21600 &&
      [for q in aws_cloudwatch_metric_alarm.slow_burn_short.metric_query : q.metric[0].period if q.id == "errors"][0] == 1800
    )
    error_message = "The window periods must default to 3600, 300, 21600 and 1800 seconds."
  }

  assert {
    condition = (
      abs(aws_cloudwatch_metric_alarm.fast_burn_long.threshold - 0.0144) < 0.000000000001 &&
      abs(aws_cloudwatch_metric_alarm.fast_burn_short.threshold - 0.0144) < 0.000000000001 &&
      abs(aws_cloudwatch_metric_alarm.slow_burn_long.threshold - 0.006) < 0.000000000001 &&
      abs(aws_cloudwatch_metric_alarm.slow_burn_short.threshold - 0.006) < 0.000000000001
    )
    error_message = "The thresholds must default to 14.4 * 0.001 for the fast alarms and 6 * 0.001 for the slow alarms."
  }

  assert {
    condition = alltrue([
      for alarm in [
        aws_cloudwatch_metric_alarm.fast_burn_long,
        aws_cloudwatch_metric_alarm.fast_burn_short,
        aws_cloudwatch_metric_alarm.slow_burn_long,
        aws_cloudwatch_metric_alarm.slow_burn_short,
        ] : (
        alarm.evaluation_periods == 1 &&
        alarm.datapoints_to_alarm == 1 &&
        alarm.comparison_operator == "GreaterThanThreshold" &&
        alarm.treat_missing_data == "notBreaching"
      )
    ])
    error_message = "Each window alarm must use 1 evaluation period, 1 datapoint, GreaterThanThreshold and notBreaching."
  }
}

run "burn_inputs_change_thresholds_and_periods" {
  command = plan

  variables {
    error_budget          = 0.01
    fast_burn_rate        = 10
    fast_burn_long_period = 7200
  }

  assert {
    condition = (
      abs(aws_cloudwatch_metric_alarm.fast_burn_long.threshold - 0.1) < 0.000000000001 &&
      abs(aws_cloudwatch_metric_alarm.fast_burn_short.threshold - 0.1) < 0.000000000001
    )
    error_message = "The fast alarms must use threshold fast_burn_rate * error_budget."
  }

  assert {
    condition     = [for q in aws_cloudwatch_metric_alarm.fast_burn_long.metric_query : q.metric[0].period if q.id == "errors"][0] == 7200
    error_message = "The long fast-burn window must follow fast_burn_long_period."
  }
}

run "window_alarms_have_no_actions" {
  command = plan

  assert {
    condition = alltrue([
      for alarm in [
        aws_cloudwatch_metric_alarm.fast_burn_long,
        aws_cloudwatch_metric_alarm.fast_burn_short,
        aws_cloudwatch_metric_alarm.slow_burn_long,
        aws_cloudwatch_metric_alarm.slow_burn_short,
        ] : (
        try(length(alarm.alarm_actions), 0) == 0 &&
        try(length(alarm.ok_actions), 0) == 0 &&
        try(length(alarm.insufficient_data_actions), 0) == 0
      )
    ])
    error_message = "The window alarms must have no alarm, OK or insufficient-data actions."
  }
}

run "composite_alarms_combine_each_pair_and_notify_the_paging_topic" {
  command = plan

  override_resource {
    target          = aws_sns_topic.paging
    override_during = plan
    values = {
      arn = "arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.fast_burn_page.alarm_rule == "ALARM(\"greeter-http-dev-FastBurn1hAlarm-cReyXlUAWw8y\") AND ALARM(\"greeter-http-dev-FastBurn5mAlarm-UrfF9guph3oY\")"
    error_message = "FastBurnPageAlarm must need both fast-burn window alarms."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.slow_burn_ticket.alarm_rule == "ALARM(\"greeter-http-dev-SlowBurn6hAlarm-2C6EAhOn1ui8\") AND ALARM(\"greeter-http-dev-SlowBurn30mAlarm-BSs42FbypLSs\")"
    error_message = "SlowBurnTicketAlarm must need both slow-burn window alarms."
  }

  assert {
    condition = alltrue([
      for alarm in [aws_cloudwatch_composite_alarm.fast_burn_page, aws_cloudwatch_composite_alarm.slow_burn_ticket] :
      alarm.alarm_actions == toset(["arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"]) &&
      alarm.ok_actions == toset(["arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"])
    ])
    error_message = "Both composite alarms must have the paging topic as their only alarm and OK action."
  }
}
