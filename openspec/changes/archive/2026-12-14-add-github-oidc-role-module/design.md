# Design

## Context

See proposal.md for motivation. The role to reproduce is `greeter-http-slo-report`, captured in `docs/inventory/slo-report-role.json`, `slo-report-role-attached.json` and `slo-report-role-policy-greeter-http-slo-report.json`. The greeter-http repo holds the same role as `infra/slo-report-trust-policy.json` and `infra/slo-report-policy.json`.

The two sources agree. The trust policy is identical (same principal, `Action`, `aud` and the same immutable `sub`). The permissions policy is identical in content (`Sid` `ReadSloMetrics`, `Allow`, `["cloudwatch:GetMetricData"]`, Resource `*`); only the JSON formatting differs. Nothing is overridden in favour of `docs/inventory`.

Repository rules that shape the module (`.kiro/steering/terraform.md`): every account-specific value and physical name is an input, modules use no data sources and hold no account or region literal, each variable has a type, a description and validation where it has a format, and policies are built with `jsonencode()`.

## Goals / Non-Goals

**Goals:**
- A module whose planned role and inline policy equal the live ones field for field, so the Card 7 `import` blocks plan zero changes.
- No input can widen the trust policy beyond `StringEquals` on `aud` and `sub`.

**Non-Goals:**
- Creating the OIDC provider (the account already has it).
- Managed-policy attachment. The live role has none (`AttachedPolicies` is empty), so there is no input for it.
- Trust for GitHub environments, other `aud` values or Enterprise hosts.
- Writing the Card 7 import blocks.

## Decisions

**Resources.** `aws_iam_role.this` (name `role_name`) and `aws_iam_role_policy.this` (name `policy_name`, `role = aws_iam_role.this.id`). Import ids for Card 7: the role name, and `<role_name>:<policy_name>`.
- Alternative: the role's `inline_policy` block. Rejected: the provider deprecates it, and a separate `aws_iam_role_policy` is also what `policy/iam.rego` checks.
- Alternative: an `aws_iam_policy` plus an attachment. Rejected: the live role holds an inline policy, so this would plan a create and an attach.

**Trust policy.** Built with `jsonencode()` in a local: `Version`, one statement with no `Sid`, `Principal.Federated = var.oidc_provider_arn`, `Action = "sts:AssumeRoleWithWebIdentity"`, `Condition.StringEquals` with the two keys. The live statement has no `Sid`, so none is set.

**`sub` is a string for one subject, a sorted list for several.** One subject is rendered as that string; several are rendered as `sort(var.subjects)`, so the list order does not depend on input order. The live value is a string. A conditional returning a string in one branch and a list in the other fails Terraform's type unification, so the local decodes `jsonencode(var.subjects[0])` or `jsonencode(sort(var.subjects))` chosen by `length(var.subjects) == 1`. This keeps the one-subject document byte-for-byte what IAM returned and avoids relying on the provider's policy-equivalence logic.

**Validation.** `subjects` has four blocks (non-empty, every item `startswith "repo:"`, no item `strcontains "*"`, no item `strcontains "${"`) so each failure has its own message. `oidc_provider_arn` must match `^arn:aws[a-z-]*:iam::[0-9]{12}:oidc-provider/token\.actions\.githubusercontent\.com$`, which also pins the host used in the condition keys. `role_name` matches `^[A-Za-z0-9+=,.@_-]{1,64}$`. `max_session_duration` is 3600 to 43200. `permissions_boundary_arn` is null or `^arn:aws[a-z-]*:iam::[0-9]{12}:policy/.+$`. `policy_json` must satisfy `can(jsondecode(...))` and have no `Allow` statement with `NotAction`. None of these regexes holds a 12-digit literal, so `policy/hcl_literals.rego` passes.

**Extra inputs to reproduce the live role exactly:** `path` (default `/`), `description` (default `null`), `tags` (default `{}`), `max_session_duration` (default 3600) and `permissions_boundary_arn` (default `null`). The live role has `Path /`, `Description null`, `Tags null`, 3600 and no boundary, so every default matches and the example passes only the required inputs.

