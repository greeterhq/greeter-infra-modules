# Spec Delta

## MODIFIED Requirements

### Requirement: IAM identity policies have no wildcards
A conftest policy over `terraform show -json` plans SHALL deny any `aws_iam_policy`, `aws_iam_role_policy` or `aws_iam_role` inline policy whose statement has `*` in an `Action`, or has `Resource` `*` unless every action is allowlisted (see scenarios) or is `cloudwatch:PutMetricData` limited by `StringEquals` on `cloudwatch:namespace`. It SHALL also deny any Allow statement with `NotAction` or `NotResource`. The message SHALL name the resource address. KMS key policies SHALL NOT be checked.
#### Scenario: Wildcard action is denied
- **WHEN** a planned `aws_iam_policy` has a statement with `Action` `s3:*`, or with `Action` `["kms:Describe*"]`
- **THEN** the policy denies it with a message naming the resource address
#### Scenario: Resource star with a non-allowlisted action is denied
- **WHEN** a planned `aws_iam_role_policy` has a statement with `Resource` `*` and `Action` `["xray:PutTraceSegments", "dynamodb:GetItem"]`
- **THEN** the policy denies it with a message naming the resource address
#### Scenario: Resource star with only allowlisted actions passes
- **WHEN** a planned policy statement has `Resource` `*` and only actions from `xray:PutTraceSegments`, `xray:PutSpans`, `xray:PutSpansForIndexing`, `cloudwatch:GetMetricData` and `s3:ListAllMyBuckets`
- **THEN** the policy reports no denial
#### Scenario: Metric write limited to a namespace passes
- **WHEN** a planned `aws_iam_role_policy` has a statement with `Resource` `*` and `Action` `cloudwatch:PutMetricData`, and a `Condition` of `StringEquals` on `cloudwatch:namespace` whose value is `CloudWatchSynthetics`, or is the list `["CloudWatchSynthetics", "greeterHQ/greeter-http"]`
- **THEN** the policy reports no denial
#### Scenario: Metric write without a namespace limit is denied
- **WHEN** a planned `aws_iam_role_policy` has a statement with `Resource` `*` and `Action` `cloudwatch:PutMetricData`, and in each of seven separate cases its `Condition` is missing, is `StringLike` on `cloudwatch:namespace`, is `StringEqualsIfExists` on `cloudwatch:namespace`, is `StringEquals` on a key other than `cloudwatch:namespace`, or is `StringEquals` on `cloudwatch:namespace` with an empty list, with an empty string, or with the list `["CloudWatchSynthetics", ""]`
- **THEN** the policy denies each case with a message naming the resource address and `cloudwatch:PutMetricData`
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
