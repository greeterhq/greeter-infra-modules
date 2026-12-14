# module-quality-gates Specification

## Purpose
Defines the checks every change to greeter-infra-modules must pass before merge, how CI runs them with no AWS access, and how each test result is traced back to an OpenSpec scenario.

## Requirements

### Requirement: Quality gates run in a fixed order
`bin/check` SHALL run every quality gate in the fixed order listed in the scenarios, stop at the first step that fails, and exit non-zero with a message naming that step. `.github/workflows/ci.yml` SHALL run on `pull_request` and on `push` to `main`, run `bin/check` in a job named `Quality gates`, and run `openspec validate --all --strict` with `@fission-ai/openspec` 1.14.1 in a job named `OpenSpec`.

#### Scenario: Steps run in the documented order
- **WHEN** `bin/check` runs and every step succeeds
- **THEN** it runs, in this order: `terraform fmt -check -recursive`; `terraform init -backend=false`, `terraform validate` and `terraform test` in each `modules/*` directory; `tflint --init` and `tflint --recursive`; checkov on `modules/`; `conftest verify` on `policy/`; `conftest test` on the plan of each `examples/*` directory; `conftest test` of the HCL and workflow policies; `terraform-docs --output-check` for each module README; `bin/check-action-pins`; the script tests in `tests/scripts`; `bin/repo-trace`; `bin/trace-check`
- **AND** it exits 0

#### Scenario: A failing step is named and stops the run
- **WHEN** one step exits non-zero
- **THEN** `bin/check` prints a message naming that step, runs no later step, and exits non-zero

#### Scenario: Terraform steps cover every module
- **WHEN** `modules/` contains more than one module directory
- **THEN** `bin/check` runs `terraform init -backend=false`, `terraform validate` and `terraform test` in each of them, and a failure names the module directory

#### Scenario: CI runs the quality gates job
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** it triggers on `pull_request` and on `push` with `branches: [main]`, and a job named `Quality gates` runs `bin/check`

#### Scenario: CI validates OpenSpec
- **WHEN** `.github/workflows/ci.yml` is parsed
- **THEN** a job named `OpenSpec` installs `@fission-ai/openspec@1.14.1` and runs `openspec validate --all --strict`

### Requirement: Modules contain no account or region literals
A conftest policy, run with `--parser hcl2` over `modules/**/*.tf`, SHALL deny any string that contains a 12-digit number or an AWS region name, with a message naming the file and the value. Files under any `tests/` or `examples/` directory SHALL NOT be checked.

#### Scenario: Account ID in a module is denied
- **WHEN** a module `.tf` file contains a string with the 12-digit number `123456789012`
- **THEN** the policy denies it with a message naming the file and `123456789012`

#### Scenario: Region name in a module is denied
- **WHEN** a module `.tf` file contains a string with the region name `eu-west-2`
- **THEN** the policy denies it with a message naming the file and `eu-west-2`

#### Scenario: Module without literals passes
- **WHEN** a module `.tf` file builds a service principal from `var.region` and an ARN from `var.account_id`
- **THEN** the policy reports no denial

#### Scenario: Tests and examples are not checked
- **WHEN** a file under `modules/kms-key/tests/` or `examples/kms-key/` contains `123456789012` and `us-east-1`
- **THEN** the policy reports no denial for that file

### Requirement: IAM identity policies have no wildcards
A conftest policy over `terraform show -json` plans SHALL deny any `aws_iam_policy`, `aws_iam_role_policy` or `aws_iam_role` inline policy whose statement has `*` anywhere in an `Action`, or has `Resource` `*` unless every action in that statement is in the allowlist (see scenarios). It SHALL also deny any Allow statement that uses `NotAction` or `NotResource`. The message SHALL name the resource address. KMS key policies SHALL NOT be checked.
#### Scenario: Wildcard action is denied
- **WHEN** a planned `aws_iam_policy` has a statement with `Action` `s3:*`, or with `Action` `["kms:Describe*"]`
- **THEN** the policy denies it with a message naming the resource address
#### Scenario: Resource star with a non-allowlisted action is denied
- **WHEN** a planned `aws_iam_role_policy` has a statement with `Resource` `*` and `Action` `["xray:PutTraceSegments", "dynamodb:GetItem"]`
- **THEN** the policy denies it with a message naming the resource address
#### Scenario: Resource star with only allowlisted actions passes
- **WHEN** a planned policy statement has `Resource` `*` and only actions from `xray:PutTraceSegments`, `xray:PutSpans`, `xray:PutSpansForIndexing`, `cloudwatch:PutMetricData`, `cloudwatch:GetMetricData` and `s3:ListAllMyBuckets`
- **THEN** the policy reports no denial
#### Scenario: Inline role policy is checked
- **WHEN** a planned `aws_iam_role` has an `inline_policy` whose statement has `Action` `*`
- **THEN** the policy denies it with a message naming the role's resource address
#### Scenario: KMS key policies are not checked
- **WHEN** a planned `aws_kms_key` has a key policy statement with `Action` `kms:*` and `Resource` `*`
- **THEN** the policy reports no denial
#### Scenario: Allow with NotAction is denied
- **WHEN** a planned `aws_iam_role_policy` has a statement with `Effect` `Allow`, `NotAction` `["iam:*"]` and `Resource` `arn:aws:s3:::greeter-bucket`
- **THEN** the policy denies it with a message naming the resource address and `NotAction`
#### Scenario: Allow with NotResource is denied
- **WHEN** a planned `aws_iam_policy` has a statement with `Effect` `Allow`, `Action` `["s3:GetObject"]` and `NotResource` `arn:aws:s3:::greeter-secrets/*`
- **THEN** the policy denies it with a message naming the resource address and `NotResource`

