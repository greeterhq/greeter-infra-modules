mock_provider "aws" {}

# Requirement: Role identity and session settings (github-oidc-role-module).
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

run "defaults_reproduce_the_live_role" {
  command = plan

  assert {
    condition     = aws_iam_role.this.name == "greeter-test"
    error_message = "The role must be named by role_name."
  }

  assert {
    condition     = aws_iam_role.this.path == "/"
    error_message = "path must default to /."
  }

  assert {
    condition     = aws_iam_role.this.max_session_duration == 3600
    error_message = "max_session_duration must default to 3600."
  }

  assert {
    condition     = aws_iam_role.this.description == null
    error_message = "description must default to none."
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == null
    error_message = "permissions_boundary must default to none."
  }

  assert {
    condition     = try(length(aws_iam_role.this.tags), 0) == 0
    error_message = "tags must default to none."
  }
}

run "optional_inputs_are_applied" {
  command = plan

  variables {
    path                     = "/ci/"
    description              = "CI role"
    max_session_duration     = 7200
    permissions_boundary_arn = "arn:aws:iam::123456789012:policy/greeter-boundary"
    tags = {
      service = "greeter-http"
    }
  }

  assert {
    condition     = aws_iam_role.this.path == "/ci/"
    error_message = "The role must use var.path."
  }

  assert {
    condition     = aws_iam_role.this.description == "CI role"
    error_message = "The role must use var.description."
  }

  assert {
    condition     = aws_iam_role.this.max_session_duration == 7200
    error_message = "The role must use var.max_session_duration."
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::123456789012:policy/greeter-boundary"
    error_message = "The role must use var.permissions_boundary_arn."
  }

  assert {
    condition     = aws_iam_role.this.tags == tomap({ service = "greeter-http" })
    error_message = "The role must carry var.tags."
  }
}

run "invalid_role_name_is_rejected" {
  command = plan

  variables {
    role_name = "bad role name"
  }

  expect_failures = [var.role_name]
}

run "session_duration_out_of_range_is_rejected" {
  command = plan

  variables {
    max_session_duration = 900
  }

  expect_failures = [var.max_session_duration]
}

run "invalid_permissions_boundary_arn_is_rejected" {
  command = plan

  variables {
    permissions_boundary_arn = "not-an-arn"
  }

  expect_failures = [var.permissions_boundary_arn]
}
