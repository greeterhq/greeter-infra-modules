# Design

## Context

See proposal.md for motivation. `modules/kms-key`, `modules/dynamodb-counter` and `modules/lambda-http-api` exist with tests, examples and the quality gates in `bin/check`. `.kiro/steering/terraform.md` sets the rules this design follows: every account-specific value and physical name is an input, policies are built with `jsonencode()`, always-on protections have no off switch, `required_version = ">= 1.10"`, aws `">= 6.0, < 7.0"`, and checkov skips are inline and listed here. Its "no data sources" rule gets one exception (D6).

The source of truth is `docs/inventory/`. `greeter-http-dev.processed.json` and `greeter-http-prod.processed.json` are identical (checked with a recursive diff of the parsed JSON), so every value below holds for both stacks, and the two differ only in physical names and in the stack name they pass in. Both stacks are in account `757721680185`, region `eu-west-2`. The inventory is of the `dev` stack, which is being renamed `stage`; `examples/greeter-http` uses the stack name `greeter-http-stage` (D7).

The resources this module describes, per stack, with their logical IDs: `PagingTopic`, `PagingEmailSubscription` (conditional on `HasAlarmEmail`; it is not in either resource list, so neither stack was deployed with an email), `Http5xxAlarm`, `HttpLatencyP95Alarm`, `FastBurn1hAlarm`, `FastBurn5mAlarm`, `SlowBurn6hAlarm`, `SlowBurn30mAlarm`, `FastBurnPageAlarm`, `SlowBurnTicketAlarm`, `SloDashboard`, `CanaryArtifactsBucket`, `CanaryRole`, `HealthCanary` and `CanarySuccessAlarm`.

## Goals / Non-Goals

**Goals:**
- With the right inputs, the module plans each resource above exactly as the inventory records it, so Card 7's import blocks plan no changes beyond the ones listed under Risks.
- Every scenario in the spec has one `terraform test` run, planned against mock providers.

**Non-Goals:**
- Import blocks, state, or any plan against AWS (Card 7).
- The KMS key, the table, the function and the API. Their ARNs, ID and endpoint are inputs.
- Tags. No resource of this module carries tags in the inventory (D2), so there is no `tags` input.
- Building or deploying the canary script beyond zipping it.

## Decisions

### D1. Module interface

Resources (one instance of each unless stated):

| Address | Describes |
|---|---|
| `aws_sns_topic.paging` | `PagingTopic` |
| `aws_sns_topic_subscription.email` (`count = nonsensitive(var.alarm_email != "") ? 1 : 0`) | `PagingEmailSubscription` |
| `aws_cloudwatch_metric_alarm.http_5xx` | `Http5xxAlarm` |
| `aws_cloudwatch_metric_alarm.http_latency_p95` | `HttpLatencyP95Alarm` |
| `aws_cloudwatch_metric_alarm.fast_burn_long`, `.fast_burn_short` | `FastBurn1hAlarm`, `FastBurn5mAlarm` |
| `aws_cloudwatch_metric_alarm.slow_burn_long`, `.slow_burn_short` | `SlowBurn6hAlarm`, `SlowBurn30mAlarm` |
| `aws_cloudwatch_composite_alarm.fast_burn_page`, `.slow_burn_ticket` | `FastBurnPageAlarm`, `SlowBurnTicketAlarm` |
| `aws_cloudwatch_dashboard.slo` | `SloDashboard` |
| `aws_s3_bucket.artifacts` | `CanaryArtifactsBucket` |
| `aws_s3_bucket_server_side_encryption_configuration.artifacts`, `aws_s3_bucket_public_access_block.artifacts`, `aws_s3_bucket_lifecycle_configuration.artifacts` | the bucket's `BucketEncryption`, `PublicAccessBlockConfiguration` and `LifecycleConfiguration` |
| `aws_iam_role.canary`, `aws_iam_role_policy.canary` | `CanaryRole` and its inline policy `canary-permissions` |
| `data.archive_file.canary` | the zip of the canary script (D6) |
| `aws_synthetics_canary.health` | `HealthCanary` |
| `aws_cloudwatch_metric_alarm.canary_success` | `CanarySuccessAlarm` |

Bucket settings are separate resources because the inline arguments of `aws_s3_bucket` are deprecated. The role's inline policy is a separate `aws_iam_role_policy`, as in `lambda-http-api`; `policy/iam.rego` already reads it. The inline policy name `canary-permissions` is a literal: the inventory fixes it, and it is not one of the physical names the request lists as inputs.

Inputs:

| Input | Type | Default | Validation (the error message says what is wrong) |
|---|---|---|---|
| `region` | string | required | `^[a-z]{2}(-[a-z]+)+-[0-9]+$`, same message as kms-key |
| `account_id` | string | required | `^[0-9]{12}$` |
| `stack_name` | string | required | `^[a-zA-Z][a-zA-Z0-9-]{0,127}$`, the CloudFormation stack-name format |
| `kms_key_arn` | string | required | KMS key ARN, `^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$`, not an alias |
| `api_id` | string | required | `^[a-z0-9]{10}$` |
| `api_endpoint` | string | required | `^https://[^ ]+$` |
| `topic_name` | string | required | `^[a-zA-Z0-9_-]{1,256}$` |
| `topic_display_name` | string | `"greeter-http paging alarms"` | not blank |
| `alarm_email` | string | `""` | empty, or `^[^@ ]+@[^@ ]+\.[^@ ]+$`; `sensitive = true` (S16) |
| `http_5xx_alarm_name`, `http_latency_p95_alarm_name`, `fast_burn_long_alarm_name`, `fast_burn_short_alarm_name`, `slow_burn_long_alarm_name`, `slow_burn_short_alarm_name`, `fast_burn_page_alarm_name`, `slow_burn_ticket_alarm_name`, `canary_success_alarm_name` | string | required | 1 to 255 characters, not blank |
| `fast_burn_long_alarm_name`, `fast_burn_short_alarm_name`, `slow_burn_long_alarm_name`, `slow_burn_short_alarm_name` | string | required | as the other alarm names, and also rejects `"` and a backslash (S15) |
| `dashboard_name` | string | `null`, meaning `<stack_name>-slo` | `null`, or `^[a-zA-Z0-9_-]{1,255}$` (so `""` is rejected) |
| `bucket_name` | string | required | S3 bucket name, `^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$` |
| `canary_role_name` | string | required | `^[a-zA-Z0-9+=,.@_-]{1,64}$` |
| `canary_name` | string | required | `^[a-z0-9_-]{1,21}$` |
| `http_5xx_threshold` | number | `0.05` | at least 0 |
| `latency_p95_threshold_ms` | number | `300` | greater than 0; also the dashboard's latency objective |
| `error_budget` | number | `0.001` | greater than 0 and less than 1 |
| `fast_burn_rate`, `slow_burn_rate` | number | `14.4`, `6` | greater than 0 |
| `fast_burn_long_period`, `fast_burn_short_period`, `slow_burn_long_period`, `slow_burn_short_period` | number | `3600`, `300`, `21600`, `1800` | whole number of seconds, a multiple of 60 |
| `artifact_expiration_days` | number | `30` | whole number of at least 1 |
| `schedule_expression` | string | `"rate(5 minutes)"` | `rate(...)` or `cron(...)` |
| `runtime_version` | string | `"syn-nodejs-puppeteer-9.0"` | `^syn-[a-z0-9.-]+$` |

Error messages describe formats in words and never contain a region name or a 12-digit number, because `hcl_literals` scans every string in module code.

Alarm outputs and name inputs correspond one to one: each alarm name input is applied as the alarm's `alarm_name`, and the module outputs `http_5xx_alarm_name`, `http_latency_p95_alarm_name`, and so on under the same names, read from the planned resources, plus `topic_arn`, `canary_name` and `dashboard_name`.

Fixed values (no input): the namespace `greeterHQ/greeter-http` and the dimension value `Service = greeter-http`; the `Synthetic = false` and `Outcome = server_error` dimensions; alarm periods and evaluation counts of the API and canary alarms (60, 5, 5, 300 and 1); `treat_missing_data` of each alarm; the burn alarms' `evaluation_periods = 1` and `datapoints_to_alarm = 1`; the canary's `index.handler`, run timeout 60 and `start_canary = true`; the artifact prefix `canary`; the lifecycle rule ID `expire-canary-artifacts`. The topic's key and the bucket's SSE-KMS and public access block are literals or the required `kms_key_arn`, with no input that turns them off.

Derived values:
- Burn threshold = `rate * error_budget`.
- Alarm descriptions follow the template's text; the burn ones are formatted from the inputs, for example `Availability error budget burning at 14.4x over 1 hour.` A window text is `N hour(s)` when the period is a multiple of 3600 and `N minute(s)` otherwise, with singular for 1; the short label (`1h`, `5m`) is `Nh` or `Nm` the same way.
- Composite rule: `ALARM("<long alarm name>") AND ALARM("<short alarm name>")`, with the names read from the metric alarm resources.
- Bucket ARN: `arn:aws:s3:::<bucket_name>`, built from the input, so the policy is known at plan and `plan_iam` can read it. The partition is the literal `aws`, as in `lambda-http-api`.
- Log group ARN: `arn:aws:logs:<region>:<account_id>:log-group:/aws/lambda/cwsyn-*`.

Policy documents are built with `jsonencode()` in the shape of the processed template: trust with `Principal.Service` a string and `Action` a string; four policy statements in template order (D2).

### D2. Inventory check

Values from `greeter-http-dev.processed.json` (identical to prod) and the two resource lists. Physical names:

