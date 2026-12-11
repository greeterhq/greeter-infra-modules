mock_provider "aws" {}

# Requirement: Key rotation and key policy (kms-key-module).
# One run per scenario; run names are the scenario slugs with "-" turned into "_".

variables {
  region      = "eu-west-2"
  account_id  = "123456789012"
  description = "greeter-http CMK for logs and Lambda env var encryption."
}

run "rotation_is_always_on" {
  command = plan

  variables {
    description = "A different description"
    tags = {
      service = "greeter-http"
    }
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation == true
    error_message = "enable_key_rotation must be true whatever the optional inputs are."
  }
}

run "key_policy_has_exactly_the_three_template_statements" {
  command = plan

  assert {
    condition     = jsondecode(aws_kms_key.this.policy).Version == "2012-10-17"
    error_message = "The key policy version must be 2012-10-17."
  }

  assert {
    condition = [for statement in jsondecode(aws_kms_key.this.policy).Statement : statement.Sid] == [
      "EnableRootAccount",
      "AllowCloudWatchLogs",
      "AllowCloudWatchAlarmsToPublishToEncryptedTopic",
    ]
    error_message = "The key policy must have exactly the three EncryptionKey statements, in template order."
  }
}

run "root_account_statement_grants_key_administration" {
  command = plan

  assert {
    condition = [for statement in jsondecode(aws_kms_key.this.policy).Statement : statement if statement.Sid == "EnableRootAccount"] == [
      {
        Sid       = "EnableRootAccount"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::123456789012:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
    ]
    error_message = "EnableRootAccount must allow arn:aws:iam::<account_id>:root kms:* on *."
  }
}

run "cloudwatch_logs_statement_is_scoped_to_the_region_and_account" {
  command = plan

  assert {
    condition = [for statement in jsondecode(aws_kms_key.this.policy).Statement : statement if statement.Sid == "AllowCloudWatchLogs"] == [
      {
        Sid       = "AllowCloudWatchLogs"
        Effect    = "Allow"
        Principal = { Service = "logs.eu-west-2.amazonaws.com" }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:Describe*",
        ]
        Resource = "*"
        Condition = {
          ArnLike = {
            "kms:EncryptionContext:aws:logs:arn" = "arn:aws:logs:eu-west-2:123456789012:log-group:*"
          }
        }
      },
    ]
    error_message = "AllowCloudWatchLogs must match the template statement for the given region and account."
  }
}

run "alarms_statement_lets_cloudwatch_publish_to_an_encrypted_topic" {
  command = plan

  assert {
    condition = [for statement in jsondecode(aws_kms_key.this.policy).Statement : statement if statement.Sid == "AllowCloudWatchAlarmsToPublishToEncryptedTopic"] == [
      {
        Sid       = "AllowCloudWatchAlarmsToPublishToEncryptedTopic"
        Effect    = "Allow"
        Principal = { Service = "cloudwatch.amazonaws.com" }
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey*",
        ]
        Resource = "*"
      },
    ]
    error_message = "AllowCloudWatchAlarmsToPublishToEncryptedTopic must match the template statement, with no condition."
  }
}

run "invalid_account_id_is_rejected" {
  command = plan

  variables {
    account_id = "12345"
  }

  expect_failures = [var.account_id]
}

run "invalid_region_is_rejected" {
  command = plan

  variables {
    region = "EU West 2"
  }

  expect_failures = [var.region]
}
