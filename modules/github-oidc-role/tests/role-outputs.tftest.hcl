mock_provider "aws" {}

# Requirement: Role outputs (github-oidc-role-module).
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

run "role_arn_is_the_role_arn" {
  command = plan

  override_resource {
    target          = aws_iam_role.this
    override_during = plan
    values = {
      arn = "arn:aws:iam::123456789012:role/greeter-test"
    }
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::123456789012:role/greeter-test"
    error_message = "Output role_arn must equal the role's ARN."
  }
}

run "role_name_is_the_role_name" {
  command = plan

  assert {
    condition     = output.role_name == "greeter-test"
    error_message = "Output role_name must equal the role's name."
  }
}
