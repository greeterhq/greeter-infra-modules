## ADDED Requirements

### Requirement: Notify docs job sends docs-refresh
`ci.yml` SHALL have a job named `Notify docs` that needs the `Quality gates` and `OpenSpec` jobs, runs only on `push` to `main` or `schedule`, and sets `permissions: {}`. It SHALL mint a GitHub App token for `greeter-docs` and call `gh api` to send a `docs-refresh` repository dispatch. The token SHALL reach `gh` only as `GH_TOKEN`, and no `${{ }}` expression SHALL appear in a `run` script.

#### Scenario: Job is gated and has no token permissions
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** the job named `Notify docs` has `needs` listing the jobs named `Quality gates` and `OpenSpec`, an `if` of `github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')`, and `permissions: {}`

#### Scenario: Token is minted for greeter-docs only
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** the `Notify docs` job has a step using `actions/create-github-app-token@f418cff399f7aef4c2f0ad47e25ca7a6abbdd6fc # v3.4.0` with `client-id` `${{ vars.DISPATCH_APP_CLIENT_ID }}`, `private-key` `${{ secrets.DISPATCH_APP_PRIVATE_KEY }}`, `owner` `greeterhq`, `repositories` `greeter-docs` and `permission-contents` `write`

#### Scenario: Dispatch carries the repo name and the token only as GH_TOKEN
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** a step of the `Notify docs` job runs `gh api repos/greeterhq/greeter-docs/dispatches` with `event_type=docs-refresh` and `client_payload[repo]=greeter-infra-modules`, sets `GH_TOKEN` from the token step's `token` output, and its `run` script contains no `${{`

#### Scenario: Job has only the token step and the dispatch step
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** the `Notify docs` job has exactly two steps, the token step and the dispatch step, and the token step does not set `skip-token-revoke`

### Requirement: CI runs weekly
`ci.yml` SHALL also trigger on `schedule` with a weekly cron whose minute is not 17, so `greeter-docs` is notified even when no commit lands on `main`.

#### Scenario: Weekly schedule trigger
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** `on` has a `schedule` entry with one `cron` of five fields whose minute is not `17`, whose hour is a number, whose day-of-month and month are `*`, and whose day-of-week is a single number

#### Scenario: Existing triggers are kept
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** `on` still has `pull_request` and `push` with `branches: [main]`

### Requirement: The dispatch key is scoped to the Notify docs job
A conftest rule in `policy/workflow.rego` SHALL deny any reference to `DISPATCH_APP_PRIVATE_KEY` outside the `private-key` input of the token step of the `Notify docs` job in `ci.yml`, and SHALL deny a `Notify docs` job in `ci.yml` whose `if` is not the exact expression in the job scenario above. The workflow policy and `bin/check-action-pins` SHALL read `*.yml` and `*.yaml`. The message SHALL name the file and the job.

#### Scenario: Key in another job is denied
- **WHEN** a job other than `Notify docs` in `ci.yml` references `${{ secrets.DISPATCH_APP_PRIVATE_KEY }}`
- **THEN** the policy denies it, naming the workflow file, the job and the secret name

#### Scenario: Key in another workflow is denied
- **WHEN** any job in a workflow other than `ci.yml`, including one named `Notify docs`, references `${{ secrets.DISPATCH_APP_PRIVATE_KEY }}`
- **THEN** the policy denies it, naming the workflow file, the job and the secret name

#### Scenario: Key in workflow-level env is denied
- **WHEN** a workflow references `${{ secrets.DISPATCH_APP_PRIVATE_KEY }}` in its top-level `env`
- **THEN** the policy denies it, naming the workflow file and the secret name

#### Scenario: Key in the Notify docs job is allowed
- **WHEN** the `private-key` input of the token step of the `Notify docs` job in `ci.yml` is `${{ secrets.DISPATCH_APP_PRIVATE_KEY }}` and the job has the `if` from the job scenario above
- **THEN** the policy reports no denial

#### Scenario: Key elsewhere in the Notify docs job is denied
- **WHEN** the `Notify docs` job in `ci.yml` references `${{ secrets.DISPATCH_APP_PRIVATE_KEY }}` in its `env`, in a `run` script, or in a step other than the token step
- **THEN** the policy denies it, naming the workflow file and the job

#### Scenario: Notify docs reachable from a pull request is denied
- **WHEN** the `Notify docs` job in `ci.yml` has no `if`, or an `if` other than the expression in the job scenario above, such as `always()`
- **THEN** the policy denies it, naming the workflow file and the job

#### Scenario: Yaml workflows are checked
- **WHEN** `.github/workflows/` holds a `.yaml` file
- **THEN** `bin/check` passes it to the workflow policy and to `bin/check-action-pins`, as it does a `.yml` file

## MODIFIED Requirements

### Requirement: Test results are traced to OpenSpec scenarios
`bin/repo-trace` SHALL write `tmp/repo-trace.json` in schema `greeterhq.repo-trace.v1` from `terraform test -json`, `conftest verify` and the script test results. `bin/trace-check` SHALL fail, naming every scenario in `openspec/specs` and in active changes that has no `passed` result. On push to `main` or a scheduled run, CI SHALL upload `tmp/repo-trace.json` as artifact `repo-trace`.

#### Scenario: Trace has the v1 shape
- **WHEN** `bin/repo-trace` reads fixture terraform test, conftest verify and minitest results
- **THEN** it writes a document with exactly the keys `schema` (`greeterhq.repo-trace.v1`), `repo` (`greeter-infra-modules`), `sha`, `run_id`, `recorded_at` and `results`, and each result has exactly `requirement`, `scenario`, `status`, `source` and `location`

#### Scenario: Results map test names to slugs
- **WHEN** the fixtures hold run `invalid_account_id_is_rejected` in `modules/kms-key/tests/key-rotation-and-key-policy.tftest.hcl`, rego test `test_account_id_in_a_module_is_denied` in `policy/tests/modules-contain-no-account-or-region-literals_test.rego` and minitest `test_steps_run_in_the_documented_order` in `tests/scripts/quality-gates-run-in-a-fixed-order_test.rb`
- **THEN** each result's `requirement` is the file name's slug, its `scenario` is the test name without any `test_` prefix and with `_` turned into `-`, its `source` is `terraform-test`, `conftest` or `minitest` respectively, and its `location` is the file and line

#### Scenario: Failed tests are recorded as failed
- **WHEN** a fixture holds one failing terraform run, one failing rego test and one failing minitest
- **THEN** each of those results has status `failed`

#### Scenario: Uncovered scenarios are named
- **WHEN** `bin/trace-check` reads a fixture spec with three scenarios, one with a passed result, one with only a failed result and one with no result
- **THEN** it exits non-zero and names the second and third scenarios with their requirement and spec file

#### Scenario: Active changes count and archived changes do not
- **WHEN** a fixture repo has a scenario only in an active change's delta and another only under `openspec/changes/archive/`
- **THEN** `bin/trace-check` requires a passed result for the first and ignores the second

#### Scenario: CI uploads the trace on push to main
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** the `Quality gates` job has an `actions/upload-artifact` step named for artifact `repo-trace` with path `tmp/repo-trace.json`, gated on `github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')`
