# The greeting-counter table: counter items and TTL'd dedupe items under PK/SK.
# Point-in-time recovery and server-side encryption are always on and have no
# input. SSE uses the AWS-managed aws/dynamodb key, as the live tables do.
resource "aws_dynamodb_table" "this" {
  #checkov:skip=CKV_AWS_119:Both live GreetingsTable tables use SSE with the AWS-managed aws/dynamodb key; counter data is non-sensitive and a CMK would re-encrypt the tables on import
  name                        = var.table_name
  billing_mode                = "PAY_PER_REQUEST"
  hash_key                    = "PK"
  range_key                   = "SK"
  deletion_protection_enabled = var.deletion_protection_enabled
  tags                        = var.tags

  attribute {
    name = "PK"
    type = "S"
  }

  attribute {
    name = "SK"
    type = "S"
  }

  ttl {
    attribute_name = var.ttl_attribute
    enabled        = true
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }
}