**Tests.** `modules/github-oidc-role/tests/<requirement-slug>.tftest.hcl`, one run per scenario, `mock_provider "aws" {}` at the top, `command = plan`, account `123456789012`. The output scenarios use `override_resource` with `override_during = plan` to give `arn` a value, as `dynamodb-counter` does. The "wildcard policy fails `bin/check`" behaviour is already specified and tested by the `module-quality-gates` scenarios "Wildcard action is denied" and "Resource star with a non-allowlisted action is denied"; this change adds no duplicate scenario.

**Allowlist and shared rule.** `policy/iam.rego` already lists `cloudwatch:GetMetricData` in `resource_star_allowlist`, and `policy/tests/iam-identity-policies-have-no-wildcards_test.rego` already passes it, so the allowlist is not changed. The change does modify `module-quality-gates`, for a different reason: the requirement "IAM identity policies have no wildcards" gains a sentence denying `Allow` with `NotAction` or `NotResource`, and two scenarios (see Security considerations, finding 2). The existing scenarios of that requirement are kept as they are.

**Example.** `examples/github-oidc-role` copies `providers.tf` and `versions.tf` from `examples/kms-key` (dummy credentials, four skip flags) and calls the module with the live values. It holds the real account `757721680185` and is the only place that does. `policy_json` is `jsonencode({ Version, Statement = [{ Sid = "ReadSloMetrics", Effect = "Allow", Action = ["cloudwatch:GetMetricData"], Resource = "*" }] })`.

### Comparison with the live role

Module values are for the example's inputs; "Source" is the file in `docs/inventory/`.

| Value | Module (example inputs) | Live (`docs/inventory`) | Source | Match |
|---|---|---|---|---|
| Role name | `role_name` = `greeter-http-slo-report` | `greeter-http-slo-report` | `slo-report-role.json` `RoleName` | yes |
| Path | `path` default `/` | `/` | `slo-report-role.json` `Path` | yes |
| Description | `description` default `null` | `null` | `slo-report-role.json` `Description` | yes |
| Max session duration | `max_session_duration` default `3600` | `3600` | `slo-report-role.json` `MaxSessionDuration` | yes |
| Permissions boundary | `permissions_boundary_arn` default `null` | `null` | `slo-report-role.json` `PermissionsBoundary` | yes |
| Tags | `tags` default `{}` (none set) | `null` | `slo-report-role.json` `Tags` | yes; the provider treats an empty map and no tags alike |
| Trust: `Version` | `2012-10-17` | `2012-10-17` | `slo-report-role.json` | yes |
| Trust: statement count and `Sid` | one statement, no `Sid` | one statement, no `Sid` | `slo-report-role.json` | yes |
| Trust: `Effect` and `Action` | `Allow`, `sts:AssumeRoleWithWebIdentity` | same | `slo-report-role.json` | yes |
| Trust: `Principal` | `Federated` = `oidc_provider_arn` = `arn:aws:iam::757721680185:oidc-provider/token.actions.githubusercontent.com` | same | `slo-report-role.json` | yes |
| Trust: `Condition` | `StringEquals` only; `aud` = `sts.amazonaws.com`; `sub` = `repo:greeterhq@343557488/greeter-http@1411751625:ref:refs/heads/main` as a string | same | `slo-report-role.json` | yes |
| Policy form | one inline `aws_iam_role_policy`, no attachment | inline policy; `AttachedPolicies` is `[]` | `slo-report-role-attached.json` | yes |
| Policy name | `policy_name` = `greeter-http-slo-report` | `greeter-http-slo-report` | `slo-report-role-policy-greeter-http-slo-report.json` `PolicyName` | yes |
| Policy document | `Version` `2012-10-17`; one statement `Sid` `ReadSloMetrics`, `Allow`, `["cloudwatch:GetMetricData"]`, `Resource` `*` | same | `slo-report-role-policy-greeter-http-slo-report.json` | yes |

Not covered by the inventory files, so not verified here: tags on the inline policy (IAM inline policies have none), `force_detach_policies` (provider-only, default false) and the role's `unique_id` and creation date (computed).

