mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: Health canary runs the packaged script on a schedule (observability-module).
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

run "canary_defaults_match_the_template" {
  command = plan

  override_resource {
    target          = aws_iam_role.canary
    override_during = plan
    values = {
      arn = "arn:aws:iam::123456789012:role/greeter-http-dev-CanaryRole-5TiEM3P8I6WB"
    }
  }

  assert {
    condition     = aws_synthetics_canary.health.runtime_version == "syn-nodejs-puppeteer-9.0" && aws_synthetics_canary.health.handler == "index.handler"
    error_message = "The canary must default to runtime syn-nodejs-puppeteer-9.0 and handler index.handler."
  }

  assert {
    condition     = aws_synthetics_canary.health.schedule[0].expression == "rate(5 minutes)"
    error_message = "The canary must default to rate(5 minutes)."
  }

  assert {
    condition     = aws_synthetics_canary.health.run_config[0].timeout_in_seconds == 60 && aws_synthetics_canary.health.start_canary == true
    error_message = "The canary must have a 60 second run timeout and start after creation."
  }

  assert {
    condition     = aws_synthetics_canary.health.execution_role_arn == "arn:aws:iam::123456789012:role/greeter-http-dev-CanaryRole-5TiEM3P8I6WB"
    error_message = "The canary must use the module's role."
  }

  assert {
    condition     = aws_synthetics_canary.health.artifact_s3_location == "s3://greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx/canary"
    error_message = "The artifact location must be s3://<bucket name>/canary."
  }
}

run "canary_inputs_are_applied" {
  command = plan

  variables {
    schedule_expression = "rate(10 minutes)"
    runtime_version     = "syn-nodejs-puppeteer-10.0"
  }

  assert {
    condition     = aws_synthetics_canary.health.schedule[0].expression == "rate(10 minutes)"
    error_message = "The schedule must follow schedule_expression."
  }

  assert {
    condition     = aws_synthetics_canary.health.runtime_version == "syn-nodejs-puppeteer-10.0"
    error_message = "The runtime must follow runtime_version."
  }
}

run "the_canary_runs_the_packaged_script" {
  command = plan

  assert {
    condition     = [for source in data.archive_file.canary.source : source.content] == [file("tests/fixtures/canary-script.js")]
    error_message = "The zip must be built from the script in the module, which equals the template's inline script."
  }

  assert {
    condition     = [for source in data.archive_file.canary.source : source.filename] == ["nodejs/node_modules/index.js"]
    error_message = "The script must be packaged as nodejs/node_modules/index.js."
  }

  assert {
    condition     = data.archive_file.canary.type == "zip" && aws_synthetics_canary.health.zip_file == data.archive_file.canary.output_path
    error_message = "The canary must take its code from the zip."
  }
}

run "the_base_url_comes_from_the_api_endpoint" {
  command = plan

  assert {
    condition     = aws_synthetics_canary.health.run_config[0].environment_variables["GREETER_BASE_URL"] == "https://q2ypn34esg.execute-api.eu-west-2.amazonaws.com"
    error_message = "GREETER_BASE_URL must be api_endpoint."
  }
}

run "the_success_alarm_treats_missing_data_as_breaching" {
  command = plan

  override_resource {
    target          = aws_sns_topic.paging
    override_during = plan
    values = {
      arn = "arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.canary_success.namespace == "CloudWatchSynthetics" && aws_cloudwatch_metric_alarm.canary_success.metric_name == "SuccessPercent"
    error_message = "The success alarm must read CloudWatchSynthetics SuccessPercent."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.canary_success.dimensions == tomap({ CanaryName = "greeter-http-dev" })
    error_message = "The success alarm must have the dimension CanaryName = the canary name."
  }

  assert {
    condition = (
      aws_cloudwatch_metric_alarm.canary_success.statistic == "Average" &&
      aws_cloudwatch_metric_alarm.canary_success.period == 300 &&
      aws_cloudwatch_metric_alarm.canary_success.evaluation_periods == 1
    )
    error_message = "The success alarm must use Average, period 300 and 1 evaluation period."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.canary_success.threshold == 100 && aws_cloudwatch_metric_alarm.canary_success.comparison_operator == "LessThanThreshold"
    error_message = "The success alarm must alarm below 100."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.canary_success.treat_missing_data == "breaching"
    error_message = "The success alarm must treat missing data as breaching."
  }

  assert {
    condition = (
      aws_cloudwatch_metric_alarm.canary_success.alarm_actions == toset(["arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"]) &&
      aws_cloudwatch_metric_alarm.canary_success.ok_actions == toset(["arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"])
    )
    error_message = "The success alarm must notify the paging topic on ALARM and OK."
  }
}
