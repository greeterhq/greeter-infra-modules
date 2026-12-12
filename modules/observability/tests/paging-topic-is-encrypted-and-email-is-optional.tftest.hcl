mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: Paging topic is encrypted and email is optional (observability-module).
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

run "the_topic_is_encrypted_with_the_given_key" {
  command = plan

  assert {
    condition     = aws_sns_topic.paging.kms_master_key_id == "06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"
    error_message = "The topic must be encrypted with the key ID taken from kms_key_arn."
  }

  assert {
    condition     = aws_sns_topic.paging.display_name == "greeter-http paging alarms"
    error_message = "The topic display name must default to the template's."
  }
}

run "no_email_means_no_subscription" {
  command = plan

  assert {
    condition     = length(aws_sns_topic_subscription.email) == 0
    error_message = "Without alarm_email there must be no subscription."
  }
}

run "an_email_creates_one_subscription" {
  command = plan

  variables {
    alarm_email = "oncall@example.com"
  }

  override_resource {
    target          = aws_sns_topic.paging
    override_during = plan
    values = {
      arn = "arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
    }
  }

  assert {
    condition     = length(aws_sns_topic_subscription.email) == 1
    error_message = "A non-empty alarm_email must create exactly one subscription."
  }

  assert {
    condition     = aws_sns_topic_subscription.email[0].protocol == "email"
    error_message = "The subscription protocol must be email."
  }

  assert {
    condition     = aws_sns_topic_subscription.email[0].endpoint == "oncall@example.com"
    error_message = "The subscription endpoint must be alarm_email."
  }

  assert {
    condition     = aws_sns_topic_subscription.email[0].topic_arn == "arn:aws:sns:eu-west-2:123456789012:greeter-http-dev-PagingTopic-jyIxyqpFdQuo"
    error_message = "The subscription must be on the paging topic."
  }
}

run "the_email_address_is_sensitive" {
  command = plan

  variables {
    alarm_email = "oncall@example.com"
  }

  assert {
    condition     = length(aws_sns_topic_subscription.email) == 1
    error_message = "The subscription must still be planned."
  }

  assert {
    condition     = issensitive(aws_sns_topic_subscription.email[0].endpoint)
    error_message = "alarm_email must be a sensitive value, so the subscription endpoint is sensitive in the plan."
  }
}
