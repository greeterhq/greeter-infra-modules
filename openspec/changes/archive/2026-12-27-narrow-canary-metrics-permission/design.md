# Design

## Context

See proposal.md for motivation.

- `modules/observability/main.tf`, `aws_iam_role_policy.canary` (policy name `canary-permissions`), has four statements. The second holds `s3:ListAllMyBuckets` and `cloudwatch:PutMetricData` on `*` with no condition, as in `docs/inventory/greeter-http.template.yaml`.
- `policy/iam.rego` (package `plan_iam`) denies `*` in an action, and Resource `*` with any action outside `resource_star_allowlist`. `cloudwatch:PutMetricData` is in that list with five other actions.
- `examples/observability` and `examples/greeter-http` instantiate the module, and `bin/check` runs `conftest test` on their plans, so the new rule runs on the real canary policy.
- AWS's canary permissions page shows `cloudwatch:PutMetricData` on `*` with `Condition` `StringEquals` `cloudwatch:namespace` `CloudWatchSynthetics` in a statement of its own (checked against the page named in proposal.md).
- No AWS resource changes from this repository alone. See "Rollout".

## Goals / Non-Goals

**Goals:**
- The canary role can write metrics only into `CloudWatchSynthetics`.
- The IAM policy rule makes an unconditioned `cloudwatch:PutMetricData` on `*` a failure for every module and every example, not only this one.

**Non-Goals:**
- A module input for the namespace.
- Fixing a namespace in the rule. Other modules may write to their own namespace.
- Narrowing the other `*` actions, or the policy rule's handling of `Effect`.
- Editing `docs/inventory` or anything under `openspec/changes/archive`.
- Moving greeter-http to the new module release, and changing greeter-http's own copy of the allowlist (see "Rollout").

## Decisions

### D1. Two statements, same place

The statement with both actions is replaced, in the same position, by two statements:

| # | Action | Resource | Condition |
|---|---|---|---|
| 1 | `s3:PutObject`, `s3:GetObject`, `s3:GetBucketLocation` | bucket ARN and `<bucket ARN>/*` | none |
| 2 | `s3:ListAllMyBuckets` | `*` | none |
| 3 | `cloudwatch:PutMetricData` | `*` | `StringEquals` `cloudwatch:namespace` `CloudWatchSynthetics` |
| 4 | `logs:CreateLogGroup`, `logs:CreateLogStream`, `logs:PutLogEvents` | log group ARN | none |
| 5 | `kms:GenerateDataKey`, `kms:Decrypt` | `kms_key_arn` | none |

`Resource` stays `*` for statement 3 because `PutMetricData` supports no resource types; the condition is the only available limit. `CloudWatchSynthetics` is a literal in the document, not an input: it is the namespace Synthetics itself writes, and the success alarm already reads it. Statement 2 stays separate so the condition cannot be read as applying to `s3:ListAllMyBuckets`, which has no `cloudwatch:namespace` key and would stop working if it shared the statement. In the document, `Action` is a list in every statement, including the two with one action, as in the rest of the policy.

Alternative: a `canary_metric_namespace` input. Rejected: the namespace is set by AWS, and an input would let a caller widen the role again.

### D2. Policy rule

Changes in `policy/iam.rego`:

- `cloudwatch:PutMetricData` leaves `resource_star_allowlist`. The other five actions stay.
- A statement is namespace-limited when `Condition.StringEquals["cloudwatch:namespace"]` is a non-empty string, or a non-empty list whose members are all non-empty strings. The rule reads only `StringEquals`. `StringLike`, `StringEqualsIfExists`, `ForAllValues:StringEquals` and every other operator do not count, and neither does `StringEquals` on another key. A `Condition` that is missing, or not an object, is not limited, so the rule fails closed.
- The existing Resource `*` deny skips `cloudwatch:PutMetricData` (it is no longer allowlisted, and would deny a limited statement). A new deny covers Resource `*` with `cloudwatch:PutMetricData` when the statement is not namespace-limited. Its message names the resource address and the action, and says a `StringEquals` condition on `cloudwatch:namespace` is required.
- The rule does not compare the value with `CloudWatchSynthetics`.

Accepted limits of the rule: the condition applies to the whole statement, so a statement that holds `PutMetricData` with other allowlisted actions and a namespace condition passes, even though the condition would stop those other actions from working. The module does not do this (D1). No stricter rule is added, because such a statement grants less than it lists, never more. The condition key is matched exactly as `cloudwatch:namespace`; IAM treats keys case-insensitively, so a differently cased key is denied, which is the safe side.

Alternative: keep `PutMetricData` on the allowlist and add a separate "needs condition" rule. Rejected: the allowlist would then say the action is allowed without a condition.

### D3. Steering

`.kiro/steering/terraform.md` says `Resource "*"` is for actions that support no resource types, "the allowlist in `policy/iam.rego`". It does not list actions, but after this change the sentence is incomplete: `PutMetricData` supports no resource types yet is not on the allowlist. The sentence is edited to say that, and that `cloudwatch:PutMetricData` on `"*"` needs a `StringEquals` condition on `cloudwatch:namespace`.

