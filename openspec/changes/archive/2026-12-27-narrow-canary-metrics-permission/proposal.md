# Proposal

## Why

The health canary's role allows `cloudwatch:PutMetricData` on `*` with no condition, so the canary could write metrics into any namespace in the account, including namespaces that alarms read. AWS's documented canary role limits this action to the `CloudWatchSynthetics` namespace: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Synthetics_Canaries_CanaryPermissions.html

## What Changes

- `modules/observability`: split the canary policy statement that holds `s3:ListAllMyBuckets` and `cloudwatch:PutMetricData` into two. `s3:ListAllMyBuckets` stays on `*`. `cloudwatch:PutMetricData` stays on `*` (the action supports no resource types) with the condition `StringEquals` `cloudwatch:namespace` `CloudWatchSynthetics`. The policy then has five statements. The namespace is a fixed value, not an input. No module input or output changes.
- `policy/iam.rego`: remove `cloudwatch:PutMetricData` from the Resource `*` allowlist. Allow it on `*` only when the statement has a `StringEquals` condition on `cloudwatch:namespace` with a non-empty string or a non-empty list of non-empty strings. Any other operator or key does not count. The rule does not fix the namespace, because other modules may write to their own.
- `.kiro/steering/terraform.md`: correct the sentence about the allowlist.

Out of scope: any change in AWS (nothing changes until greeter-http moves to the next module release, a separate change that also updates greeter-http's own copy of the allowlist), `docs/inventory`, anything under `openspec/changes/archive`, commits, a release.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability-module`: MODIFIED "Canary role has least-privilege access" (five statements, namespace condition on the metric write).
- `module-quality-gates`: MODIFIED "IAM identity policies have no wildcards" (`cloudwatch:PutMetricData` leaves the allowlist and is allowed on `*` only under a namespace condition).

## Impact

- `modules/observability/main.tf` (the `aws_iam_role_policy.canary` document) and its test `modules/observability/tests/canary-role-has-least-privilege-access.tftest.hcl`.
- `policy/iam.rego` and `policy/tests/iam-identity-policies-have-no-wildcards_test.rego`.
- `.kiro/steering/terraform.md`.
- `examples/observability` and `examples/greeter-http` use the module, so `bin/check` runs the new rule on their plans.
- Any other module or consumer that grants `cloudwatch:PutMetricData` on `*` without the condition now fails the IAM policy rule. In this repository only `modules/observability` does.
