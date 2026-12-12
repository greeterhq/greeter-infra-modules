mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: Canary artifacts bucket is encrypted, private and expiring (observability-module).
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

run "the_bucket_is_encrypted_with_the_given_key" {
  command = plan

  assert {
    condition = flatten([
      for rule in aws_s3_bucket_server_side_encryption_configuration.artifacts.rule :
      [for default in rule.apply_server_side_encryption_by_default : default.sse_algorithm]
    ]) == ["aws:kms"]
    error_message = "The bucket's default encryption must be aws:kms."
  }

  assert {
    condition = flatten([
      for rule in aws_s3_bucket_server_side_encryption_configuration.artifacts.rule :
      [for default in rule.apply_server_side_encryption_by_default : default.kms_master_key_id]
    ]) == ["arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"]
    error_message = "The bucket's default encryption must use kms_key_arn."
  }
}

run "all_public_access_is_blocked" {
  command = plan

  variables {
    artifact_expiration_days = 7
    schedule_expression      = "rate(10 minutes)"
    runtime_version          = "syn-nodejs-puppeteer-10.0"
    alarm_email              = "oncall@example.com"
    http_5xx_threshold       = 0.1
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.artifacts.block_public_acls == true &&
      aws_s3_bucket_public_access_block.artifacts.block_public_policy == true &&
      aws_s3_bucket_public_access_block.artifacts.ignore_public_acls == true &&
      aws_s3_bucket_public_access_block.artifacts.restrict_public_buckets == true
    )
    error_message = "All four public access block settings must be true."
  }
}

run "objects_expire_after_30_days_by_default" {
  command = plan

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.artifacts.rule) == 1
    error_message = "The bucket must have exactly one lifecycle rule."
  }

  assert {
    condition = (
      aws_s3_bucket_lifecycle_configuration.artifacts.rule[0].id == "expire-canary-artifacts" &&
      aws_s3_bucket_lifecycle_configuration.artifacts.rule[0].status == "Enabled" &&
      aws_s3_bucket_lifecycle_configuration.artifacts.rule[0].expiration[0].days == 30
    )
    error_message = "The rule expire-canary-artifacts must be enabled and expire objects after 30 days."
  }
}

run "the_expiry_can_be_changed" {
  command = plan

  variables {
    artifact_expiration_days = 7
  }

  assert {
    condition     = aws_s3_bucket_lifecycle_configuration.artifacts.rule[0].expiration[0].days == 7
    error_message = "The expiry must follow artifact_expiration_days."
  }
}

run "a_zero_day_expiry_is_rejected" {
  command = plan

  variables {
    artifact_expiration_days = 0
  }

  expect_failures = [
    var.artifact_expiration_days,
  ]
}
