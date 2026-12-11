mock_provider "aws" {}

# Requirement: Point-in-time recovery and encryption are always on (dynamodb-counter-module).
# One run per scenario; run names are the scenario slugs with "-" turned into "_".

variables {
  table_name = "greeter-http-dev-GreetingsTable-ABC123"
}

run "pitr_is_enabled" {
  command = plan

  assert {
    condition     = aws_dynamodb_table.this.point_in_time_recovery[0].enabled == true
    error_message = "Point-in-time recovery must be enabled."
  }
}

run "sse_is_enabled" {
  command = plan

  assert {
    condition     = aws_dynamodb_table.this.server_side_encryption[0].enabled == true
    error_message = "Server-side encryption must be enabled."
  }
}

run "no_input_disables_the_protections" {
  command = plan

  variables {
    ttl_attribute               = "purge_at"
    deletion_protection_enabled = false
    tags = {
      service = "greeter-http"
    }
  }

  assert {
    condition     = aws_dynamodb_table.this.point_in_time_recovery[0].enabled == true
    error_message = "Point-in-time recovery must stay enabled whatever the optional inputs are."
  }

  assert {
    condition     = aws_dynamodb_table.this.server_side_encryption[0].enabled == true
    error_message = "Server-side encryption must stay enabled whatever the optional inputs are."
  }
}
