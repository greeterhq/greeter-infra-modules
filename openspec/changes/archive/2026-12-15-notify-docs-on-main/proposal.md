# Proposal

## Why

greeter-docs refreshes its pages for a repository when it receives a `docs-refresh` dispatch. greeter-http already sends one from its `notify-docs` job. greeter-infra-modules sends nothing, so its page in greeter-docs goes stale.

## What Changes

- Add a `Notify docs` job to `.github/workflows/ci.yml`. After `Quality gates` and `OpenSpec` pass on a push to `main` or a scheduled run, it mints a GitHub App token for `greeter-docs` and sends a `docs-refresh` repository dispatch with `client_payload[repo]=greeter-infra-modules`. It mirrors greeter-http's `notify-docs` job.
- Add a weekly `schedule` trigger to `ci.yml` so a dispatch is sent even when no commit lands.
- Upload the `repo-trace` artifact on scheduled runs too. greeter-docs' `bin/fetch-sources` downloads the artifact of the newer of the latest successful push and schedule runs on main, so a scheduled run without it breaks the docs build.
- Add a conftest rule to `policy/workflow.rego` that keeps `DISPATCH_APP_PRIVATE_KEY` inside the `Notify docs` job of `ci.yml` and keeps pull requests from reaching that job.

Out of scope: creating or changing the repository secret `DISPATCH_APP_PRIVATE_KEY`, the variable `DISPATCH_APP_CLIENT_ID`, or the GitHub App settings. The owner does these.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `module-quality-gates`: three ADDED requirements (the `Notify docs` job, the weekly schedule, the secret-scoping policy) and one MODIFIED requirement, "Test results are traced to OpenSpec scenarios", so that a scheduled run also uploads the `repo-trace` artifact.

## Impact

- `.github/workflows/ci.yml`: new trigger and new job.
- `policy/workflow.rego`: new deny rules.
- `policy/tests/`: new rego tests. `tests/scripts/`: new minitest file for the `ci.yml` scenarios.
- Needs `DISPATCH_APP_PRIVATE_KEY` and `DISPATCH_APP_CLIENT_ID` to exist in this repository before the first dispatch succeeds. Until they exist, the `Notify docs` job fails on main.
