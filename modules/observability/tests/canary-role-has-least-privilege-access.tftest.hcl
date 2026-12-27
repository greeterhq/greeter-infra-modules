mock_provider "aws" {}
mock_provider "archive" {}

# Requirement: Canary role has least-privilege access (observability-module).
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

run "only_lambda_can_assume_the_role" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_role.canary.assume_role_policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Effect    = "Allow"
          Principal = { Service = "lambda.amazonaws.com" }
          Action    = "sts:AssumeRole"
        },
      ]
    }
    error_message = "The trust policy must have one Allow statement for sts:AssumeRole by lambda.amazonaws.com."
  }
}

run "the_policy_matches_the_template" {
  command = plan

  assert {
    condition     = aws_iam_role_policy.canary.name == "canary-permissions"
    error_message = "The inline policy must be named canary-permissions."
  }

  assert {
    condition = jsondecode(aws_iam_role_policy.canary.policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Effect = "Allow"
          Action = ["s3:PutObject", "s3:GetObject", "s3:GetBucketLocation"]
          Resource = [
            "arn:aws:s3:::greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx",
            "arn:aws:s3:::greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx/*",
          ]
        },
        {
          Effect   = "Allow"
          Action   = ["s3:ListAllMyBuckets"]
          Resource = "*"
        },
        {
          Effect    = "Allow"
          Action    = ["cloudwatch:PutMetricData"]
          Resource  = "*"
          Condition = { StringEquals = { "cloudwatch:namespace" = "CloudWatchSynthetics" } }
        },
        {
          Effect   = "Allow"
          Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
          Resource = "arn:aws:logs:eu-west-2:123456789012:log-group:/aws/lambda/cwsyn-*"
        },
        {
          Effect   = "Allow"
          Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
          Resource = "arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"
        },
      ]
    }
    error_message = "The policy must have five statements, in order: S3 object actions, ListAllMyBuckets, PutMetricData limited to the CloudWatchSynthetics namespace, logs and KMS."
  }
}

run "the_plan_passes_the_iam_policy_rule" {
  command = plan

  assert {
    condition = !anytrue([
      for action in flatten([for statement in jsondecode(aws_iam_role_policy.canary.policy).Statement : statement.Action]) :
      strcontains(action, "*")
    ])
    error_message = "No action in the policy may contain a wildcard."
  }

  assert {
    condition = [
      for statement in jsondecode(aws_iam_role_policy.canary.policy).Statement : statement.Action if statement.Resource == "*"
    ] == [["s3:ListAllMyBuckets"], ["cloudwatch:PutMetricData"]]
    error_message = "Resource * may appear only on two statements: s3:ListAllMyBuckets alone, then cloudwatch:PutMetricData alone."
  }

  assert {
    condition = [
      for statement in jsondecode(aws_iam_role_policy.canary.policy).Statement : try(statement.Condition, null) if statement.Resource == "*"
    ] == [null, { StringEquals = { "cloudwatch:namespace" = "CloudWatchSynthetics" } }]
    error_message = "ListAllMyBuckets must have no condition, and PutMetricData must be limited by StringEquals on cloudwatch:namespace CloudWatchSynthetics."
  }
}
