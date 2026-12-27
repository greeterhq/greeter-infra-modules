# Spec Delta

## MODIFIED Requirements

### Requirement: Canary role has least-privilege access
The canary role SHALL trust `lambda.amazonaws.com` only. Its policy SHALL allow `s3:PutObject`, `s3:GetObject` and `s3:GetBucketLocation` on the bucket, `s3:ListAllMyBuckets` on `*`, `cloudwatch:PutMetricData` on `*` only in the namespace `CloudWatchSynthetics`, log writes only to `/aws/lambda/cwsyn-*` in this region and account, and `kms:GenerateDataKey` and `kms:Decrypt` on `kms_key_arn`.

#### Scenario: Only Lambda can assume the role
- **WHEN** the module is planned with default inputs
- **THEN** the role's trust policy has one Allow statement for `sts:AssumeRole` with principal service `lambda.amazonaws.com` and nothing else

#### Scenario: The policy matches the template
- **WHEN** the module is planned with `region` `eu-west-2`, `account_id` `123456789012`, bucket `greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx` and a key ARN
- **THEN** the role policy `canary-permissions`, decoded, has five statements in this order: the three S3 actions on the bucket ARN and `<bucket ARN>/*`; `s3:ListAllMyBuckets` on `*`; `cloudwatch:PutMetricData` on `*` with the condition `StringEquals` `cloudwatch:namespace` `CloudWatchSynthetics`; `logs:CreateLogGroup`, `logs:CreateLogStream` and `logs:PutLogEvents` on `arn:aws:logs:eu-west-2:123456789012:log-group:/aws/lambda/cwsyn-*`; `kms:GenerateDataKey` and `kms:Decrypt` on the key ARN
- **AND** every action and resource is the template's, and the namespace condition is the one intended difference from the template

#### Scenario: The plan passes the IAM policy rule
- **WHEN** the module is planned with default inputs
- **THEN** no action in the policy contains `*`, and exactly two statements have Resource `*`: the first holds only `s3:ListAllMyBuckets`, and the second holds only `cloudwatch:PutMetricData` with the condition `StringEquals` `cloudwatch:namespace` `CloudWatchSynthetics`
