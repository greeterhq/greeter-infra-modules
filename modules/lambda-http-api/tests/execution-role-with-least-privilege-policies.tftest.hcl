mock_provider "aws" {}

# Requirement: Execution role with least-privilege policies (lambda-http-api-module).
# One run per scenario; run names are the scenario slugs with "-" turned into "_".

variables {
  region                = "eu-west-2"
  account_id            = "123456789012"
  function_name         = "greeter-http-dev-GreeterFunction-1InZLkwnskyH"
  role_name             = "greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"
  data_policy_name      = "GreeterFunctionRolePolicy0"
  tracing_policy_name   = "GreeterFunctionRolePolicy1"
  api_name              = "greeter-http-dev"
  access_log_group_name = "/aws/apigateway/greeter-http-dev-access"
  statement_id          = "greeter-http-dev-GreeterFunctionPostGreetingPermission-PAGq5ez8wSlg"
  handler               = "lambda_function.handler"
  filename              = "lambda_function.zip"
  source_code_hash      = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
  kms_key_arn           = "arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"
  table_arn             = "arn:aws:dynamodb:eu-west-2:123456789012:table/greeter-http-dev-GreetingsTable-ABC123"
  managed_policy_arns = [
    "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
    "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess",
  ]
}

run "only_lambda_can_assume_the_role" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_role.this.assume_role_policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Effect    = "Allow"
          Action    = ["sts:AssumeRole"]
          Principal = { Service = ["lambda.amazonaws.com"] }
        },
      ]
    }
    error_message = "The trust policy must allow only lambda.amazonaws.com to sts:AssumeRole."
  }
}

run "managed_policies_are_attached" {
  command = plan

  assert {
    condition = toset([for attachment in aws_iam_role_policy_attachment.managed : attachment.policy_arn]) == toset([
      "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole",
      "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess",
    ])
    error_message = "Exactly the two managed policies must be attached."
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.managed) == 2
    error_message = "Exactly two managed policy attachments must be planned."
  }

  assert {
    condition     = alltrue([for attachment in aws_iam_role_policy_attachment.managed : attachment.role == "greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR"])
    error_message = "Every attachment must target the module's role."
  }
}

run "data_policy_is_scoped_to_the_table_and_the_key" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_role_policy.data.policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Effect   = "Allow"
          Action   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]
          Resource = "arn:aws:dynamodb:eu-west-2:123456789012:table/greeter-http-dev-GreetingsTable-ABC123"
        },
        {
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = "arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1"
        },
      ]
    }
    error_message = "The data policy must hold exactly the DynamoDB statement on the table and the kms:Decrypt statement on the key."
  }
}

run "tracing_policy_allows_only_the_three_x_ray_write_actions" {
  command = plan

  assert {
    condition = jsondecode(aws_iam_role_policy.tracing.policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Effect   = "Allow"
          Action   = ["xray:PutTraceSegments", "xray:PutSpans", "xray:PutSpansForIndexing"]
          Resource = "*"
        },
      ]
    }
    error_message = "The tracing policy must hold exactly one statement with the three X-Ray write actions on *."
  }
}

run "invalid_table_and_managed_policy_arns_are_rejected" {
  command = plan

  variables {
    table_arn           = "GreetingsTable"
    managed_policy_arns = ["arn:aws:iam::123456789012:policy/CustomerManaged"]
  }

  expect_failures = [
    var.table_arn,
    var.managed_policy_arns,
  ]
}

# Written now, made to pass in group 3 of tasks.md (security review S2).
run "broad_managed_policies_are_rejected" {
  command = plan

  variables {
    managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
  }

  expect_failures = [var.managed_policy_arns]
}
