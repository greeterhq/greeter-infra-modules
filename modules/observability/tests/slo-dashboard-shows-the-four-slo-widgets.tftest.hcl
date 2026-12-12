mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: SLO dashboard shows the four SLO widgets (observability-module).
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

run "the_dashboard_is_named_after_the_stack" {
  command = plan

  variables {
    stack_name = "greeter-http-stage"
  }

  assert {
    condition     = aws_cloudwatch_dashboard.slo.dashboard_name == "greeter-http-stage-slo"
    error_message = "Without dashboard_name the dashboard must be named <stack_name>-slo."
  }
}

run "the_dashboard_body_matches_the_template" {
  command = plan

  assert {
    condition     = jsondecode(aws_cloudwatch_dashboard.slo.dashboard_body) == jsondecode(file("tests/fixtures/slo-dashboard-body.json"))
    error_message = "The dashboard body, decoded, must equal the template's body for the dev stack."
  }

  assert {
    condition = [for widget in jsondecode(aws_cloudwatch_dashboard.slo.dashboard_body).widgets : widget.properties.title] == [
      "Availability SLI (28d)",
      "Error budget remaining (28d)",
      "Burn rate",
      "Latency p95",
    ]
    error_message = "The dashboard must hold the four SLO widgets in order."
  }
}

run "error_budget_and_latency_objective_come_from_inputs" {
  command = plan

  variables {
    error_budget             = 0.01
    latency_p95_threshold_ms = 500
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_dashboard.slo.dashboard_body).widgets[1].properties.metrics[0][0].expression == "100 * (1 - (FILL(m1, 0) / m2) / 0.01)"
    error_message = "The error budget widget must divide by error_budget."
  }

  assert {
    condition = (
      jsondecode(aws_cloudwatch_dashboard.slo.dashboard_body).widgets[2].properties.metrics[0][0].expression == "(FILL(m1, 0) / m2) / 0.01" &&
      jsondecode(aws_cloudwatch_dashboard.slo.dashboard_body).widgets[2].properties.metrics[3][0].expression == "(FILL(m3, 0) / m4) / 0.01"
    )
    error_message = "Both burn rate expressions must divide by error_budget."
  }

  assert {
    condition = (
      jsondecode(aws_cloudwatch_dashboard.slo.dashboard_body).widgets[3].properties.annotations.horizontal[0].value == 500 &&
      jsondecode(aws_cloudwatch_dashboard.slo.dashboard_body).widgets[3].properties.annotations.horizontal[0].label == "Objective (500 ms)"
    )
    error_message = "The latency annotation must follow latency_p95_threshold_ms."
  }
}
