mock_provider "aws" {}

# Requirement: Subjects are non-empty repo subjects without wildcards (github-oidc-role-module).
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

run "empty_subjects_list_is_rejected" {
  command = plan

  variables {
    subjects = []
  }

  expect_failures = [var.subjects]
}

run "subject_without_the_repo_prefix_is_rejected" {
  command = plan

  variables {
    subjects = ["greeterhq/greeter-http"]
  }

  expect_failures = [var.subjects]
}

run "subject_with_a_wildcard_is_rejected" {
  command = plan

  variables {
    subjects = ["repo:greeterhq/*:ref:refs/heads/main"]
  }

  expect_failures = [var.subjects]
}

run "subject_with_a_policy_variable_is_rejected" {
  command = plan

  variables {
    # "$${" is the HCL escape for a literal "${".
    subjects = ["repo:greeterhq/$${token.actions.githubusercontent.com:sub}"]
  }

  expect_failures = [var.subjects]
}

run "immutable_repository_subject_is_accepted" {
  command = plan

  variables {
    subjects = ["repo:greeterhq@343557488/greeter-http@1411751625:ref:refs/heads/main"]
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:greeterhq@343557488/greeter-http@1411751625:ref:refs/heads/main"
    error_message = "The sub condition must equal the given immutable repository subject."
  }
}
