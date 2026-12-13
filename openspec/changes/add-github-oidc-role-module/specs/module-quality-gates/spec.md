## MODIFIED Requirements

### Requirement: IAM identity policies have no wildcards
A conftest policy over `terraform show -json` plans SHALL deny any `aws_iam_policy`, `aws_iam_role_policy` or `aws_iam_role` inline policy whose statement has `*` anywhere in an `Action`, or has `Resource` `*` unless every action in that statement is in the allowlist (see scenarios). It SHALL also deny any Allow statement that uses `NotAction` or `NotResource`. The message SHALL name the resource address. KMS key policies SHALL NOT be checked.
#### Scenario: Wildcard action is denied
- **WHEN** a planned `aws_iam_policy` has a statement with `Action` `s3:*`, or with `Action` `["kms:Describe*"]`
- **THEN** the policy denies it with a message naming the resource address
#### Scenario: Resource star with a non-allowlisted action is denied
- **WHEN** a planned `aws_iam_role_policy` has a statement with `Resource` `*` and `Action` `["xray:PutTraceSegments", "dynamodb:GetItem"]`
- **THEN** the policy denies it with a message naming the resource address
#### Scenario: Resource star with only allowlisted actions passes
- **WHEN** a planned policy statement has `Resource` `*` and only actions from `xray:PutTraceSegments`, `xray:PutSpans`, `xray:PutSpansForIndexing`, `cloudwatch:PutMetricData`, `cloudwatch:GetMetricData` and `s3:ListAllMyBuckets`
- **THEN** the policy reports no denial
#### Scenario: Inline role policy is checked
- **WHEN** a planned `aws_iam_role` has an `inline_policy` whose statement has `Action` `*`
- **THEN** the policy denies it with a message naming the role's resource address
#### Scenario: KMS key policies are not checked
- **WHEN** a planned `aws_kms_key` has a key policy statement with `Action` `kms:*` and `Resource` `*`
- **THEN** the policy reports no denial
#### Scenario: Allow with NotAction is denied
- **WHEN** a planned `aws_iam_role_policy` has a statement with `Effect` `Allow`, `NotAction` `["iam:*"]` and `Resource` `arn:aws:s3:::greeter-bucket`
- **THEN** the policy denies it with a message naming the resource address and `NotAction`
#### Scenario: Allow with NotResource is denied
- **WHEN** a planned `aws_iam_policy` has a statement with `Effect` `Allow`, `Action` `["s3:GetObject"]` and `NotResource` `arn:aws:s3:::greeter-secrets/*`
- **THEN** the policy denies it with a message naming the resource address and `NotResource`
