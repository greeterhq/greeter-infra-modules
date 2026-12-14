mock_provider "aws" {}

# Requirement: Permissions are one inline policy from policy_json (github-oidc-role-module).
# One run per scenario; run names are the scenario slugs with "-" turned into "_".

variables {
  role_name         = "greeter-test"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  subjects          = ["repo:greeterhq/greeter-test:ref:refs/heads/main"]
  policy_name       = "greeter-test"
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ReadSloMetrics"
      Effect   = "Allow"
      Action   = ["cloudwatch:GetMetricData"]
      Resource = "*"
    }]
  })
}

run "inline_policy_uses_policy_name_and_policy_json" {
  command = plan

  variables {
    policy_name = "greeter-http-slo-report"
  }

  override_resource {
    target          = aws_iam_role.this
    override_during = plan
    values = {
      id = "greeter-test"
    }
  }

  assert {
    condition     = aws_iam_role_policy.this.name == "greeter-http-slo-report"
    error_message = "The inline policy must be named by policy_name."
  }

  assert {
    condition     = aws_iam_role_policy.this.role == aws_iam_role.this.id
    error_message = "The inline policy must belong to the planned role."
  }

  assert {
    condition     = aws_iam_role_policy.this.policy == var.policy_json
    error_message = "The inline policy document must equal policy_json exactly."
  }
}

run "invalid_policy_json_is_rejected" {
  command = plan

  variables {
    policy_json = "not json"
  }

  expect_failures = [var.policy_json]
}

run "allow_statement_with_notaction_is_rejected" {
  command = plan

  variables {
    policy_json = jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect    = "Allow"
        NotAction = ["iam:*"]
        Resource  = "*"
      }]
    })
  }

  expect_failures = [var.policy_json]
}