## Security considerations

- **Trust policy.** One `StringEquals` operator, with `aud` fixed to `sts.amazonaws.com` and `sub` taken only from `subjects`. `StringLike` is never emitted and no input adds a condition. `subjects` rejects an empty list, a missing `repo:` prefix and any `*`, so a wildcard subject cannot be passed.
- **Residual trust risk.** A branch-level subject (`...:ref:refs/heads/main`) lets any workflow on that branch with `id-token: write` assume the role. Branch protection on `main` guards that, as `greeter-http/infra/slo-report-role.md` records. The module cannot narrow it further.
- **Permissions.** `policy_json` is checked on the plan by `policy/iam.rego`: no `*` in `Action`; Resource `*` only for allowlisted actions. `cloudwatch:GetMetricData` supports no resource-level permission and is allowlisted. A `policy_json` unknown at plan time cannot be checked (a limit of the rule, not of this module).
- **No weakening inputs.** No input switches off the trust constraints, adds a managed policy or changes `aud`.
- **Hard-coded values.** The module holds no account ID, region or physical name. The real account ID appears only in `examples/github-oidc-role`.
- **Finding 1 (medium): policy variables in `subjects`.** IAM substitutes policy variables (`${...}`) in condition values, so a subject containing `${` could make the `sub` condition match more than the named repository even though the operator is `StringEquals` and `*` is rejected. Fix: the `subjects` validation also rejects any subject containing `${`, with an error naming the problem. Tasks 1.6 and 2.6.
- **Finding 2 (high): `NotAction` and `NotResource` in identity policies.** `policy/iam.rego` reads only `Action` and `Resource`, so an `Allow` statement with `NotAction` (everything except the listed actions) passes the IAM rule and `bin/check`; `NotResource` has the same effect on resources. Fixed in two places, both in this change: (a) the module validates `policy_json` and rejects any `Allow` statement with `NotAction`, with an error naming the problem (tasks 1.7 and 2.7); (b) the shared rule is tightened, so `policy/iam.rego` denies any `Allow` statement with `NotAction` or `NotResource` for every module (a MODIFIED `module-quality-gates` requirement; tasks 1.9 and 2.8). The module validation gives an early error at `terraform test`/`plan`; the shared rule covers every module and also catches `NotResource`.
- **Finding 3 (low, accepted): breadth of valid subjects.** Any `repo:` subject without `*` or `${` is accepted, including branch-level and `:pull_request` subjects. The module cannot judge which workflows should hold the role; the caller picks the subject, and the example uses the exact branch subject.
- **Finding 4 (low, accepted): session length.** `max_session_duration` allows up to 43200 seconds because IAM does. The default and the live value are 3600.
- **Finding 5 (low, accepted): `policy_json` unknown at plan time.** The IAM rule cannot read a policy document that is unknown at plan time. The module cannot prevent that; the example's `policy_json` is known at plan time.
- **Finding 6 (info, accepted): `.talismanrc`.** The example holds the real account ID `757721680185`, as `docs/inventory` already does. If talisman flags it on commit, the decision to add an exception is yours; this change does not edit `.talismanrc`.
- **Checkov skips.** None are planned. A skip is added only if `checkov -d modules` reports that check against this module; it is then written inline as `#checkov:skip=CKV_AWS_NNN:reason` and listed here with its reason. Skips: none so far.

## Risks / Trade-offs

- [Empty `tags` map vs the live `Tags null`] → The AWS provider treats both as no tags, so no diff is expected; the Card 7 plan confirms it.
- [`sub` rendered as a string for one subject] → Covered by the "One subject is rendered as a string" and "Several subjects are rendered as a list" scenarios; if a later role needs a one-element list, it needs a new input.
- [`oidc_provider_arn` validation pins `token.actions.githubusercontent.com`] → GitHub Enterprise Server hosts are rejected until a requirement says otherwise.
- [Mock-provider plans cannot prove a zero-change import] → The real check is Card 7's `terraform plan` against the account; this change proves the values match the inventory by test and by the table above.
