# Design

## Context

See proposal.md for motivation. Current state of the repo (commit 47e5cac): `bin/check-action-pins` and `bin/guard-test-edits` exist; `modules/`, `examples/`, `policy/tests/` and `openspec/specs/` are empty; there is no `.github/workflows/`. `.kiro/steering/terraform.md` sets the module rules this design follows (inputs for every account-specific value and physical name, `jsonencode()` policies, no data sources, `required_version = ">= 1.10"`, aws `">= 6.0, < 7.0"`, inline checkov skips).

The inventory (commit e042e27) has the SAM template, the processed CloudFormation template of each stack (`docs/inventory/greeter-http-{dev,prod}.processed.json`) and each stack's resource list (`docs/inventory/greeter-http-{dev,prod}.resources.json`). The two processed templates are byte-identical. Both stacks are in one account in `eu-west-2` (from the PagingTopic ARNs), so there are two keys and two tables to adopt. D1 compares every module input with them.

Local tool versions match the CI pins (Terraform 1.17.3, tflint 0.66.0, conftest 0.71.1 with OPA 1.21.1, terraform-docs 0.25.1, checkov 3.4.14). Local Ruby is 4.0.7; CI uses 3.3.14, so scripts must run on both.

## Goals / Non-Goals

**Goals:**
- Each module's inputs can reproduce `EncryptionKey` and `GreetingsTable` exactly, so Card 7's import blocks plan zero changes.
- Every gate runs locally and in CI through one command, `bin/check`, with no AWS account.
- Every OpenSpec scenario maps to exactly one named test, and `bin/trace-check` proves it passed.

**Non-Goals:**
- Import blocks, state, backends or any real `terraform plan` against AWS (Card 7).
- The `lambda-http-api`, `observability` and `github-oidc-role` modules listed in README.md.
- A KMS alias, a customer-managed key for the table, or DynamoDB streams. None exist in the template.

## Decisions

### D1. Module interfaces

`modules/kms-key`:

| Input | Type | Default | Validation |
|---|---|---|---|
| `region` | string | required | `^[a-z]{2}(-[a-z]+)+-[0-9]+$`, error "region must be an AWS region name of the form <area>-<direction>-<number>" |
| `account_id` | string | required | `^[0-9]{12}$`, error "account_id must be a 12-digit AWS account ID" |
| `description` | string | required | non-empty, error "description must not be empty" |
| `tags` | map(string) | `{}` | none |

Resource `aws_kms_key.this`: `enable_key_rotation = true` (literal), `description`, `tags`, `policy = jsonencode(...)` with the three statements in template order. `deletion_window_in_days` and `rotation_period_in_days` are left unset so the provider defaults apply. Outputs: `key_arn`, `key_id`. The outputs are not in the spec; later modules need them to reference the key.

`description` is required, with no default. Both live keys have the description `greeter-http CMK for logs and Lambda env var encryption.`, and any default would differ from it. A caller that forgot to pass it would then get an in-place change on import.

`modules/dynamodb-counter`:

| Input | Type | Default | Validation |
|---|---|---|---|
| `table_name` | string | required | `^[a-zA-Z0-9_.-]{3,255}$`, error "table_name must be 3 to 255 characters of letters, digits, _, - or ." |
| `ttl_attribute` | string | `"expires_at"` | non-empty |
| `deletion_protection_enabled` | bool | `true` | none |
| `tags` | map(string) | `{}` | none |

Resource `aws_dynamodb_table.this`: `billing_mode = "PAY_PER_REQUEST"`, `hash_key = "PK"`, `range_key = "SK"`, two `S` attributes, `ttl { attribute_name = var.ttl_attribute, enabled = true }`, `point_in_time_recovery { enabled = true }`, `server_side_encryption { enabled = true }` with no `kms_key_arn`. Outputs: `table_name`, `table_arn`.

`server_side_encryption { enabled = true }` without a key ARN selects the AWS-managed `aws/dynamodb` key. Both live tables declare `SSESpecification: { SSEEnabled: true }` with no `SSEType` or `KMSMasterKeyId`. In CloudFormation that means SSE type `KMS` with the AWS-managed key, not the AWS-owned key that the template's checkov comment names. A customer-managed key would re-encrypt the table on import.

Alternative considered: a `pitr_enabled`/`sse_enabled` input defaulting to true. Rejected by the steering rule that always-on properties have no input.

#### Inventory check

Each input compared with `EncryptionKey` and `GreetingsTable` in `greeter-http-dev.processed.json` and `greeter-http-prod.processed.json` (identical) and the two resource lists:

