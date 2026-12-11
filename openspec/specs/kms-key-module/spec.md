# kms-key-module Specification

## Purpose
Defines the kms-key Terraform module: one customer-managed KMS key whose rotation is always on and whose key policy matches the EncryptionKey resource in the greeter-http template, so an existing key can be imported without changes.

## Requirements

### Requirement: Key rotation and key policy
The module SHALL create one KMS key with `enable_key_rotation` always true and no input that changes it. Its key policy SHALL have exactly three statements, matching `EncryptionKey` in the greeter-http template: `EnableRootAccount`, `AllowCloudWatchLogs` and `AllowCloudWatchAlarmsToPublishToEncryptedTopic`. `region` and `account_id` SHALL be required inputs whose validation errors say what is wrong.

#### Scenario: Rotation is always on
- **WHEN** the module is planned with valid `region` and `account_id` and every optional input set to a non-default value
- **THEN** the planned key has `enable_key_rotation` true

#### Scenario: Key policy has exactly the three template statements
- **WHEN** the module is planned with `region` `eu-west-2` and `account_id` `123456789012`
- **THEN** the decoded key policy has version `2012-10-17` and exactly three statements, with Sids `EnableRootAccount`, `AllowCloudWatchLogs` and `AllowCloudWatchAlarmsToPublishToEncryptedTopic` in that order

#### Scenario: Root account statement grants key administration
- **WHEN** the module is planned with `account_id` `123456789012`
- **THEN** `EnableRootAccount` allows principal AWS `arn:aws:iam::123456789012:root` action `kms:*` on resource `*`

#### Scenario: CloudWatch Logs statement is scoped to the region and account
- **WHEN** the module is planned with `region` `eu-west-2` and `account_id` `123456789012`
- **THEN** `AllowCloudWatchLogs` allows service principal `logs.eu-west-2.amazonaws.com` actions `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*` and `kms:Describe*` on resource `*`, with condition `ArnLike` `kms:EncryptionContext:aws:logs:arn` equal to `arn:aws:logs:eu-west-2:123456789012:log-group:*`

#### Scenario: Alarms statement lets CloudWatch publish to an encrypted topic
- **WHEN** the module is planned
- **THEN** `AllowCloudWatchAlarmsToPublishToEncryptedTopic` allows service principal `cloudwatch.amazonaws.com` actions `kms:Decrypt` and `kms:GenerateDataKey*` on resource `*`, with no condition

#### Scenario: Invalid account ID is rejected
- **WHEN** the module is planned with `account_id` `12345`
- **THEN** validation of `account_id` fails with an error saying it must be a 12-digit AWS account ID

#### Scenario: Invalid region is rejected
- **WHEN** the module is planned with `region` `EU West 2`
- **THEN** validation of `region` fails with an error saying it must be an AWS region name of the form `<area>-<direction>-<number>`