| Input | greeter-http-dev | greeter-http-prod |
|---|---|---|
| `topic_name` | `greeter-http-dev-PagingTopic-jyIxyqpFdQuo` (from the ARN) | `greeter-http-prod-PagingTopic-2Ep2r5BZOrWH` |
| `http_5xx_alarm_name` | `greeter-http-dev-Http5xxAlarm-b2Iikp0RQIxs` | `greeter-http-prod-Http5xxAlarm-HUiYDfFasT4m` |
| `http_latency_p95_alarm_name` | `greeter-http-dev-HttpLatencyP95Alarm-oz9l6L9fOWyq` | `greeter-http-prod-HttpLatencyP95Alarm-CwXju4Yi0h4E` |
| `fast_burn_long_alarm_name` | `greeter-http-dev-FastBurn1hAlarm-cReyXlUAWw8y` | `greeter-http-prod-FastBurn1hAlarm-3XpjlWXKHIJt` |
| `fast_burn_short_alarm_name` | `greeter-http-dev-FastBurn5mAlarm-UrfF9guph3oY` | `greeter-http-prod-FastBurn5mAlarm-uno5ARnfS22I` |
| `slow_burn_long_alarm_name` | `greeter-http-dev-SlowBurn6hAlarm-2C6EAhOn1ui8` | `greeter-http-prod-SlowBurn6hAlarm-cE7kArmly5Ha` |
| `slow_burn_short_alarm_name` | `greeter-http-dev-SlowBurn30mAlarm-BSs42FbypLSs` | `greeter-http-prod-SlowBurn30mAlarm-uc39K1g9E33W` |
| `fast_burn_page_alarm_name` | `greeter-http-dev-FastBurnPageAlarm-rD57ln9f1sOd` | `greeter-http-prod-FastBurnPageAlarm-6WsXZ810JFG2` |
| `slow_burn_ticket_alarm_name` | `greeter-http-dev-SlowBurnTicketAlarm-MpPxIeb5VPHe` | `greeter-http-prod-SlowBurnTicketAlarm-UWcbAqFfMu16` |
| `canary_success_alarm_name` | `greeter-http-dev-CanarySuccessAlarm-gspwr6gdXhvP` | `greeter-http-prod-CanarySuccessAlarm-1DPhumhqZm5b` |
| `dashboard_name` (default) | `greeter-http-dev-slo` = `<stack_name>-slo` | `greeter-http-prod-slo` |
| `bucket_name` | `greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx` | `greeter-http-prod-canaryartifactsbucket-zfutxzcru1t1` |
| `canary_role_name` | `greeter-http-dev-CanaryRole-5TiEM3P8I6WB` | `greeter-http-prod-CanaryRole-tdg3M0QQPhC1` |
| `canary_name` | `greeter-http-dev` (16 characters; the stack name) | `greeter-http-prod` (17) |

Settings (the same in dev and prod):