| Attribute | greeter-http-dev | greeter-http-prod | Module | Result |
|---|---|---|---|---|
| Key ID | `06ab9d34-f2a4-4ef9-a86c-a4db94d738a1` | `0bcfd03b-fc20-4683-b52c-0d5981e7b296` | import ID in Card 7, not an input | matches |
| Key description | `greeter-http CMK for logs and Lambda env var encryption.` | same | `description` input | changed: was an optional input with a different default, now required |
| Key rotation | `EnableKeyRotation: true`, no rotation period | same | literal `true`, period unset (provider default 365 days) | matches |
| Key policy | version `2012-10-17`; `EnableRootAccount`, `AllowCloudWatchLogs`, `AllowCloudWatchAlarmsToPublishToEncryptedTopic`, with principals, actions, resources and the `ArnLike` condition as in the kms-key spec | same | `jsonencode()` of the same three statements in the same order; account and region from inputs | matches |
| Key tags | none declared | none declared | `tags` default `{}` | matches |
| Table name | `greeter-http-dev-GreetingsTable-VR2GAUHCFMS2` | `greeter-http-prod-GreetingsTable-1UG4GQFCBKEED` | `table_name` input; both pass its validation | matches |
| Key schema | `PK` HASH `S`, `SK` RANGE `S` | same | literals | matches |
| Billing mode | `PAY_PER_REQUEST` | same | literal | matches |
| TTL | `expires_at`, enabled | same | `ttl_attribute` default `expires_at` | matches |
| SSE | `SSEEnabled: true`: KMS, AWS-managed `aws/dynamodb` key | same | `enabled = true`, no `kms_key_arn` | matches |
| PITR | enabled, no recovery period (default 35 days) | same | literal `true`, period unset | matches |
| Deletion protection | not set: `false` | not set: `false` | `deletion_protection_enabled` default `true` | differs on purpose; see below |
| Table tags | none declared | none declared | `tags` default `{}` | matches |

Only the SAM-generated function, role and stage carry `Tags` in the processed templates. CloudFormation also adds `aws:cloudformation:*` tags, which the AWS provider ignores. The inventory is the deployed template and the resource list, not `DescribeTable` or `DescribeKey` output, so these values are what CloudFormation was told to create. Card 7's plan is what confirms they have not drifted.

#### Deletion protection

The live value of `DeletionProtectionEnabled` is `false` on both `greeter-http-dev-GreetingsTable-VR2GAUHCFMS2` and `greeter-http-prod-GreetingsTable-1UG4GQFCBKEED`. Neither template sets the property, and CloudFormation's default is `false`. The module keeps `deletion_protection_enabled` defaulting to `true`. Card 7 therefore does not get a zero-change plan for the two tables. Each plan shows exactly one in-place update, `deletion_protection_enabled: false → true`. That update is deliberate: it turns protection on, and Card 7 records and approves it as the only expected change.

### D2. Terraform tests

One file per requirement, one run per scenario, named by the slug rule in D6: `modules/kms-key/tests/key-rotation-and-key-policy.tftest.hcl`, `modules/dynamodb-counter/tests/point-in-time-recovery-and-encryption-are-always-on.tftest.hcl` and `modules/dynamodb-counter/tests/counter-table-schema-inputs-and-outputs.tftest.hcl`. Each file starts with `mock_provider "aws" {}` and every run uses `command = plan`. Key policy assertions use `jsondecode(aws_kms_key.this.policy)`. Validation scenarios use `expect_failures = [var.<name>]`.

At plan time the mock provider leaves computed attributes such as `arn` unknown. The output scenario uses a run-level `override_resource` with `override_during = plan` (Terraform ≥ 1.11) to set the ARN. This keeps the file-level `mock_provider "aws" {}` empty, as the testing rule requires.

### D3. bin/check

A Ruby (stdlib only) script that runs a fixed list of named steps with `Open3`/`system`, prints `==> <step>` before each, and on the first non-zero exit prints `bin/check: FAILED: <step>` and exits 1. It fails fast because later steps depend on earlier ones (the trace needs the test results). Per-module and per-example steps include the directory in the step name, for example `terraform test (modules/kms-key)`.

