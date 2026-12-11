mock_provider "aws" {}

# Requirement: Counter table schema, inputs and outputs (dynamodb-counter-module).
# One run per scenario; run names are the scenario slugs with "-" turned into "_".

variables {
  table_name = "greeter-http-dev-GreetingsTable-ABC123"
}

run "table_name_is_applied" {
  command = plan

  assert {
    condition     = aws_dynamodb_table.this.name == "greeter-http-dev-GreetingsTable-ABC123"
    error_message = "The table must be named by var.table_name."
  }
}

run "invalid_table_name_is_rejected" {
  command = plan

  variables {
    table_name = "bad name!"
  }

  expect_failures = [var.table_name]
}

run "keys_are_pk_and_sk_strings" {
  command = plan

  assert {
    condition     = aws_dynamodb_table.this.hash_key == "PK"
    error_message = "The hash key must be PK."
  }

  assert {
    condition     = aws_dynamodb_table.this.range_key == "SK"
    error_message = "The range key must be SK."
  }

  assert {
    condition = toset([for attribute in aws_dynamodb_table.this.attribute : { name = attribute.name, type = attribute.type }]) == toset([
      { name = "PK", type = "S" },
      { name = "SK", type = "S" },
    ])
    error_message = "The table must have exactly the string attributes PK and SK."
  }
}

run "billing_is_on_demand" {
  command = plan

  assert {
    condition     = aws_dynamodb_table.this.billing_mode == "PAY_PER_REQUEST"
    error_message = "The table must use PAY_PER_REQUEST billing."
  }
}

run "ttl_defaults_to_expires_at" {
  command = plan

  assert {
    condition     = aws_dynamodb_table.this.ttl[0].enabled == true && aws_dynamodb_table.this.ttl[0].attribute_name == "expires_at"
    error_message = "TTL must be enabled on expires_at by default."
  }
}

run "ttl_attribute_can_be_changed" {
  command = plan

  variables {
    ttl_attribute = "purge_at"
  }

  assert {
    condition     = aws_dynamodb_table.this.ttl[0].enabled == true && aws_dynamodb_table.this.ttl[0].attribute_name == "purge_at"
    error_message = "TTL must be enabled on var.ttl_attribute."
  }
}

run "deletion_protection_defaults_to_on" {
  command = plan

  assert {
    condition     = aws_dynamodb_table.this.deletion_protection_enabled == true
    error_message = "Deletion protection must default to true."
  }
}

run "deletion_protection_can_be_turned_off" {
  command = plan

  variables {
    deletion_protection_enabled = false
  }

  assert {
    condition     = aws_dynamodb_table.this.deletion_protection_enabled == false
    error_message = "deletion_protection_enabled = false must turn deletion protection off."
  }
}

run "tags_are_applied" {
  command = plan

  variables {
    tags = {
      service = "greeter-http"
    }
  }

  assert {
    condition     = aws_dynamodb_table.this.tags == tomap({ service = "greeter-http" })
    error_message = "The table must carry var.tags."
  }
}

run "outputs_expose_the_table_name_and_arn" {
  command = plan

  override_resource {
    target          = aws_dynamodb_table.this
    override_during = plan
    values = {
      arn = "arn:aws:dynamodb:eu-west-2:123456789012:table/greeter-http-dev-GreetingsTable-ABC123"
    }
  }

  assert {
    condition     = output.table_name == "greeter-http-dev-GreetingsTable-ABC123"
    error_message = "Output table_name must equal var.table_name."
  }

  assert {
    condition     = output.table_arn == "arn:aws:dynamodb:eu-west-2:123456789012:table/greeter-http-dev-GreetingsTable-ABC123"
    error_message = "Output table_arn must equal the table's ARN."
  }
}