| Resource | Attribute | Inventory value | Module value | Result |
|---|---|---|---|---|
| Topic | display name | `greeter-http paging alarms` | `topic_display_name` default | matches |
| Topic | KMS key | `Ref EncryptionKey`, which for `AWS::KMS::Key` is the key ID, not the ARN | key ID taken from `kms_key_arn` (D3) | matches, see D3 |
| Subscription | protocol, endpoint | `email`, `AlarmEmail`; exists only if `AlarmEmail` is not `""` | `count` on `nonsensitive(var.alarm_email != "")` | matches; neither stack has one |
| Http5xxAlarm | namespace, metric, dimension | `AWS/ApiGateway`, `5xx`, `ApiId` = `HttpApi` | literals, `api_id` | matches |
| Http5xxAlarm | statistic, period, evaluation periods | `Average`, 60, 5 | literals | matches |
| Http5xxAlarm | threshold, operator, missing data | 0.05, `GreaterThanThreshold`, `notBreaching` | `http_5xx_threshold` default, literals | matches |
| Http5xxAlarm | description, actions | `HTTP API 5xx error rate is elevated.`; alarm and OK action = topic | literal; `[topic ARN]` | matches |
| HttpLatencyP95Alarm | metric, dimension, statistic | `Latency`, `ApiId`, `ExtendedStatistic` `p95` (no `Statistic`) | literals, `extended_statistic` | matches |
| HttpLatencyP95Alarm | period, evaluation periods, threshold, operator, missing data | 60, 5, 300, `GreaterThanThreshold`, `notBreaching` | literals, `latency_p95_threshold_ms` default | matches |
| HttpLatencyP95Alarm | description, actions | `HTTP API p95 latency is elevated.`; alarm and OK = topic | literal; `[topic ARN]` | matches |
| FastBurn1h, FastBurn5m, SlowBurn6h, SlowBurn30m | queries | `ratio` (expression `IF(total > 0, FILL(errors, 0) / total, 0)`, returned, label `error ratio`), `errors` and `total` (`Sum`, `greeterHQ/greeter-http` `Requests`, not returned) | same ids, expression, label | matches |
| the four window alarms | dimensions | `Service` = `greeter-http`, `Stack` = stack name, `Synthetic` = `false`; `errors` adds `Outcome` = `server_error` | same, `Stack` = `stack_name` | matches |
| the four window alarms | periods | 3600, 300, 21600, 1800 | `fast_burn_long_period` and the other three defaults | matches |
| the four window alarms | thresholds | 0.0144, 0.0144, 0.006, 0.006 | `14.4 * 0.001`, `6 * 0.001` | matches, see Risks (float product) |
| the four window alarms | evaluation periods, datapoints, operator, missing data, actions | 1, 1, `GreaterThanThreshold`, `notBreaching`, none | literals, none | matches |
| the four window alarms | descriptions | `Availability error budget burning at 14.4x over 1 hour.`, `... 14.4x over 5 minutes.`, `... 6x over 6 hours.`, `... 6x over 30 minutes.` | formatted from rate and period | matches |
| FastBurnPageAlarm | rule, description, actions | `ALARM("<1h name>") AND ALARM("<5m name>")`; `PAGE - availability error budget burning at 14.4x (1h and 5m).`; alarm and OK = topic | same form, formatted description | matches |
| SlowBurnTicketAlarm | rule, description, actions | `ALARM("<6h name>") AND ALARM("<30m name>")`; `TICKET - availability error budget burning at 6x (6h and 30m).`; alarm and OK = topic | same form | matches |
| SloDashboard | name | `${AWS::StackName}-slo` | `dashboard_name`, default `<stack_name>-slo` | matches |
| SloDashboard | body | four widgets, 28-day window, region, stack, `HttpApi` substituted | D4 | matches, compared as JSON |
| CanaryArtifactsBucket | encryption | `aws:kms` with the `EncryptionKey` ARN, no bucket key setting | `kms_key_arn`, no `bucket_key_enabled` | matches |
| CanaryArtifactsBucket | public access | all four true | all four true | matches |
| CanaryArtifactsBucket | lifecycle | rule `expire-canary-artifacts`, Enabled, 30 days, no filter | same, `artifact_expiration_days` default 30, empty filter | matches |
| CanaryArtifactsBucket | versioning, logging | not set | not set | matches (skips in Security considerations) |
| CanaryRole | trust | `Allow`, service `lambda.amazonaws.com` (string), `sts:AssumeRole` (string) | same | matches |
| CanaryRole | inline policy | name `canary-permissions`; four statements as in the spec | same, order kept | matches |
| CanaryRole | managed policies, boundary, path | none | none | matches |
| HealthCanary | runtime, handler, timeout | `syn-nodejs-puppeteer-9.0`, `index.handler`, 60 | `runtime_version` default, literals | matches |
| HealthCanary | schedule | `CanaryScheduleExpression`, default `rate(5 minutes)` | `schedule_expression` default | matches; deployed parameter not in the inventory |
| HealthCanary | artifact location, role | `s3://<bucket>/canary`, `CanaryRole` ARN | `s3://<bucket_name>/canary`, the role's ARN | matches |
| HealthCanary | environment | `GREETER_BASE_URL` = `https://<HttpApi>.execute-api.<region>.amazonaws.com` | `api_endpoint` | matches, if the API's `api_endpoint` has that form (the API gateway v2 provider attribute does) |
| HealthCanary | script | inline script in `Script` | `canary/index.js`, same content (D6) | matches content; see Risks (zip upload) |
| HealthCanary | start | `StartCanaryAfterCreation: true` | `start_canary = true` | matches |
| CanarySuccessAlarm | metric, dimension | `CloudWatchSynthetics`, `SuccessPercent`, `CanaryName` = the canary | literals, canary name | matches |
| CanarySuccessAlarm | statistic, period, evaluation periods, threshold, operator, missing data | `Average`, 300, 1, 100, `LessThanThreshold`, `breaching` | literals | matches |
| CanarySuccessAlarm | description, actions | `greeter-http health canary is failing its checks.`; alarm and OK = topic | literal; `[topic ARN]` | matches |
| every resource | tags | none in the processed template or the resource lists, for dev and prod. The only `Tags` in the processed template are on `GreeterFunction`, `GreeterFunctionRole` and `HttpApiApiGatewayDefaultStage` (SAM marker tags, handled by `lambda-http-api`); the template has no `Tags` key or `Globals` | no `tags` input; the module sets no tags | matches. CloudFormation's `aws:cloudformation:*` tags are ignored by the provider |

### D3. Topic key is the key ID