Steps, in spec order:
1. `terraform fmt -check -recursive`
2. for each `modules/*`: `terraform init -backend=false`, `terraform validate`, `terraform test -json` (output saved to `tmp/results/terraform/<module>.jsonl`; the step fails on a non-zero exit)
3. `tflint --init`, `tflint --recursive` (config `.tflint.hcl`: preset `recommended`, `tflint-ruleset-aws` 0.50.0, `call_module_type = "local"`)
4. `checkov -d modules --framework terraform --quiet --compact`
5. `conftest verify --policy policy --report full` (stdout saved to `tmp/results/conftest-verify.txt`)
6. for each `examples/*`: `terraform init -backend=false`, `terraform plan -out tmp/plans/<name>.tfplan`, `terraform show -json` to `tmp/plans/<name>.json`, then `conftest test --policy policy --namespace plan_iam --namespace plan_dynamodb tmp/plans/*.json`
7. HCL and workflow policies: `conftest test --parser hcl2 --combine --namespace hcl_literals <modules .tf files outside tests/ and examples/>`; `conftest test --parser hcl2 --combine --namespace examples_provider examples/*/*.tf`; `conftest test --combine --namespace workflow .github/workflows/*.yml`; `conftest test --namespace dependabot .github/dependabot.yml` (one document, not combined)
8. for each module: `terraform-docs markdown table --output-file README.md --output-check modules/<m>`
9. `bin/check-action-pins .github/workflows/*.yml`
10. script tests: `ruby -Itests -e` requiring every `tests/scripts/*_test.rb` in one process
11. `bin/repo-trace`
12. `bin/trace-check`

bin/check resolves tools on `PATH` and its own helper scripts relative to the current directory. That lets `tests/scripts/quality-gates-run-in-a-fixed-order_test.rb` run it inside a fixture repo (`tests/fixtures/check-repo/`) with stub executables (`tests/fixtures/fakebin/`) that log their argv and exit with a code chosen by an environment variable.

### D4. Conftest policies

All policies use `import rego.v1` and one package per namespace, with the allowlist in `policy/iam.rego` as the steering file names it.

| File | Package | Input |
|---|---|---|
| `policy/hcl_literals.rego` | `hcl_literals` | `--combine` array of `{path, contents}` from `--parser hcl2` |
| `policy/iam.rego` | `plan_iam` | `terraform show -json` plan |
| `policy/dynamodb.rego` | `plan_dynamodb` | plan |
| `policy/examples_provider.rego` | `examples_provider` | `--combine` HCL of `examples/*/*.tf` |
| `policy/workflow.rego` | `workflow` | `--combine` array of `{path, contents}` from `.github/workflows/*.yml` |
| `policy/dependabot.rego` | `dependabot` | the single `.github/dependabot.yml` document |

- `hcl_literals` walks every string value in each file's contents. It denies a match of `(^|[^0-9])[0-9]{12}([^0-9]|$)` or of a region name `(us|eu|ap|sa|ca|me|af|il|mx)(-gov)?-(north|south|east|west|central|northeast|northwest|southeast|southwest)-[0-9]+`, as `"<path>: <value>"`. It skips any path with a `tests/` or `examples/` segment. `--combine` is used so the policy sees the file path. bin/check also passes only non-test, non-example files, so the exclusion holds at both levels.
- `plan_iam` reads `resource_changes` whose actions are not only `delete`. Policy strings come from `change.after.policy` for `aws_iam_policy` and `aws_iam_role_policy`, and from `change.after.inline_policy[_].policy` for `aws_iam_role`. It `json.unmarshal`s them and normalizes `Statement`, `Action` and `Resource` to arrays. It denies any action containing `*`, and `Resource "*"` unless every action is in the allowlist set. The message names `address`. `aws_kms_key` is never read.
- `plan_dynamodb` denies an `aws_dynamodb_table` change whose `after.point_in_time_recovery[0].enabled` or `after.server_side_encryption[0].enabled` is not `true`.
- `workflow` runs with `--combine` so every denial can start with the workflow's path, which the spec requires and the tests in `policy/tests` check. YAML's `on:` key arrives as `"true"`; the policy does not read it. Per file it denies: top-level `permissions` not equal to `{"contents": "read"}`; `id-token: write` at workflow or job level; any step `uses` starting with `aws-actions/configure-aws-credentials`; any `secrets.<NAME>` reference (found by walking string values) where `NAME` contains `AWS` case-insensitively; any `actions/checkout` step whose `with.persist-credentials` is not `false`.
- `dependabot` reads the single `.github/dependabot.yml` document, not combined, because its tests in `policy/tests` use that shape. It requires the `terraform` and `github-actions` entries in the spec.

Rego tests live in `policy/tests/<requirement-slug>_test.rego` as `test_<scenario_slug_with_underscores>`, with inline `with input as` documents. Larger plan inputs are JSON fixtures loaded through `data` (`conftest verify --data policy/tests/fixtures`, kept beside the rego tests).