### Requirement: DynamoDB tables have PITR and SSE enabled
A conftest policy over `terraform show -json` plans SHALL deny any `aws_dynamodb_table` whose point-in-time recovery or server-side encryption is not enabled, with a message naming the resource address.

#### Scenario: Table without PITR is denied
- **WHEN** a planned `aws_dynamodb_table` has no `point_in_time_recovery` block, or one with `enabled` false
- **THEN** the policy denies it with a message naming the resource address and point-in-time recovery

#### Scenario: Table without SSE is denied
- **WHEN** a planned `aws_dynamodb_table` has no `server_side_encryption` block, or one with `enabled` false
- **THEN** the policy denies it with a message naming the resource address and server-side encryption

#### Scenario: Table with PITR and SSE passes
- **WHEN** a planned `aws_dynamodb_table` has `point_in_time_recovery` and `server_side_encryption` both enabled
- **THEN** the policy reports no denial

### Requirement: CI has no AWS access
A conftest policy over `.github/workflows/*.yml` SHALL deny `id-token: write` at any level, any use of `aws-actions/configure-aws-credentials`, any reference to a secret whose name contains `AWS`, and any `INFRACOST_CLI_AUTHENTICATION_TOKEN` reference outside the `Cost estimate` job of `cost.yml`. Each `examples/<name>` root module SHALL configure the aws provider with dummy credentials and the four skip flags in the scenarios, so `bin/check` plans it with no AWS account.

#### Scenario: OIDC token permission is denied
- **WHEN** a workflow grants `id-token: write` at workflow or job level
- **THEN** the policy denies it, naming the workflow file

#### Scenario: AWS credentials action is denied
- **WHEN** a workflow step uses `aws-actions/configure-aws-credentials` at any version
- **THEN** the policy denies it, naming the workflow file and the step

#### Scenario: AWS secret reference is denied
- **WHEN** a workflow references `${{ secrets.AWS_ACCESS_KEY_ID }}`
- **THEN** the policy denies it, naming the workflow file and the secret name

#### Scenario: Examples plan without an AWS account
- **WHEN** an `examples/<name>` aws provider block is checked
- **THEN** it sets dummy `access_key` and `secret_key` and sets `skip_credentials_validation`, `skip_requesting_account_id`, `skip_metadata_api_check` and `skip_region_validation` to true, and a provider block missing any of these is denied naming the example

#### Scenario: Infracost token in the cost job is allowed
- **WHEN** the `Cost estimate` job in `cost.yml` references `${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}`
- **THEN** the policy reports no denial for that reference

#### Scenario: Infracost token outside the cost job is denied
- **WHEN** a job other than `Cost estimate` in `cost.yml`, or any job in another workflow (including one named `Cost estimate`), references `${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}`
- **THEN** the policy denies it, naming the workflow file, the job and the secret name

### Requirement: CI workflows are hardened
Every action in `.github/workflows/` SHALL be pinned to a full commit SHA with its exact `vX.Y.Z` tag in a comment, checked by `bin/check-action-pins`. Workflow-level permissions SHALL be exactly `contents: read`, and every `actions/checkout` step SHALL set `persist-credentials: false`. `.github/dependabot.yml` SHALL update `terraform` (directories `/modules/*`) and `github-actions` weekly, grouping minor and patch updates.

#### Scenario: Unpinned action is rejected
- **WHEN** `bin/check-action-pins` reads a workflow with `uses: actions/checkout@v7`, or with a SHA whose comment is `# v7`
- **THEN** it exits 1 and prints the file, line and reason

#### Scenario: Pinned action is accepted
- **WHEN** `bin/check-action-pins` reads a workflow whose only action is `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1`
- **THEN** it exits 0 and prints nothing

#### Scenario: Broad workflow permissions are denied
- **WHEN** a workflow has no top-level `permissions`, or top-level permissions other than exactly `contents: read`
- **THEN** the workflow policy denies it, naming the workflow file

#### Scenario: Checkout that keeps credentials is denied
- **WHEN** an `actions/checkout` step omits `persist-credentials` or sets it to true
- **THEN** the workflow policy denies it, naming the workflow file and the step

#### Scenario: Dependabot covers terraform and actions weekly
- **WHEN** the dependabot policy checks `.github/dependabot.yml`
- **THEN** it requires a `terraform` entry with `directories: ["/modules/*"]` and a `github-actions` entry, each with `schedule.interval` `weekly` and a group whose `update-types` are `minor` and `patch`, and denies a file missing either entry

### Requirement: Test results are traced to OpenSpec scenarios
`bin/repo-trace` SHALL write `tmp/repo-trace.json` in schema `greeterhq.repo-trace.v1` from `terraform test -json`, `conftest verify` and the script test results. `bin/trace-check` SHALL fail, naming every scenario in `openspec/specs` and in active changes that has no `passed` result. On push to `main`, CI SHALL upload `tmp/repo-trace.json` as artifact `repo-trace`.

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
- **THEN** the `Quality gates` job has an `actions/upload-artifact` step named for artifact `repo-trace` with path `tmp/repo-trace.json`, gated on `github.event_name == 'push' && github.ref == 'refs/heads/main'`
