# cost-estimates Specification

## Purpose
Defines the pull request cost comment: the workflow that runs Infracost on a pull request, the permissions it has, what it does without a token, and how the action and its token are wired. The cost job is not a required check.

## Requirements

### Requirement: Cost workflow comments on pull requests
`.github/workflows/cost.yml` SHALL run on `pull_request` with types `opened`, `synchronize`, `reopened` and `closed`, in one job named `Cost estimate`. The job SHALL check out the PR base SHA to `base/` and the PR head to `head/`, both with `persist-credentials: false` and both skipped when the action is `closed`, then run `infracost/actions/diff` with `base-path: base` and `head-path: head`. Infracost SHALL cost only the projects listed in infracost.yml at the repository root.

#### Scenario: Only the greeter-http example is costed
- **WHEN** Infracost scans a checkout of the repository
- **THEN** it reads infracost.yml at the repository root, which has version "0.3" and exactly one project with path examples/greeter-http and type terraform

#### Scenario: Workflow triggers on pull request events
- **WHEN** `.github/workflows/cost.yml` is parsed
- **THEN** it triggers on `pull_request` with types exactly `opened`, `synchronize`, `reopened` and `closed`, and has exactly one job, named `Cost estimate`

#### Scenario: Base and head are checked out side by side
- **WHEN** the `Cost estimate` job steps are read
- **THEN** one `actions/checkout` step has `ref` `${{ github.event.pull_request.base.sha }}` and `path` `base`, another has `ref` `${{ github.event.pull_request.head.sha }}` and `path` `head`, and both set `persist-credentials: false`

#### Scenario: Checkouts are skipped on close
- **WHEN** the two checkout steps are read
- **THEN** each has `if` `github.event.action != 'closed'`

#### Scenario: Diff compares base and head
- **WHEN** the `Cost estimate` job steps are read
- **THEN** a step uses `infracost/actions/diff` with `base-path` `base` and `head-path` `head`

#### Scenario: Diff still runs when the pull request is closed
- **WHEN** the diff step is read
- **THEN** its `if` does not mention `closed`, so the action posts or updates one PR comment and, on close, marks the PR merged or closed in the Infracost dashboard

### Requirement: Cost job has least privilege
The `Cost estimate` job SHALL have permissions `contents: read` and `pull-requests: write` and no others, and SHALL set `timeout-minutes`. No other job in `.github/workflows/` SHALL have `pull-requests: write`. No workflow SHALL use `pull_request_target`. The job SHALL use no AWS credentials, no `id-token` permission and no `${{ }}` expression in a `run` script.

#### Scenario: Cost job permissions are exact
- **WHEN** the `Cost estimate` job is read
- **THEN** its `permissions` are exactly `contents: read` and `pull-requests: write`

#### Scenario: Other jobs cannot write pull requests
- **WHEN** a job other than `Cost estimate` in any workflow has `pull-requests: write`
- **THEN** the workflow policy denies it, naming the workflow file and the job

#### Scenario: Cost job has no AWS access
- **WHEN** the `Cost estimate` job has `id-token` permission or a step using `aws-actions/configure-aws-credentials`
- **THEN** the workflow policy denies it, naming the workflow file

#### Scenario: Cost job has a timeout
- **WHEN** the `Cost estimate` job is read
- **THEN** it sets `timeout-minutes`, and the workflow policy denies a job without it, naming the workflow file

#### Scenario: Pull request target trigger is denied
- **WHEN** a workflow triggers on `pull_request_target`
- **THEN** the workflow policy denies it, naming the workflow file

#### Scenario: Expressions in run scripts are denied
- **WHEN** a `run` script in the `Cost estimate` job contains `${{ github.event.pull_request.head.ref }}` or any other `${{ }}` expression
- **THEN** the workflow policy denies it, naming the workflow file and the step

### Requirement: Cost job skips without a token
WHEN the `INFRACOST_CLI_AUTHENTICATION_TOKEN` secret is empty, for example on a pull request from a fork or from Dependabot, the `Cost estimate` job SHALL write a notice and succeed without running the diff step.

#### Scenario: Empty token writes a notice and skips the diff
- **WHEN** the `INFRACOST_CLI_AUTHENTICATION_TOKEN` secret is empty on a pull request from a fork or from Dependabot
- **THEN** a step writes a `::notice::` message, the diff step does not run, and the job succeeds

#### Scenario: Diff step is gated on the token check
- **WHEN** the diff step is read
- **THEN** its `if` requires the output of the earlier token-check step to be `'true'`, and that step sets the output from `secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN != ''` in its own step `env`

### Requirement: Infracost action is pinned and token is scoped
The action SHALL be `infracost/actions/diff@57439dfedd082925ec2ea437469312b772518f17 # v5.0.2` with `version: sha256:ee7fa104b8e611ee7950bff2b933b41f9a142f75e1cb72d5f521cc96be3de967` (`ghcr.io/infracost/ci` 2.1.15). The token SHALL reach it only through its `api-key` input from `secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN`, never through a job-level `env:`. `infracost/actions/setup` SHALL NOT be used.

#### Scenario: Action is pinned by SHA and image digest
- **WHEN** the diff step is read
- **THEN** its `uses` is `infracost/actions/diff@57439dfedd082925ec2ea437469312b772518f17 # v5.0.2` and its `with.version` is `sha256:ee7fa104b8e611ee7950bff2b933b41f9a142f75e1cb72d5f521cc96be3de967`

#### Scenario: Token reaches the action through api-key
- **WHEN** the diff step is read
- **THEN** its `with.api-key` is `${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}`

#### Scenario: Token in a job-level env is denied
- **WHEN** a workflow references `secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN` in workflow-level or job-level `env`
- **THEN** the workflow policy denies it, naming the workflow file and the job

#### Scenario: Token in any other place is denied
- **WHEN** `cost.yml` references the token anywhere except the diff step `api-key` and the `Check token` step `env` comparison `!= ''`, for example in another step's `with`
- **THEN** the workflow policy denies it, naming the workflow file and the step

#### Scenario: Bulk secret access is denied
- **WHEN** a workflow uses `secrets: inherit`, `secrets[` or `toJSON(secrets)`
- **THEN** the workflow policy denies it, naming the workflow file

#### Scenario: Legacy setup action is denied
- **WHEN** a workflow step uses `infracost/actions/setup` at any version
- **THEN** the workflow policy denies it, naming the workflow file and the step