### D5. Offline examples

`examples/kms-key` and `examples/dynamodb-counter` are root modules that call `../../modules/<m>` with literal test values (for example account `123456789012`, region `eu-west-2`). Their `provider "aws"` block sets `region`, `access_key = "mock_access_key"`, `secret_key = "mock_secret_key"`, and `skip_credentials_validation`, `skip_requesting_account_id`, `skip_metadata_api_check` and `skip_region_validation` to true. With no data sources and no state, `terraform plan` makes no AWS API call. The dummy values are low-entropy words so Talisman does not read them as secrets.

### D6. Traceability

Slug rule (same as greeter-core): lowercase the heading, replace each run of characters outside `a-z0-9` with `-`, and trim `-` from both ends.

`bin/repo-trace [--results DIR] [--output FILE]` (defaults `tmp/results`, `tmp/repo-trace.json`) reads:
- `terraform/*.jsonl`: `test_run` messages with `progress: complete`. The requirement is the basename of `@testfile` without `.tftest.hcl`, and the scenario is `@testrun` with `_` turned into `-`. Status `pass`→`passed`, `fail`/`error`→`failed`, `skip`→`skipped`. The location is the file and the line of `run "<name>"`. Source `terraform-test`.
- `conftest-verify.txt`: pairs of lines `<file>:<line>:` / `data.<pkg>.test_<name>: PASS|FAIL`. The requirement comes from the file name without `_test.rego`. Source `conftest`. `--report full` is used because conftest 0.71.1's `json`, `junit` and `tap` outputs name failing tests but give only a count for passes (checked locally). The parser's fixture is real output from conftest 0.71.1, captured from a small fixture policy set and stored unedited at `tests/fixtures/trace/conftest-verify-report-full.txt`.
- `minitest.json`: written by `tests/test_helper.rb`, a Minitest reporter registered through `Minitest.reporter`. For each test it records the file, line (from `source_location`), method name and result (`passed`, `failed` for failures and errors, `skipped`). The requirement comes from the file name without `_test.rb`. Source `minitest`.

It writes `{schema, repo, sha, run_id, recorded_at, results}`. `sha` is `GITHUB_SHA` or `git rev-parse HEAD`. `run_id` is `GITHUB_RUN_ID` or `null`. `recorded_at` is UTC ISO 8601. Each result has exactly the five keys, and values are validated against the greeter-core patterns. The script exits non-zero, writing nothing, on a malformed value, or when conftest reports more passes than it could name.

`bin/trace-check [--root DIR] [--trace FILE]` collects `### Requirement:` and `#### Scenario:` headings from `openspec/specs/**/spec.md` and from the `ADDED` and `MODIFIED` sections of `openspec/changes/*/specs/**/spec.md`, excluding `openspec/changes/archive/`. It prints `<spec file>: <requirement-slug> / <scenario-slug>` for each scenario with no `passed` result and exits 1 if any are printed.

Minitest is a Ruby bundled gem, available with plain `ruby` on 3.3 and 4.0 without Bundler. Workflow tests parse YAML with Psych, which reads the key `on:` as `true`, so they look up `doc["on"] || doc[true]`.

### D7. CI workflow

`.github/workflows/ci.yml`: triggers `pull_request` and `push: branches: [main]`; top-level `permissions: contents: read`; no `pull_request_target`.

- Job `quality-gates` (name `Quality gates`, `ubuntu-24.04`): checkout (`persist-credentials: false`); `hashicorp/setup-terraform` (`terraform_version: 1.17.3`, `terraform_wrapper: false`); `terraform-linters/setup-tflint` (`tflint_version: v0.66.0`); `ruby/setup-ruby` (`ruby-version: 3.3.14`, `bundler: none`); conftest 0.71.1 and terraform-docs 0.25.1 Linux amd64 archives downloaded with `curl -fsSL` and checked with `sha256sum -c` against digests stored in the workflow's `env`; `pipx install checkov==3.4.14`; `bin/check` with `GITHUB_TOKEN: ${{ github.token }}` in `env` so `tflint --init` is not rate-limited; `actions/upload-artifact` (name `repo-trace`, path `tmp/repo-trace.json`) with `if: github.event_name == 'push' && github.ref == 'refs/heads/main'`.
- Job `openspec` (name `OpenSpec`): checkout; `actions/setup-node`; `npx --yes @fission-ai/openspec@1.14.1 validate --all --strict`.

