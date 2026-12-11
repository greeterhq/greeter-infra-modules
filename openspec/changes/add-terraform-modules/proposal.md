# Proposal

## Why

greeter-http's KMS key and DynamoDB table exist today only as CloudFormation resources in the greeter-http-dev and greeter-http-prod stacks (docs/inventory/: the SAM template, and each stack's processed template and resource list). Card 7 will adopt them into Terraform with import blocks. That needs modules whose inputs reproduce each live resource with a zero-change plan, and a CI gate that blocks hard-coded accounts, wide IAM, unencrypted tables and AWS credentials in CI before any module is used.

## What Changes

- Add `bin/check`, a single Ruby entry point that runs every quality gate in a fixed order and names the failing step, plus `.github/workflows/ci.yml` with a "Quality gates" job (runs `bin/check`) and an "OpenSpec" job (runs `openspec validate --all --strict`).
- Add conftest policies under `policy/`: no account IDs or region names in `modules/**/*.tf`; no `"*"` IAM actions and no `Resource "*"` outside a fixed allowlist; DynamoDB tables must have PITR and SSE; CI workflows must have no AWS access.
- Harden the workflow: actions pinned by SHA with exact tag comments, `contents: read`, `persist-credentials: false`, and a `.github/dependabot.yml` for terraform and github-actions.
- Add `bin/repo-trace` (writes `tmp/repo-trace.json` in the `greeterhq.repo-trace.v1` shape) and `bin/trace-check` (fails on any OpenSpec scenario without a passed result). CI uploads the trace on push to main.
- Add module `modules/kms-key`: rotation always on, a three-statement key policy matching `EncryptionKey`, required `region` and `account_id`.
- Add module `modules/dynamodb-counter`: PK/SK string keys, on-demand billing, TTL on `expires_at`, PITR and SSE always on, deletion protection on by default.
- Add offline example root modules `examples/kms-key` and `examples/dynamodb-counter` that plan with dummy credentials.

## Capabilities

### New Capabilities

- `module-quality-gates`: the checks every change to this repo must pass, how CI runs them without AWS access, and how test results are traced back to OpenSpec scenarios.
- `kms-key-module`: the customer-managed KMS key module and the guarantees its key policy and rotation give callers.
- `dynamodb-counter-module`: the counter-table module, its key schema, inputs, outputs and the protections no caller can turn off.

### Modified Capabilities

None. `openspec/specs/` is empty.

## Impact

- New files: `.github/workflows/ci.yml`, `.github/dependabot.yml`, `.tflint.hcl`, `bin/check`, `bin/repo-trace`, `bin/trace-check`, `policy/*.rego`, `policy/tests/*_test.rego`, `modules/kms-key/`, `modules/dynamodb-counter/`, `examples/kms-key/`, `examples/dynamodb-counter/`, `tests/scripts/`, `tests/fixtures/`, `tests/test_helper.rb`.
- Existing `bin/check-action-pins` is reused unchanged.
- CI tools pinned: Terraform 1.17.3, tflint 0.66.0 with tflint-ruleset-aws 0.50.0, conftest 0.71.1, terraform-docs 0.25.1, checkov 3.4.14, Ruby 3.3.14, @fission-ai/openspec 1.14.1.
- No AWS account is touched. No live resource changes in this card; import happens in Card 7.