### D4. Test plan

One test per scenario, named after the scenario slug with underscores. All terraform runs use `mock_provider "aws" {}` (the file also has the `archive` mock it already has) and `command = plan`.

`modules/observability/tests/canary-role-has-least-privilege-access.tftest.hcl`:

| Run | Change | Before the implementation |
|---|---|---|
| `only_lambda_can_assume_the_role` | none | passes |
| `the_policy_matches_the_template` | expects the five statements in order; statement 3 carries the condition | fails: the policy has four statements |
| `the_plan_passes_the_iam_policy_rule` | still no `*` in any action; Resource `*` statements are exactly two, `[["s3:ListAllMyBuckets"], ["cloudwatch:PutMetricData"]]`, and the second has the condition | fails: one statement with Resource `*` holds both actions |

`policy/tests/iam-identity-policies-have-no-wildcards_test.rego`:

| Test | Change | Before the implementation |
|---|---|---|
| `test_resource_star_with_only_allowlisted_actions_passes` | `cloudwatch:PutMetricData` removed from `allowlisted_actions` | passes (the old rule still allows the remaining actions) |
| `test_metric_write_limited_to_a_namespace_passes` | new: the module's statement with a string namespace, and a statement with a list of two namespaces | passes (the old rule allows the action). It has no red state; it guards against the new rule denying too much |
| `test_metric_write_without_a_namespace_limit_is_denied` | new: seven cases (no `Condition`, `StringLike`, `StringEqualsIfExists`, `StringEquals` on another key, `StringEquals` on `cloudwatch:namespace` with `[]`, with `""`, and with `["CloudWatchSynthetics", ""]`) | fails: the old rule denies none of them |

The denied test plans each of the seven cases as its own input with its own resource address, and asserts a denial naming that address and `cloudwatch:PutMetricData`, so a denial for one case cannot satisfy another. Every other test in the file stays unchanged and passes throughout.

Test files under `tests/` directories are changed first (tasks 1.1 and 1.2), and the guard hook blocks those edits until you open it.

## Security review

Walked through `.kiro/steering/security-review.md`. Its handler and Wave 1 items (OWASP API Top 10, input reflection, traffic to a deployed stage, tokens, telemetry, pinned actions, event payloads) do not apply: this change touches no handler, workflow, token or telemetry.

| Checklist item | Finding |
|---|---|
| IAM: any `*` in Action? | None. The new statement has one literal action. |
| IAM: any Resource `*` outside the allowlist? | One: `cloudwatch:PutMetricData` on `*`. It supports no resource types, and it is no longer allowlisted. It is allowed only under the namespace condition (D2). `s3:ListAllMyBuckets` on `*` stays on the allowlist. |
| IAM scope | Narrowed. Before: the canary could write any namespace in the account, including ones alarms read, so a compromised canary script could suppress or fake another alarm's metric. After: `CloudWatchSynthetics` only. This does not stop the canary writing fake `CloudWatchSynthetics` data under another canary's name; `PutMetricData` conditions cannot limit dimensions. |
| Trust policy | Unchanged: `lambda.amazonaws.com` only, no condition added or removed. |
| Can an input turn off encryption, PITR, key rotation, tracing or log encryption? | No input added or changed. |
| Account ID, region or physical name hard-coded in `modules/`? | No. `CloudWatchSynthetics` is neither. The test files keep their literals under `tests/`. |
| Does any workflow gain AWS credentials, `id-token: write` or a secret on a pull request? | No workflow changes. |
| Checkov skips | None expected. The earlier module design records CKV_AWS_290 and CKV_AWS_355 as passing on this policy. If checkov reports anything new on the split policy, it is shown to you with a reason before any skip is written, and a skip is listed here. |

## Risks / Trade-offs

- [The condition is wrong or does not match what Synthetics writes, so the canary cannot publish `SuccessPercent`] → `CanarySuccessAlarm` reads `CloudWatchSynthetics` `SuccessPercent` with period 300, one evaluation period and missing data `breaching`. With no datapoints it goes to ALARM and notifies the paging topic on the next 5-minute period, so the failure is loud, not silent. The namespace is the one AWS documents, and the test asserts it. Rollback: point greeter-http back at module release `v0.1.0` and apply; the role policy returns to the unconditioned statement.
- [The statement split makes the first plan after adoption show one in-place update of the role policy] → Expected. Only the document changes, not the role.
- [Other consumers of `plan_iam` that grant `PutMetricData` on `*` without the condition now fail] → Intended. In this repository only `modules/observability` grants it.
- [The rule accepts any non-empty namespace, so a policy with `StringEquals` `cloudwatch:namespace` `AWS/EC2` passes] → Accepted. The rule requires a limit, not a particular namespace (D2).
- [The mixed-action statement passes the rule] → See D2.

## Rollout

Nothing changes in AWS until greeter-http moves to the next module release. That is a separate change in greeter-http. greeter-http has its own copy of the allowlist, and that change also updates it. This change is complete when the module, the policy, the steering file and the tests in this repository are done and `bin/check` passes; it adds no commit, release or greeter-http work.