Actions are pinned to the SHAs given in the request, each with its exact tag comment. `run:` blocks contain no `${{ }}` expressions; values pass through `env:`.

`.github/dependabot.yml`: `version: 2`; ecosystem `terraform` with `directories: ["/modules/*"]` and ecosystem `github-actions` with `directory: "/"`; each `schedule.interval: weekly` and one group with `update-types: [minor, patch]`.

## Security considerations

- **No AWS access in CI.** The workflow has no `id-token: write`, no `aws-actions/configure-aws-credentials` and no AWS secrets, and the `workflow` policy enforces all three on every workflow file. Examples plan with dummy credentials and the four skip flags.
- **Least-privilege token.** Workflow-level `permissions: contents: read`; checkout does not persist credentials; the only token used is `github.token`, read-only, passed through `env`.
- **Supply chain.** Every action is pinned to a full SHA with an exact tag comment (`bin/check-action-pins`). conftest and terraform-docs archives are verified by sha256 before use. checkov is pinned to `3.4.14` through pipx. The OpenSpec CLI is pinned to `@fission-ai/openspec@1.14.1`. tflint and its AWS ruleset are pinned. Dependabot proposes weekly updates.
- **Injection.** Triggers are `pull_request` (not `pull_request_target`) and `push`. No workflow `run:` step interpolates `${{ }}`. bin scripts call tools with argument arrays, never a shell string built from file contents.
- **IAM.** `plan_iam` denies `*` in any IAM identity policy action and `Resource "*"` outside the six-action allowlist. KMS key policies are excluded: the root-account `kms:*` statement is required for the key to stay manageable, and the service statements are scoped by principal and, for logs, by encryption context.
- **Always-on protections.** Key rotation, DynamoDB PITR and DynamoDB SSE are literals with no input. `plan_dynamodb` and checkov (CKV_AWS_7, CKV_AWS_28) check them again.
- **No account data in modules.** `hcl_literals` denies 12-digit numbers and region names in module code.
- **Trace content.** `tmp/repo-trace.json` holds only slugs, statuses, sources, locations and run metadata, never test output.

### Checkov skips

Running checkov 3.4.14 (`--framework terraform`) on drafts of both modules reported one failure. That is the only skip:

| Check | Resource | Inline reason | Why |
|---|---|---|---|
| CKV_AWS_119 | `modules/dynamodb-counter` `aws_dynamodb_table.this` | `#checkov:skip=CKV_AWS_119:Both live GreetingsTable tables use SSE with the AWS-managed aws/dynamodb key; counter data is non-sensitive and a CMK would re-encrypt the tables on import` | Kept because both live tables (greeter-http-dev and greeter-http-prod) declare `SSEEnabled: true` with no key, which CloudFormation implements as SSE type `KMS` with the AWS-managed `aws/dynamodb` key (D1, Inventory check). The module reproduces that key. The template's own skip comment says "AWS-owned", which is inaccurate, so its wording is not reused. SSE itself stays on and is enforced by `plan_dynamodb`. |

If checkov reports any other failure during implementation, the fix is to change the module. A new skip is allowed only after it is added to this table.

## Risks / Trade-offs

- [conftest `--report full` is human-readable text, not a stable format] → The version is pinned at 0.71.1. `bin/repo-trace` fails when the named passes are fewer than conftest's pass count. Its parser is tested against real, unedited `conftest verify --report full` output captured from conftest 0.71.1 (task 1.7), not hand-written text.
- [IAM or table attributes unknown at plan time are not evaluated by `plan_iam`/`plan_dynamodb`] → Examples use literal inputs, so the values are known. Modules that build policies from other resources' ARNs (later cards) must ship examples that keep the documents known.
- [`deletion_protection_enabled` defaults to true, but both live tables have it `false`] → Card 7 turns protection on as a deliberate one-attribute in-place update (D1, Deletion protection). Any other planned change to a table is a failure.
- [The inventory holds declared properties, not described live state] → Card 7's import plan is the drift check. Any difference other than deletion protection stops the import.
- [The provider does not read `deletion_window_in_days` back on KMS import] → The module leaves it unset to avoid a diff. Card 7 confirms with a real plan.
- [CloudFormation adds `aws:cloudformation:*` tags] → The AWS provider ignores `aws:`-prefixed tags, so no diff is expected. Card 7 confirms.
- [Fail-fast bin/check reports only the first failure] → This is deliberate. The order puts cheap checks first.

## Migration Plan

New repository content only; nothing is deployed. Rollback is reverting the commit.
