mock_provider "aws" {}

# Requirement: Trust policy allows only GitHub OIDC web identity (github-oidc-role-module).
# One run per scenario; run names are the scenario slugs with "-" turned into "_".

variables {
  role_name         = "greeter-test"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  subjects          = ["repo:greeterhq/greeter-test:ref:refs/heads/main"]
  policy_name       = "greeter-test"
  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ReadMetrics"
      Effect   = "Allow"
      Action   = ["cloudwatch:GetMetricData"]
      Resource = "*"
    }]
  })
}

run "trust_policy_has_one_web_identity_statement" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Version == "2012-10-17"
    error_message = "The trust policy version must be 2012-10-17."
  }

  assert {
    condition     = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 1
    error_message = "The trust policy must have exactly one statement."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Effect == "Allow"
    error_message = "The trust statement must be Allow."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Principal == { Federated = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
    error_message = "The principal must be Federated oidc_provider_arn and nothing else."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Action == "sts:AssumeRoleWithWebIdentity"
    error_message = "The only action must be sts:AssumeRoleWithWebIdentity."
  }
}

run "trust_condition_uses_stringequals_only" {
  command = plan

  assert {
    condition     = keys(jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition) == ["StringEquals"]
    error_message = "The condition must have exactly one operator, StringEquals (never StringLike)."
  }

  assert {
    condition     = keys(jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals) == ["token.actions.githubusercontent.com:aud", "token.actions.githubusercontent.com:sub"]
    error_message = "StringEquals must hold exactly the aud and sub keys."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "aud must be sts.amazonaws.com."
  }
}

run "one_subject_is_rendered_as_a_string" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:greeterhq/greeter-test:ref:refs/heads/main"
    error_message = "One subject must be rendered as that string, not as a list."
  }
}

run "several_subjects_are_rendered_as_a_list" {
  command = plan

  variables {
    # Deliberately not in sorted order.
    subjects = [
      "repo:greeterhq/greeter-test:ref:refs/heads/main",
      "repo:greeterhq/greeter-other:ref:refs/heads/main",
    ]
  }

  assert {
    condition = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == [
      "repo:greeterhq/greeter-other:ref:refs/heads/main",
      "repo:greeterhq/greeter-test:ref:refs/heads/main",
    ]
    error_message = "Several subjects must be rendered as a list in sorted order."
  }
}

run "invalid_oidc_provider_arn_is_rejected" {
  command = plan

  variables {
    oidc_provider_arn = "arn:aws:iam::123456789012:role/not-a-provider"
  }

  expect_failures = [var.oidc_provider_arn]
}
