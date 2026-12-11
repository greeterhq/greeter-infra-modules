# dynamodb-counter-module Specification

## Purpose
Defines the dynamodb-counter Terraform module: the greeting-counter table with its key schema, inputs and outputs, and the backup and encryption protections no caller can turn off, shaped so the existing GreetingsTable can be imported without changes.

## Requirements

### Requirement: Point-in-time recovery and encryption are always on
The module SHALL create its table with point-in-time recovery enabled and server-side encryption enabled. No input SHALL disable either.

#### Scenario: PITR is enabled
- **WHEN** the module is planned with a valid `table_name`
- **THEN** the planned table has `point_in_time_recovery` with `enabled` true

#### Scenario: SSE is enabled
- **WHEN** the module is planned with a valid `table_name`
- **THEN** the planned table has `server_side_encryption` with `enabled` true

#### Scenario: No input disables the protections
- **WHEN** the module is planned with every optional input set to a non-default value
- **THEN** the planned table still has point-in-time recovery and server-side encryption enabled

### Requirement: Counter table schema, inputs and outputs
`table_name` SHALL be a required, validated input. The table SHALL have string keys `PK` (hash) and `SK` (range), billing mode `PAY_PER_REQUEST`, and TTL on the attribute given by input `ttl_attribute` (default `expires_at`). `deletion_protection_enabled` SHALL be an input defaulting to true, and `tags` an input. The module SHALL output `table_name` and `table_arn`.

#### Scenario: Table name is applied
- **WHEN** the module is planned with `table_name` `greeter-http-dev-GreetingsTable-ABC123`
- **THEN** the planned table's name is `greeter-http-dev-GreetingsTable-ABC123`

#### Scenario: Invalid table name is rejected
- **WHEN** the module is planned with `table_name` `bad name!`
- **THEN** validation of `table_name` fails with an error saying it must be 3 to 255 characters of letters, digits, `_`, `-` or `.`

#### Scenario: Keys are PK and SK strings
- **WHEN** the module is planned
- **THEN** the planned table has `hash_key` `PK`, `range_key` `SK`, and exactly the attributes `PK` and `SK`, both of type `S`

#### Scenario: Billing is on demand
- **WHEN** the module is planned
- **THEN** the planned table has `billing_mode` `PAY_PER_REQUEST`

#### Scenario: TTL defaults to expires_at
- **WHEN** the module is planned without `ttl_attribute`
- **THEN** the planned table has TTL enabled on attribute `expires_at`

#### Scenario: TTL attribute can be changed
- **WHEN** the module is planned with `ttl_attribute` `purge_at`
- **THEN** the planned table has TTL enabled on attribute `purge_at`

#### Scenario: Deletion protection defaults to on
- **WHEN** the module is planned without `deletion_protection_enabled`
- **THEN** the planned table has `deletion_protection_enabled` true

#### Scenario: Deletion protection can be turned off
- **WHEN** the module is planned with `deletion_protection_enabled` false
- **THEN** the planned table has `deletion_protection_enabled` false

#### Scenario: Tags are applied
- **WHEN** the module is planned with `tags` `{ service = "greeter-http" }`
- **THEN** the planned table's tags are `{ service = "greeter-http" }`

#### Scenario: Outputs expose the table name and ARN
- **WHEN** the module is planned with the table ARN overridden to `arn:aws:dynamodb:eu-west-2:123456789012:table/greeter-http-dev-GreetingsTable-ABC123`
- **THEN** output `table_name` equals the input name and output `table_arn` equals that ARN
