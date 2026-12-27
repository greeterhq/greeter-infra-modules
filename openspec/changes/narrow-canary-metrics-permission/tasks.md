# Tasks

## 1. Failing tests

Editing files under `tests/` needs your approval (the test-edit guard blocks it). Do not edit a test to make it pass; if one looks wrong, stop and say so.

- [x] 1.1 In `modules/observability/tests/canary-role-has-least-privilege-access.tftest.hcl`, change the runs `the_policy_matches_the_template` (five statements in order, the third with the `StringEquals` `cloudwatch:namespace` `CloudWatchSynthetics` condition) and `the_plan_passes_the_iam_policy_rule` (no `*` in any action; Resource `*` statements are exactly `[["s3:ListAllMyBuckets"], ["cloudwatch:PutMetricData"]]`, and the second has the condition). Leave `only_lambda_can_assume_the_role` unchanged. Verify `terraform test` in `modules/observability` fails on exactly those two runs because the policy has four statements, and that `only_lambda_can_assume_the_role` and every other file still pass.
- [x] 1.2 In `policy/tests/iam-identity-policies-have-no-wildcards_test.rego`, remove `cloudwatch:PutMetricData` from `allowlisted_actions`, and add `test_metric_write_limited_to_a_namespace_passes` (a string namespace, and a list of two namespaces) and `test_metric_write_without_a_namespace_limit_is_denied` (seven cases, each its own input and resource address: no `Condition`, `StringLike`, `StringEqualsIfExists`, `StringEquals` on another key, `StringEquals` on `cloudwatch:namespace` with `[]`, with `""`, and with `["CloudWatchSynthetics", ""]`; each asserts a denial naming its address and `cloudwatch:PutMetricData`). Verify `conftest verify --policy policy` fails only on the denied test, because no denial exists, not with a syntax error; the limited-to-a-namespace test and the edited allowlist test pass from the start.

## 2. Implementation

- [ ] 2.1 In `modules/observability/main.tf`, split the second statement of `aws_iam_role_policy.canary` into `s3:ListAllMyBuckets` on `"*"` and `cloudwatch:PutMetricData` on `"*"` with `Condition = { StringEquals = { "cloudwatch:namespace" = "CloudWatchSynthetics" } }`, in the same place, each `Action` a one-element list, with no new input or output. Verify the two runs from 1.1 pass and `terraform fmt -check` reports no change.
- [ ] 2.2 In `policy/iam.rego`, remove `cloudwatch:PutMetricData` from `resource_star_allowlist`, make the existing Resource `*` deny skip it, and add the deny for a `PutMetricData` statement on `*` without a `StringEquals` `cloudwatch:namespace` condition holding a non-empty string or a non-empty list of non-empty strings, with a message naming the resource address and the action. Update the header comment. Verify `conftest verify --policy policy` passes every test in the file, including those from 1.2.
- [ ] 2.3 In `.kiro/steering/terraform.md`, change the IAM bullet so `cloudwatch:PutMetricData` on `"*"` is described as needing a `StringEquals` condition on `cloudwatch:namespace`, and the allowlist covers the other actions. Verify with `grep -n "PutMetricData" .kiro/steering/terraform.md` and a read of the bullet.

## 3. Verification

- [ ] 3.1 Run `bin/check`. Verify it exits 0, including `conftest test` on the plans of `examples/observability` and `examples/greeter-http`, `terraform-docs --output-check` (no input or output changed) and `bin/trace-check` for every scenario in this change's two delta specs.
- [ ] 3.2 Run `checkov -d modules/observability --framework terraform --compact` and compare with the earlier design's result (25 passed, 0 failed, 1 skipped). Verify no new failure; if one appears, show it with a reason before writing any skip, and list any skip in design.md.
- [ ] 3.3 Run `openspec validate --all --strict`. Verify it exits 0, with no requirement text over 500 characters.