`KmsMasterKeyId` is `Ref: EncryptionKey` in the template. For `AWS::KMS::Key`, `Ref` returns the key ID, and SNS stores the value it is given, so the live topics hold the bare ID. The module takes `kms_key_arn` (the request's input, and what the bucket and the canary role need) and passes `kms_master_key_id = element(split("/", var.kms_key_arn), 1)`, the part after `key/`. Passing the ARN would plan an in-place update of the topic on import. The bucket is different: its template value is `GetAtt EncryptionKey.Arn`, so it takes the ARN unchanged.

Alternative considered: a second input `kms_key_id`. Rejected: two inputs for one key can disagree, and the ID is part of the ARN.

### D4. Dashboard body

The body is `jsonencode()` of an object that mirrors the template's string: `start` `-P28D` and four widgets at the template's positions and sizes. Values taken from inputs: `region` (each widget's `region`), `stack_name` (each `Stack` dimension), `api_id` (the latency metric), `error_budget` (the two budget expressions), `latency_p95_threshold_ms` (annotation value and the label `Objective (<n> ms)`), the long burn periods (the burn rate widget's two periods and the labels `Burn rate (1h)` and `Burn rate (6h)`) and the two burn rates (annotation values and the labels `Page (14.4x)` and `Ticket (6x)`). `format("%s", number)` renders `0.001`, `14.4` and `6` as in the template.

The AWS provider's `dashboard_body` is a JSON document attribute, so the plan compares it as JSON and key order or spacing cannot cause a change. The tests compare `jsondecode()` of the planned body with a fixture: `tests/fixtures/slo-dashboard-body.json`, the template's body with the three substitutions applied for the dev stack (`eu-west-2`, `greeter-http-dev`, `q2ypn34esg`). The fixture is generated from the processed JSON in task 1.1, not written by hand.

### D5. Canary role and bucket

`aws_s3_bucket.artifacts` has `bucket = var.bucket_name`, and `force_destroy` is left at its default, so Terraform cannot empty a bucket on destroy. Encryption is `sse_algorithm = "aws:kms"` with `kms_master_key_id = var.kms_key_arn`. The lifecycle rule has `id = "expire-canary-artifacts"`, `status = "Enabled"`, `expiration { days = var.artifact_expiration_days }` and an empty `filter {}`, which the provider requires and which matches a rule with no prefix.

The role policy has the template's four statements in order: S3 object actions on `[bucket ARN, bucket ARN/*]`; `s3:ListAllMyBuckets` and `cloudwatch:PutMetricData` on `"*"`; the three log actions on the `cwsyn-*` log group ARN; `kms:GenerateDataKey` and `kms:Decrypt` on `var.kms_key_arn`. No action contains `*`; the only `"*"` resource is on the two actions in the `policy/iam.rego` allowlist.

### D6. Canary script and the archive provider

The AWS provider's `aws_synthetics_canary` takes code only as a zip file path or an S3 object, and Terraform cannot build a zip itself. The template's inline `Script` is therefore moved verbatim to `modules/observability/canary/index.js`, and `data "archive_file" "canary"` zips it as `nodejs/node_modules/index.js`, the layout CloudFormation builds for the Node.js Puppeteer runtimes. `zip_file` is the data source's `output_path`.

- **New provider.** `versions.tf` pins `archive = { source = "hashicorp/archive", version = ">= 2.4, < 3.0" }` next to aws. Every test file starts with `mock_provider "aws" {}` and adds `mock_provider "archive" {}`.
- **Exception to the steering rule.** `.kiro/steering/terraform.md` says modules use no data sources. `archive_file` is a data source and the only way to build the zip, so the module has this one. It reads a file in the module, not the account, so plans stay offline and mock-testable. Recorded here and in the proposal; no other data source is allowed.
- **Output path.** `"${path.module}/.canary-${substr(filesha256("${path.module}/canary/index.js"), 0, 12)}.zip"`. The provider takes `zip_file` as a path and, as far as the provider source shows, has no hash argument, so a changed script with an unchanged path would plan no change. Putting a hash prefix in the file name changes the path whenever the script changes. `.gitignore` gains `.canary-*.zip`. Task 2.4 checks `terraform providers schema` for a source-hash argument on `aws_synthetics_canary` and uses it instead if it exists.
- **Test for content.** `tests/fixtures/canary-script.js` is the template's `Script` extracted from the processed JSON (task 1.1). A run compares `file("tests/fixtures/canary-script.js")` with the data source's `source[0].content` and checks `filename = "nodejs/node_modules/index.js"`, so the module's file cannot drift from the inventory.

### D7. Examples

`examples/observability` has `versions.tf` and `providers.tf` copied from `examples/kms-key` and a `main.tf` calling `../../modules/observability` with literal values shaped like greeter-http-dev: account `123456789012`, region `eu-west-2`, literal `kms_key_arn`, `api_id` and `api_endpoint`, and `EXAMPLE`-suffixed names. Because every input is known, the canary role policy is known at plan and `plan_iam` reads it. It outputs `topic_arn`.

`examples/greeter-http` composes `kms-key`, `dynamodb-counter`, `lambda-http-api` and `observability` for stack `greeter-http-stage`, with the same `versions.tf` and `providers.tf`. Values come from `docs/inventory/greeter-http-dev.resources.json` and the processed template:
- Names are the dev physical names with `-dev-` replaced by `-stage-`, keeping the generated suffix (for example `greeter-http-stage-GreeterFunction-1InZLkwnskyH`). The suffixes are illustrative; the stage stack's real names are not in the inventory. Account `123456789012` and region `eu-west-2` follow the existing examples, which use a placeholder account instead of the real one.
- `kms-key`: description `greeter-http CMK for logs and Lambda env var encryption.`, no tags.
- `dynamodb-counter`: table name from the inventory, no tags, and `deletion_protection_enabled = false`, because the table has no `DeletionProtectionEnabled` and the module's default of true would plan an in-place change on import.
- `lambda-http-api`: handler `lambda_function.handler`, runtime, timeout, memory, throttling and log format at their defaults, the template's layer, managed policies and environment variables (`GREETER_TABLE_NAME` from the table module, `GREETER_STACK_NAME` `greeter-http-stage`), the SAM marker tags through `function_tags` and `api_tags`, and `kms_key_arn` and `table_arn` from the two modules above. `filename` and `source_code_hash` follow `examples/lambda-http-api`.
- `observability`: `api_id` and `api_endpoint` from the API module, `kms_key_arn` from the key module, `canary_name` `greeter-http-stage` (18 characters), no `alarm_email`, every other value at its default.

The ARNs from the other modules are unknown at plan, so the policy documents of `lambda-http-api` and of the canary role are unknown in this example and `plan_iam` cannot read them there; `examples/lambda-http-api` and `examples/observability` carry that check (task 3.1). The plan must still succeed offline, which depends on variable validations being skipped for unknown values; task 2.8 confirms it.

### D8. Terraform tests

One file per requirement under `modules/observability/tests/`, named by the requirement slug (lowercase, each run of characters outside `a-z0-9` becomes `-`), one run per scenario named by the scenario slug with `-` turned into `_`. Every file starts with `mock_provider "aws" {}` then `mock_provider "archive" {}`, has a file-level `variables` block of valid greeter-http-dev values (`123456789012`, `eu-west-2`), and every run uses `command = plan`.

| File | Runs |
|---|---|
| `physical-names-are-inputs` | `names_are_applied_unchanged`, `empty_names_are_rejected`, `a_22_character_canary_name_is_rejected`, `a_canary_name_with_an_uppercase_letter_is_rejected`, `a_canary_name_with_a_space_is_rejected`, `window_alarm_names_that_would_break_a_composite_rule_are_rejected` |
| `paging-topic-is-encrypted-and-email-is-optional` | `the_topic_is_encrypted_with_the_given_key`, `no_email_means_no_subscription`, `an_email_creates_one_subscription`, `the_email_address_is_sensitive` |
| `api-alarms-notify-the-paging-topic` | `the_5xx_alarm_matches_the_template`, `the_latency_alarm_matches_the_template`, `thresholds_can_be_changed`, `both_alarms_notify_the_paging_topic_on_alarm_and_ok` |
| `burn-rate-alarms-page-through-composite-alarms` | `window_alarms_read_the_request_metric_of_this_stack`, `default_windows_and_thresholds_match_the_template`, `burn_inputs_change_thresholds_and_periods`, `window_alarms_have_no_actions`, `composite_alarms_combine_each_pair_and_notify_the_paging_topic` |
| `slo-dashboard-shows-the-four-slo-widgets` | `the_dashboard_is_named_after_the_stack`, `the_dashboard_body_matches_the_template`, `error_budget_and_latency_objective_come_from_inputs` |
| `canary-artifacts-bucket-is-encrypted-private-and-expiring` | `the_bucket_is_encrypted_with_the_given_key`, `all_public_access_is_blocked`, `objects_expire_after_30_days_by_default`, `the_expiry_can_be_changed`, `a_zero_day_expiry_is_rejected` |
| `canary-role-has-least-privilege-access` | `only_lambda_can_assume_the_role`, `the_policy_matches_the_template`, `the_plan_passes_the_iam_policy_rule` |
| `health-canary-runs-the-packaged-script-on-a-schedule` | `canary_defaults_match_the_template`, `canary_inputs_are_applied`, `the_canary_runs_the_packaged_script`, `the_base_url_comes_from_the_api_endpoint`, `the_success_alarm_treats_missing_data_as_breaching` |
| `region-account-and-stack-are-validated-and-outputs-are-exposed` | `an_invalid_region_is_rejected`, `an_invalid_account_id_is_rejected`, `an_invalid_stack_name_is_rejected`, `outputs_expose_the_topic_canary_dashboard_and_alarms` |

39 runs, one per scenario. `the_email_address_is_sensitive` asserts `issensitive(var.alarm_email)`. Computed attributes (`aws_sns_topic.paging.arn` and `aws_iam_role.canary.arn`) are set with run-level `override_resource` blocks with `override_during = plan` in the runs that assert them, as `lambda-http-api` does. Alarm actions, the composite rules and the canary's artifact location are built from known inputs or from the topic ARN. Validation runs use `expect_failures`; the burn threshold assertions compare with a tolerance (`abs(threshold - 0.0144) < 1e-12`), since a product of two decimal literals need not print as the literal. Policy assertions compare `jsondecode()` of the planned document with the expected object. The error message text of a validation cannot be asserted in a `terraform test`; its wording is checked in review against D1.

`the_plan_passes_the_iam_policy_rule` asserts the two properties of `policy/iam.rego` that the module controls (no `*` in an action; `"*"` as resource only with the allowlisted actions). The rule itself runs on `examples/observability`'s plan in `bin/check` and in task 3.1.

Fixtures, under `modules/observability/tests/fixtures/`: `canary-script.js` and `slo-dashboard-body.json` (D4, D6), both generated from the inventory.

### D9. Canary code at the Card 7 import

AWS does not return a canary's code, so the provider cannot read `zip_file` back, and after the import the state holds no value for it. At the Card 7 import the plan therefore shows one in-place update of `HealthCanary`: the module's zip is uploaded as the canary's code, and `start_canary` is set on a canary that is already running. This update is accepted. It re-uploads the same script and changes nothing else; the zero-change goal holds for every other resource.

The module SHALL NOT use `lifecycle { ignore_changes }` on `zip_file`, or on a source-hash argument if the provider has one (task 2.4 checks), to hide the update. Ignoring them would stop a change to `canary/index.js` from ever deploying through Terraform, and the plan would then show a canary that no longer matches its code. The hash in the zip file name (D6) stays, so a changed script changes the path and shows as an update.

Alternative considered: `ignore_changes = [zip_file]`, which gives a zero-change import plan. Rejected for the reason above.

## Security considerations

- **IAM.** No action contains `*`. The only `Resource "*"` statement holds `s3:ListAllMyBuckets` and `cloudwatch:PutMetricData`, which support no resource types and are in the `policy/iam.rego` allowlist. Log writes are limited to `/aws/lambda/cwsyn-*` in this region and account; S3 access to the one bucket; KMS to one key ARN. The trust policy names only `lambda.amazonaws.com`.
- **Always-on protections.** The topic and the bucket are encrypted with `kms_key_arn`, and the bucket blocks all public access. Neither has an input that turns it off.
- **No account data in modules.** Region, account, names and ARNs are inputs; `hcl_literals` checks the module code. The one literal ARN part is the partition `aws`.
- **Dependency.** `hashicorp/archive` is a new provider in the lock file. It is HashiCorp-published and used only on a file in the module. The version range is pinned in `versions.tf`.
- **Code execution.** The canary script runs with the canary role's permissions. It is moved unchanged from the template and is covered by a fixture comparison (D6), so a change to it shows in review.
- **Email.** `alarm_email` is personal data in plan and state. It is not an output, it defaults to empty, and it is a sensitive input so it does not appear in plan output or CI logs (S16). State still holds it.

### Security review

`.kiro/steering/security-review.md` walked against this change before implementation. Findings marked "code" have tasks in group 3 of tasks.md; their failing tests are in group 1.

| # | Checklist item | Finding | Disposition |
|---|---|---|---|
| S1 | IAM: `*` in Action, Resource `*` outside the allowlist | None. Resource `*` only on the two allowlisted actions. | Pass; `plan_iam` runs on `examples/observability` (task 3.1). |
| S2 | IAM scope | `logs:CreateLogGroup`, `CreateLogStream` and `PutLogEvents` are allowed on every `cwsyn-*` log group in the account, so a canary role can write to the logs of another canary. | Accepted: matches the live policy, and an import must not change it. |
| S3 | IAM scope | `s3:PutObject` and `GetObject` cover the whole artifacts bucket, and `kms:Decrypt` and `GenerateDataKey` the whole shared key, with no encryption-context condition. | Accepted: matches the live policy. Recorded for a change after Card 7. |
| S4 | Trust policy | Service principal only, no conditions, no wildcard. | Pass. |
| S5 | Can any input turn off encryption? | No. The topic key, the bucket SSE-KMS and the public access block are literals or `kms_key_arn`. | Pass; covered by the encryption scenarios. |
| S6 | Account ID, region or physical name hard-coded in `modules/` | None. | Pass; `hcl_literals` (task 3.2). |
| S7 | Workflow gains AWS credentials | No workflow changes. | Pass. |
| S8 | Every checkov skip justified inline and in design.md | See Checkov skips. | Pass once task 3.3 confirms. |
| S9 | Wave 1: tooling that sends traffic to a deployed stage must send `X-Greeter-Synthetic: true` and never target prod | The canary script sends `x-greeter-synthetic: true`, and the `Synthetic` dimension excludes it from the SLO metrics. The live prod stack runs this canary against prod, which this rule says tooling must not do. | Accepted: it is existing monitoring, moved unchanged. Reported so the user can decide whether the rule needs an exception for the health canary. |
| S10 | Telemetry: no raw guest names | The canary posts `canary guest <timestamp>`, not a real guest. Metrics carry dimensions only. | Pass. |
| S11 | New secrets, tokens, pinned actions | None added. | Not applicable. |
| S12 | Supply chain | New provider `hashicorp/archive`. | Accepted; version range pinned (task 2.1). |
| S13 | Input reflection, log injection | The canary script writes no input into logs; the module sets no log format. | Not applicable. |
| S14 | OWASP API Top 10 (the handler) | No handler in this change. | Not applicable. |
| S15 | Input injection | The four window alarm names are interpolated into the composite alarm rule `ALARM("<name>") AND ALARM("<name>")`. A name containing `"` could close the quoted name and add its own rule clauses. Policies, the dashboard body and the canary environment are built with `jsonencode()` or fixed formats, so they have no such path. | Code: the four window alarm names reject `"` and `\`. Scenario "Window alarm names that would break a composite rule are rejected". Tasks 1.2 and 3.6. |
| S16 | Telemetry and personal data | `alarm_email` is an email address, which is personal data. As a plain variable it prints in plan output in CI logs. | Code: `alarm_email` is `sensitive`, and the subscription `count` uses `nonsensitive()` on a boolean. Scenario "The email address is sensitive". Tasks 1.3 and 3.7. State still holds the value; that is accepted. |
| S17 | Dependency pinning | `.terraform.lock.hcl` is in `.gitignore`, so provider hashes are not committed for `hashicorp/archive` or any other provider; only the version range pins them. | Accepted: a repo-wide choice made before this change; changing it is a separate change. |
| S18 | Key policy scope | The key policy in `kms-key` lets `cloudwatch.amazonaws.com` call `kms:Decrypt` and `kms:GenerateDataKey*` on the key with no `aws:SourceAccount` or `aws:SourceArn` condition, so a CloudWatch alarm in another account could use the key if the topic allowed it. Alarm delivery to this topic needs that statement. | Accepted here: `kms-key` is outside this change and matches the live key policy. Recorded for a change after Card 7. |
| S19 | Canary load and trust | `schedule_expression` accepts any `rate()` or `cron()`, so a caller could run the canary every minute against a stage. The role's trust lets any Lambda execution in the account use it only with `iam:PassRole`, which this module does not grant. The bucket has no policy requiring TLS; adding one would change the adopted bucket. | Accepted: default route throttling (25 requests per second) is far above one canary run per minute, and the trust and bucket match the live resources. |

Post-implementation walk (task 3.5), against the implemented module and examples: S15 is closed by the `"` and `\` validation on the four window alarm names (task 3.6) and S16 by `sensitive = true` on `alarm_email` with `nonsensitive()` on the subscription `count` (task 3.7); both tests pass, and a plan with an email prints `(sensitive value)` for the endpoint. S1 and S6 are confirmed by `plan_iam` (the canary role policy is a known string in the `examples/observability` plan, 2 tests passed) and `hcl_literals` (task 3.1, 3.2); S8 by checkov (task 3.3). S5 holds: the topic key, the bucket's SSE-KMS and its public access block are read from no variable except `kms_key_arn`, and `data "archive_file"` is the only data source (task 3.4). The other rows are unchanged and no new finding appeared. S9 stands: the canary script sends `x-greeter-synthetic: true`, and the live prod stack runs it against prod.

### Checkov skips

The two skips the SAM template records on `CanaryArtifactsBucket` were expected, but checkov 3.4.14 does not report them for the Terraform resources, so they are not written. The conditional rows are checks that may fire on the new resource types because the live resources have that shape; a skip is written only for a check that checkov 3.x actually reports in task 3.3, with the reason below. Any other failure is fixed in the module, or shown to the user with a reason before a skip is written.

| Check | Resource | Inline reason (`#checkov:skip=<id>:<reason>`) | Why |
|---|---|---|---|
| CKV_AWS_18 | `aws_s3_bucket.artifacts` | Access logging on a throwaway canary-artifacts bucket would need a second logging bucket; not worth it for monitoring artifacts that already expire after 30 days | Did not fire; no skip written. Recorded in the SAM template. |
| CKV_AWS_21 | `aws_s3_bucket.artifacts` | Versioning disabled by design: canary artifacts are ephemeral (30-day lifecycle), and versioning only adds cost and clutter | Did not fire; no skip written. Recorded in the SAM template. |
| CKV_AWS_300 | `aws_s3_bucket_lifecycle_configuration.artifacts` | The live rule has no abort-incomplete-multipart-upload action, and adding one would change the adopted bucket; the canary uploads small objects | Fired; skip written inline in `main.tf`. |
| CKV2_AWS_62 | `aws_s3_bucket.artifacts` | No event notifications: nothing consumes artifact uploads | Did not fire; no skip written. |
| CKV_AWS_144 | `aws_s3_bucket.artifacts` | No cross-region replication: artifacts are ephemeral, regenerated every 5 minutes and expire after 30 days | Did not fire; no skip written. |
| CKV_AWS_290 | `aws_iam_role_policy.canary` | `cloudwatch:PutMetricData` and `s3:ListAllMyBuckets` support no resource types, so `"*"` is the narrowest resource; both are allowlisted in policy/iam.rego | Did not fire (passed); no skip written. |
| CKV_AWS_355 | `aws_iam_role_policy.canary` | Same as CKV_AWS_290 | Did not fire (passed); no skip written. |

Task 3.3 result (checkov 3.4.14, `checkov -d modules/observability --framework terraform --compact`): before the skip, 25 passed, 1 failed (CKV_AWS_300 on `aws_s3_bucket_lifecycle_configuration.artifacts`) and 0 skipped. With the inline skip: 25 passed, 0 failed, 1 skipped (CKV_AWS_300). No failure outside this table appeared.

## Risks / Trade-offs

- [`aws_synthetics_canary` does not read `zip_file` or `start_canary` back from AWS] → Accepted, see D9: after import, Card 7's plan shows one in-place update of the canary. The module does not hide it.
- [The inventory does not record the canary's other computed fields (retention periods, `artifact_s3_location` trailing slash, active tracing, memory)] → They are left to provider defaults, which equal the CloudFormation defaults. Card 7's plan confirms.
- [`14.4 * 0.001` is not guaranteed to print as `0.0144`] → The provider converts the number to a float64; the tests use a tolerance. If the real plan shows a different last digit, the fix is to round the product to six decimals, which keeps all four default thresholds exact.
- [The live topic key is assumed to be the bare key ID from `Ref`] → If the live topic holds the ARN, Card 7 shows one in-place update; the fix is to pass `var.kms_key_arn` unchanged. Not knowable from the inventory.
- [The bucket's lifecycle resource has `transition_default_minimum_object_size`, which the provider fills in] → Possible in-place diff in Card 7; recorded when seen.
- [The template parameters `AlarmEmail` and `CanaryScheduleExpression` are shown at their defaults] → The inventory records no deployed values; Card 7's plan confirms.
- [`archive_file` writes `.canary-<hash>.zip` into the module directory at plan time] → The file is git-ignored; mock tests do not create it.
- [`alarm_email` changes `count`] → A caller that sets the email after creation gets one new subscription, which must be confirmed by the recipient; that is the same as the template's condition.

## Migration Plan

New repository content only; nothing is deployed. Rollback is reverting the commit.
