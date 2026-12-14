# Proposal

## Why

greeter-http's SLO report role (`greeter-http-slo-report`) was created by hand with the AWS CLI, and Card 7 must adopt it with an `import` block that plans zero changes. No module in this repository can express a role that GitHub Actions assumes through OIDC, so the role cannot be imported yet.

## What Changes

- Add `modules/github-oidc-role`: one IAM role whose trust policy lets GitHub Actions assume it through the account's existing OIDC provider (passed in as `oidc_provider_arn`; the module never creates the provider), plus one inline policy built from a `policy_json` input.
- Add `examples/github-oidc-role`: reproduces the live `greeter-http-slo-report` role (subject `repo:greeterhq@343557488/greeter-http@1411751625:ref:refs/heads/main`, one statement `cloudwatch:GetMetricData` on `*`) and plans offline like the other examples.
- Add terraform tests under `modules/github-oidc-role/tests`, one run per scenario.
- Tighten the IAM policy rule in `module-quality-gates` (`policy/iam.rego`) so it also denies any `Allow` statement that uses `NotAction` or `NotResource`, with two rego tests. The Resource `*` allowlist is unchanged: `cloudwatch:GetMetricData` is already in it.

## Capabilities

### New Capabilities
- `github-oidc-role-module`: the `github-oidc-role` Terraform module. It covers the trust policy (OIDC provider, `StringEquals` on `aud` and `sub`), the `subjects` validation, the inline permissions policy, the role identity and session inputs, and the outputs.

### Modified Capabilities
- `module-quality-gates`: the requirement "IAM identity policies have no wildcards" also denies `Allow` statements that use `NotAction` or `NotResource`.

## Impact

- New directories `modules/github-oidc-role/` and `examples/github-oidc-role/`. `bin/check` picks both up by glob.
- The example holds the real account ID `757721680185` (in the OIDC provider ARN). Module code and tests hold none; tests use `123456789012`.
- Card 7 can import `greeter-http-slo-report` and its inline policy without changes (see design.md for the field-by-field comparison).
- `policy/iam.rego` and `policy/tests/iam-identity-policies-have-no-wildcards_test.rego` change. A plan of any existing example or module that uses `NotAction` or `NotResource` in an identity policy would start to fail `bin/check`; none of the current examples is expected to.
- No change to CI, dependabot (`/modules/*` already matches) or existing modules.
