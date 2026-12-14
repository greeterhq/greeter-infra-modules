# Proposal

## Why

Reviewers of changes to greeter-infra-modules cannot see the monthly cost effect of a Terraform change until after it is deployed. Infracost can post that estimate as a pull request comment, using the repository's existing no-AWS-access CI model (it reads Terraform code only).

## What Changes

- Add `.github/workflows/cost.yml`: one job, `Cost estimate`, runs `infracost/actions/diff` (Infracost v2 action, pinned by SHA and by container image digest) on `pull_request` (`opened`, `synchronize`, `reopened`, `closed`). It compares the PR base (`base/`) with the PR head (`head/`), posts or updates one PR comment, and on close marks the PR merged or closed in the Infracost dashboard.
- The job has `contents: read` and `pull-requests: write` only, and no AWS credentials or `id-token` permission. No other job gains `pull-requests: write`.
- When the `INFRACOST_CLI_AUTHENTICATION_TOKEN` secret is empty (fork or Dependabot pull requests), the job writes a notice and succeeds without running the diff step.
- The token reaches the action only through its `api-key` input, never through a job-level `env:`.
- Extend `policy/workflow.rego` so the workflow policy enforces these rules, and relax the "no secrets" rule so this one token is allowed in the cost job only.
- The `Cost estimate` job is not a required check. This change does not touch branch protection.
- Out of scope: `infracost/actions/setup` (legacy v0.10 action), running Infracost locally or from `bin/check`, and any AWS credentials.

## Capabilities

### New Capabilities
- `cost-estimates`: the Infracost pull request cost comment workflow, its permissions, its behavior without a token, and how the action and token are wired.

### Modified Capabilities
- `module-quality-gates`: the requirement "CI has no AWS access" also denies `INFRACOST_CLI_AUTHENTICATION_TOKEN` anywhere except the `Cost estimate` job.

## Impact

- New file `.github/workflows/cost.yml`.
- `policy/workflow.rego` and new tests in `policy/tests/`.
- Repository secret `INFRACOST_CLI_AUTHENTICATION_TOKEN` must be created by a maintainer (not by this change).
- `bin/trace-check` fails for this change's scenarios until the group 2 tasks land (expected).
- `bin/check-action-pins` must accept the new pin (`# v5.0.2`).
