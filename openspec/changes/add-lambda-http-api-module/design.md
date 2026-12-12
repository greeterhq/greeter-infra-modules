# Design

## Context

See proposal.md for motivation. `modules/kms-key` and `modules/dynamodb-counter` exist, with tests, examples and the quality gates in `bin/check`. `.kiro/steering/terraform.md` sets the rules this design follows: every account-specific value and physical name is an input, policies are built with `jsonencode()`, there are no data sources, always-on properties (log-group encryption, X-Ray active tracing) have no off switch, `required_version = ">= 1.10"`, aws `">= 6.0, < 7.0"`, and checkov skips are inline and listed here.

The source of truth is `docs/inventory/`: the SAM template, the processed CloudFormation template of each stack (`greeter-http-{dev,prod}.processed.json`, byte-identical, checked with `cmp`) and each stack's resource list. Both stacks are in one account in `eu-west-2`. The resources this module describes are, per stack: `GreeterFunction`, `GreeterFunctionRole`, `GreeterFunctionPostGreetingPermission`, `GreeterFunctionLogGroup`, `HttpApiAccessLogGroup`, `HttpApi` and `HttpApiApiGatewayDefaultStage`. SAM defines the route and integration inside the `HttpApi` OpenAPI `Body`, so they have no logical ID of their own; API Gateway still holds them as separate route and integration objects.

## Goals / Non-Goals

**Goals:**
- With the right inputs, the module plans each resource above exactly as the inventory records it, so Card 7's import blocks plan no changes beyond the ones listed in D2.
- Every scenario in the spec has one `terraform test` run, planned against `mock_provider "aws" {}`.

**Non-Goals:**
- Import blocks, state, or any plan against AWS (Card 7).
- The KMS key and the table. Their ARNs are inputs; `kms-key` and `dynamodb-counter` create them.
- An authorizer, CORS, a custom domain, reserved concurrency, a DLQ or a VPC. None exist in the template.
- Building or uploading the function package. The caller passes `filename` and `source_code_hash`.

## Decisions

### D1. Module interface

Resources (all addresses are fixed; there is one instance of each unless stated):

| Address | Describes |
|---|---|
| `aws_iam_role.this` | `GreeterFunctionRole` |
| `aws_iam_role_policy.data` | inline policy `GreeterFunctionRolePolicy0` |
| `aws_iam_role_policy.tracing` | inline policy `GreeterFunctionRolePolicy1` |
| `aws_iam_role_policy_attachment.managed` (`for_each = toset(var.managed_policy_arns)`) | the role's `ManagedPolicyArns` |
| `aws_lambda_function.this` | `GreeterFunction` |
| `aws_cloudwatch_log_group.function` | `GreeterFunctionLogGroup` |
| `aws_cloudwatch_log_group.access` | `HttpApiAccessLogGroup` |
| `aws_apigatewayv2_api.this` | `HttpApi` |
| `aws_apigatewayv2_integration.this` (`for_each` over `routes`) | the AWS_PROXY integration SAM generated from the OpenAPI body |
| `aws_apigatewayv2_route.this` (`for_each` over `routes`) | the `POST /greetings` route SAM generated from the OpenAPI body |
| `aws_apigatewayv2_stage.default` | `HttpApiApiGatewayDefaultStage` |
| `aws_lambda_permission.api` | `GreeterFunctionPostGreetingPermission` |

Inline policies are separate `aws_iam_role_policy` resources, not the `inline_policy` block of `aws_iam_role`, and managed policies are `aws_iam_role_policy_attachment` resources, not `managed_policy_arns` on the role. Both role arguments are deprecated in the AWS provider, and separate resources give Card 7 one import ID each (`role:policy` and `role/arn`). `policy/iam.rego` already reads `aws_iam_role_policy`.

Inputs:

| Input | Type | Default | Validation (error message says what is wrong) |
|---|---|---|---|
| `region` | string | required | `^[a-z]{2}(-[a-z]+)+-[0-9]+$`, same message as kms-key |
| `account_id` | string | required | `^[0-9]{12}$`, "account_id must be a 12-digit AWS account ID" |
| `function_name` | string | required | `^[a-zA-Z0-9_-]{1,64}$` |
| `role_name` | string | required | `^[a-zA-Z0-9+=,.@_-]{1,64}$` |
| `data_policy_name` | string | required | `^[a-zA-Z0-9+=,.@_-]{1,128}$` |
| `tracing_policy_name` | string | required | `^[a-zA-Z0-9+=,.@_-]{1,128}$` |
| `api_name` | string | required | 1 to 128 characters, not blank |
| `access_log_group_name` | string | required | `^[a-zA-Z0-9_./#-]{1,512}$` |
| `statement_id` | string | required | `^[a-zA-Z0-9_-]{1,100}$` |
| `handler` | string | required | not blank |
| `runtime` | string | `"ruby3.3"` | not blank |
| `timeout` | number | `10` | whole number 1 to 900 |
| `memory_size` | number | `256` | whole number 128 to 10240 |
| `layers` | list(string) | `[]` | each a Lambda layer version ARN, `^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:layer:[a-zA-Z0-9_-]+:[0-9]+$` |
| `environment_variables` | map(string) | `{}` | none |
| `filename` | string | required | not blank |
| `source_code_hash` | string | required | base64 SHA-256, `^[A-Za-z0-9+/]{43}=$` |
| `kms_key_arn` | string | required | `^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$` |
| `table_arn` | string | required | `^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[a-zA-Z0-9_.-]{3,255}$` |
| `managed_policy_arns` | list(string) | required | each `^arn:aws[a-z-]*:iam::aws:policy/.+$` (AWS-managed only), and no policy whose name (the last path segment) starts with `AdministratorAccess` or `PowerUserAccess` or ends with `FullAccess` (security review S2) |
| `retention_in_days` | number | `14` | one of the 22 values in the spec |
| `routes` | list(string) | `["POST /greetings"]` | non-empty, distinct, each `^(GET\|POST\|PUT\|PATCH\|DELETE\|HEAD\|OPTIONS\|ANY) /[^ ]*$` |
| `throttle_burst` | number | `50` | whole number ≥ 0 |
| `throttle_rate` | number | `25` | ≥ 0 |
| `access_log_format` | string | the template format (D4) | D4 |
| `tags` | map(string) | `{}` | none |
| `function_tags` | map(string) | `{}` | none |
| `api_tags` | map(string) | `{}` | none |

Every name regex rejects `""`, which is what the spec's empty-name scenario checks. Error messages describe formats in words and never contain a region name or a 12-digit number, because `hcl_literals` scans every string in module code.

`managed_policy_arns` has no default. Without `AWSLambdaBasicExecutionRole` the function cannot write to its log group, so a caller must choose the list.

Tags: the function and the role get `merge(var.tags, var.function_tags)`; the API and the stage get `merge(var.tags, var.api_tags)`; both log groups get `var.tags` only. `merge` lets a key in `function_tags` or `api_tags` override the same key in `tags`. The other resources (inline policies, attachments, integrations, routes, the invoke permission) have no `tags` argument in the provider. Tests assert on `tags`, not `tags_all`, so provider `default_tags` do not affect them.

Fixed values (no input): tracing `mode = "Active"`; the function's `kms_key_arn = var.kms_key_arn` and both log groups' `kms_key_id = var.kms_key_arn`; `protocol_type = "HTTP"`; integration `integration_type = "AWS_PROXY"`, `integration_method = "POST"`, `integration_uri = aws_lambda_function.this.invoke_arn`, `payload_format_version = "2.0"`; route `target = "integrations/${...id}"`, `authorization_type = "NONE"`; stage `name = "$default"`, `auto_deploy = true`; function log group name `"/aws/lambda/${var.function_name}"`. The function `depends_on` the function log group and the managed policy attachments, so Lambda never creates an unencrypted log group of the same name first.

Policy documents, built with `jsonencode()` in the shape of the processed template (no `Sid`, `Action` as a list, `Resource` as a string):
- trust: `{Version = "2012-10-17", Statement = [{Effect = "Allow", Action = ["sts:AssumeRole"], Principal = {Service = ["lambda.amazonaws.com"]}}]}`
- data: two statements, `["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]` on `var.table_arn` and `["kms:Decrypt"]` on `var.kms_key_arn`
- tracing: one statement, `["xray:PutTraceSegments", "xray:PutSpans", "xray:PutSpansForIndexing"]` on `"*"`

Outputs: `function_name`, `function_arn`, `role_arn`, `role_name`, `api_id`, `api_endpoint`, `execution_arn` (the API's attribute), `function_log_group_name`, `access_log_group_name`.

Alternative considered for the inline policy names: one map input keyed by purpose. Rejected: two named strings match the other name inputs and give clearer validation errors.

### D2. Inventory check

Values from `greeter-http-dev.processed.json` (identical to prod) and the two resource lists. Template parameters (`RouteThrottleBurst`, `RouteThrottleRate`, `IdempotencyTtlSeconds`, `DynamoDbEndpoint`) are shown at their defaults; the inventory does not record the deployed parameter values, so Card 7's plan confirms them.

| Attribute | greeter-http-dev | greeter-http-prod | Module | Result |
|---|---|---|---|---|
| Function name | `greeter-http-dev-GreeterFunction-1InZLkwnskyH` | `greeter-http-prod-GreeterFunction-Uplk6xGT3iiH` | `function_name` | matches |
| Role name | `greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR` | `greeter-http-prod-GreeterFunctionRole-GVo2ITsadOWG` | `role_name` | matches |
| Inline policy names | `GreeterFunctionRolePolicy0`, `GreeterFunctionRolePolicy1` | same | `data_policy_name`, `tracing_policy_name` | matches |
| Permission statement ID | `greeter-http-dev-GreeterFunctionPostGreetingPermission-PAGq5ez8wSlg` | `greeter-http-prod-GreeterFunctionPostGreetingPermission-8lANZkHaQz9h` | `statement_id` | matches |
| Function log group | `/aws/lambda/greeter-http-dev-GreeterFunction-1InZLkwnskyH` | `/aws/lambda/greeter-http-prod-GreeterFunction-Uplk6xGT3iiH` | derived from `function_name` | matches |
| Access log group | `/aws/apigateway/greeter-http-dev-access` | `/aws/apigateway/greeter-http-prod-access` | `access_log_group_name` | matches |
| API ID | `q2ypn34esg` | `dhsuw1brrc` | import ID in Card 7, not an input | matches |
| API name | `greeter-http-dev` (`info.title` = stack name) | `greeter-http-prod` | `api_name` | matches |
| Stage | `$default`, `AutoDeploy: true` | same | literals | matches |
| Handler, runtime, timeout, memory | `lambda_function.handler`, `ruby3.3`, 10, 256 | same | `handler`; defaults | matches |
| Tracing | `TracingConfig.Mode: Active` | same | literal | matches |
| Env var key | `KmsKeyArn` = EncryptionKey ARN | same | `kms_key_arn` | matches |
| Layers | `arn:aws:lambda:eu-west-2:901920570463:layer:aws-otel-collector-amd64-ver-0-156-0:4` | same | `layers` | matches |
| Environment | 7 variables: `GREETER_TABLE_NAME`, `GREETER_IDEMPOTENCY_TTL_SECONDS` (`86400`), `GREETER_DYNAMODB_ENDPOINT` (`""`), `GREETER_STACK_NAME`, `OPENTELEMETRY_COLLECTOR_CONFIG_URI`, `OTEL_SERVICE_NAME`, `OTEL_EXPORTER_OTLP_ENDPOINT` | same, with prod table and stack names | `environment_variables` | matches |
| Architecture, package type | not set: `x86_64`, `Zip` | same | provider defaults | matches |
| Code | S3 object in the SAM bucket | same | `filename`, `source_code_hash` | see Risks |
| Trust policy | `lambda.amazonaws.com`, `sts:AssumeRole` | same | literal (D1) | matches |
| Managed policies | `AWSLambdaBasicExecutionRole`, `AWSXrayWriteOnlyAccess` | same | `managed_policy_arns` | matches |
| Inline policy statements | as in D1 | same | literals with `table_arn`, `kms_key_arn` | matches |
| Permission | `lambda:InvokeFunction`, `apigateway.amazonaws.com`, `arn:aws:execute-api:eu-west-2:<account>:<api id>/*/POST/greetings` | same | D3 | matches |
| Log group retention, key | 14, EncryptionKey ARN | same | `retention_in_days` default, `kms_key_arn` | matches |
| Route | `POST /greetings`, no authorizer | same | `routes` default, `authorization_type = "NONE"` | matches |
| Integration | `aws_proxy`, `POST`, `arn:aws:apigateway:eu-west-2:lambda:path/2015-03-31/functions/<function ARN>/invocations`, `2.0` | same | D1 literals; the function's `invoke_arn` has this form | matches |
| Route throttling | burst 50, rate 25 | same | `throttle_burst`, `throttle_rate` defaults | matches |
| Access log format | D4 string | same | `access_log_format` default | matches |
| Function and role tags | `lambda:createdBy=SAM` | same | `function_tags = { "lambda:createdBy" = "SAM" }`, `tags` unset | matches |
| API and stage tags | `httpapi:createdBy=SAM` | same | `api_tags = { "httpapi:createdBy" = "SAM" }`, `tags` unset | matches |
| Log group tags | none declared | none declared | `tags` unset | matches |

**SAM marker tags.** SAM adds `lambda:createdBy=SAM` to the function and role and `httpapi:createdBy=SAM` to the API and stage. Card 7 passes them through `function_tags` and `api_tags`, which reach only those four resources, so the import plans show no tag change. CloudFormation's `aws:cloudformation:*` tags are ignored by the provider.

### D3. Invoke permission source ARN

SAM creates one permission per route event, scoped to that route. The spec has one `statement_id` and a list of routes, and one permission statement holds one source ARN. The module therefore uses the narrowest ARN one statement can hold:
- one route: `arn:aws:execute-api:${var.region}:${var.account_id}:${aws_apigatewayv2_api.this.id}/*/<method>/<path>`, with method `ANY` written as `*` and each `{param}` or `{proxy+}` path segment written as `*`, as SAM does. For the default route this is SAM's ARN exactly.
- more than one route: the same prefix followed by `/*/*`.

The ARN is built from `region`, `account_id` and the API ID, as SAM's `Fn::Sub` builds it, rather than from the API's `execution_arn`. That keeps the two required inputs in use (tflint's `terraform_unused_declarations` rejects unused variables) and lets the tests set only the API ID with an override. The partition is the literal `aws`, which the steering rules allow because it is neither an account nor a region; GovCloud and China are out of scope.

Alternatives considered: one permission per route, which needs a map of statement IDs instead of the one `statement_id` the request names; and always `/*/*`, which changes the live source ARN and, because every `aws_lambda_permission` argument forces replacement, would delete and recreate the permission on import.

### D4. Access log format

The default of `access_log_format` is the processed template's `AccessLogSettings.Format`, byte for byte (the YAML `>-` folding joined the lines with single spaces):

```
{"requestId":"$context.requestId","ip":"$context.identity.sourceIp", "requestTime":"$context.requestTime","httpMethod":"$context.httpMethod", "routeKey":"$context.routeKey","status":"$context.status", "protocol":"$context.protocol","responseLength":"$context.responseLength", "integrationLatency":"$context.integrationLatency"}
```

It contains no `${` or `%{`, so it is written as an ordinary HCL string with escaped quotes. The validation rejects a value that:
- does not decode as a JSON object, or lacks `$context.requestId`;
- contains `$input` or the word `body` in any case. HTTP API access logs expose no body variable today, so this guards against a future variable or a copied REST API format; `responseLength` stays allowed because it holds a size, not content;
- references any `$context.` variable outside this allowlist (security review S10): `requestId`, `extendedRequestId`, `identity.sourceIp`, `requestTime`, `requestTimeEpoch`, `httpMethod`, `routeKey`, `status`, `protocol`, `responseLength`, `responseLatency`, `integrationLatency`, `integrationStatus`, `integration.status`, `integration.latency`, `integration.requestId`, `apiId` and `stage`. Every variable in the default is on the list. Values the client writes freely, such as `identity.userAgent`, `path` and `error.message`, are not: API Gateway writes them into the JSON line without escaping, so a crafted header could add or overwrite fields in the log. The check is `regexall("\\$context\\.[A-Za-z.]+", var.access_log_format)` with each match in the list.

### D5. Terraform tests

One file per requirement under `modules/lambda-http-api/tests/`, named by the slug rule (lowercase, each run of characters outside `a-z0-9` becomes `-`, trimmed), with one run per scenario named by the scenario slug with `-` turned into `_`. Every file starts with `mock_provider "aws" {}` and a file-level `variables` block holding valid greeter-http-dev values (with `123456789012` and `eu-west-2`), and every run uses `command = plan`.

| File | Runs |
|---|---|
| `physical-names-are-inputs.tftest.hcl` | `names_are_applied_unchanged`, `empty_names_are_rejected` |
| `function-configuration-with-active-tracing.tftest.hcl` | `defaults_match_the_template_globals`, `function_inputs_are_applied`, `tracing_is_always_active`, `out_of_range_timeout_and_memory_are_rejected` |
| `environment-variables-are-encrypted-with-the-given-key.tftest.hcl` | `the_function_uses_the_given_key`, `an_invalid_key_arn_is_rejected` |
| `execution-role-with-least-privilege-policies.tftest.hcl` | `only_lambda_can_assume_the_role`, `managed_policies_are_attached`, `data_policy_is_scoped_to_the_table_and_the_key`, `tracing_policy_allows_only_the_three_x_ray_write_actions`, `invalid_table_and_managed_policy_arns_are_rejected`, `broad_managed_policies_are_rejected` |
| `encrypted-log-groups-with-validated-retention.tftest.hcl` | `both_log_groups_are_encrypted_with_the_key`, `retention_defaults_to_14_days`, `retention_can_be_changed`, `unsupported_retention_is_rejected` |
| `http-api-routes-and-default-stage.tftest.hcl` | `the_default_route_is_post_greetings`, `each_route_has_a_proxy_integration_to_the_function`, `the_default_stage_auto_deploys_with_route_throttling`, `throttling_can_be_changed`, `access_logs_use_the_template_format_by_default`, `access_log_format_with_a_body_is_rejected`, `access_log_format_with_a_client_supplied_value_is_rejected`, `malformed_route_is_rejected` |
| `invoke-permission-scoped-to-this-api.tftest.hcl` | `a_single_route_scopes_the_permission_to_that_route`, `several_routes_scope_the_permission_to_the_api` |
| `region-account-tags-and-outputs.tftest.hcl` | `invalid_account_id_is_rejected`, `invalid_region_is_rejected`, `sam_marker_tags_are_reproduced`, `marker_tags_stay_off_the_log_groups_and_the_permission`, `function_and_api_tags_are_merged_over_the_common_tags`, `outputs_expose_the_function_role_api_and_log_groups` |

34 runs in total, one per scenario. `aws_lambda_permission` has no `tags` attribute, so `marker_tags_stay_off_the_log_groups_and_the_permission` cannot read tags from it. The run asserts that both log groups have no tags and that the permission is planned, and the permission's side of the scenario holds because the resource type cannot carry tags.

Computed attributes (`aws_iam_role.this.arn`, `aws_lambda_function.this.arn` and `invoke_arn`, `aws_cloudwatch_log_group.access.arn`, `aws_apigatewayv2_api.this.id`, `api_endpoint` and `execution_arn`, integration IDs) are unknown at plan under the mock provider. Runs that assert them use run-level `override_resource` blocks with `override_during = plan`, as `dynamodb-counter` does, so the file-level `mock_provider "aws" {}` stays empty. Validation runs use `expect_failures`; `empty_names_are_rejected` lists all seven name variables in one run. Policy assertions compare `jsondecode()` of the planned document with the expected object.

No fixture files are needed: `filename` is a path string the mock provider never reads, and `source_code_hash` is a low-entropy literal of the right shape (43 `A` characters and `=`), which Talisman does not read as a secret. If a fixture turns out to be needed, it goes in `modules/lambda-http-api/tests/fixtures/`.

### D6. Offline example

`examples/lambda-http-api` has `versions.tf` and `providers.tf` copied from `examples/kms-key` (dummy credentials and the four skip flags), and `main.tf` calling `../../modules/lambda-http-api` with literal values shaped like greeter-http-dev: account `123456789012`, region `eu-west-2`, names with an `EXAMPLE` suffix as `examples/dynamodb-counter` uses, literal `kms_key_arn` and `table_arn`, the template's layer ARN, environment variables and managed policy ARNs, the SAM marker tags through `function_tags` and `api_tags`, `filename = "lambda_function.zip"` and the D5 hash. It does not call `kms-key` or `dynamodb-counter`: their ARNs would be unknown at plan, and `plan_iam` cannot check a policy document that is unknown. It outputs `api_endpoint`.

The AWS provider reads `filename` only when it creates or updates the function, so `terraform plan` succeeds without the file. Task 2.6 confirms this; if the plan does need the file, implementation stops and asks the user rather than committing a binary.

## Security considerations

- **IAM.** No action contains `*`. The only `Resource "*"` is the tracing policy's three X-Ray actions, which support no resource types and are in the `policy/iam.rego` allowlist. DynamoDB access is three item actions on one table ARN; KMS access is `kms:Decrypt` on one key ARN. `managed_policy_arns` accepts only AWS-managed ARNs and rejects administrator, power-user and full-access policies (S2). The trust policy names only `lambda.amazonaws.com`. `plan_iam` checks the example's plan.
- **Invoke permission.** The principal is `apigateway.amazonaws.com`, and the source ARN is always under this API's ARN in the given account (D3), so no other API or account can invoke the function through it (CKV_AWS_364, CKV_AWS_301).
- **Always-on protections.** X-Ray active tracing, environment-variable encryption with `kms_key_arn`, and KMS encryption of both log groups are literals or required inputs with no input that turns them off. The tag inputs reach only tags.
- **Logging.** Access logs hold routing, status and latency metadata only; `access_log_format` rejects formats with a body, `$input` or a client-supplied `$context` value (D4), so API Gateway logs no guest name and no client-written text.
- **Abuse.** The route has no authorizer, as today; stage-level default route throttling (50 burst, 25 per second) is the backpressure control.
- **No account data in modules.** Region, account, names and ARNs are inputs; `hcl_literals` checks the module code.
- **Secrets.** `environment_variables` holds configuration, not secrets (table name, TTL, endpoint, OTel settings). CKV_AWS_45 checks the example values. Its description says secrets do not belong there (S15).

### Security review

`.kiro/steering/security-review.md` walked against this change before implementation (the base checklist, the Wave 1 additions and the Terraform additions). Findings marked "code" have tasks in group 3 of tasks.md; their failing tests are in group 1.

| # | Checklist item | Finding | Disposition |
|---|---|---|---|
| S1 | Terraform: `*` in Action, Resource `*` outside the allowlist | None. Resource `*` only on the three allowlisted X-Ray actions. | Pass; `plan_iam` checks the example (task 3.5). |
| S2 | IAM scope | `managed_policy_arns` accepted any AWS-managed policy, including `AdministratorAccess`. `plan_iam` reads no attachments, and CKV_AWS_274 looks at the role's `managed_policy_arns` argument, which this module does not use. | Code: validation rejects administrator, power-user and full-access policies (D1). Scenario "Broad managed policies are rejected". Task 3.1. |
| S3 | IAM scope | `AWSLambdaBasicExecutionRole` allows `logs:CreateLogGroup`, `CreateLogStream` and `PutLogEvents` on `*`, so the role can write to any log group in the account. `AWSXrayWriteOnlyAccess` repeats the tracing policy and adds sampling reads on `*`. | Accepted: both are attached to the live role, and an import must not change it. A scoped logging policy would be a separate change after Card 7. |
| S4 | IAM scope | `kms:Decrypt` on the shared key has no `kms:EncryptionContext:LambdaFunctionName` condition, so the role can decrypt any ciphertext under that key that it can obtain. | Accepted: matches the live policy (`GreeterFunctionRolePolicy0`). Recorded for a post-adoption change. |
| S5 | Trust policies: `StringEquals` on aud and sub, no `StringLike`, no wildcard subject | The trust policy is a service principal, not OIDC; it has no conditions and no wildcard. | Pass. |
| S6 | Can any input turn off encryption, PITR, key rotation, tracing or log encryption? | No. Tracing mode, the function's key and both log groups' keys are literals or the required `kms_key_arn`. `function_tags`, `api_tags` and `tags` only set tags. | Pass; covered by "Tracing is always active" and the encryption scenarios. |
| S7 | Account ID, region or physical name hard-coded in `modules/` | None. The only literal is the partition `aws` in the source ARN (D3). | Pass; `hcl_literals` (task 3.6). |
| S8 | Workflow gains AWS credentials, `id-token: write`, or a secret on a `pull_request` run | No workflow changes. | Pass. |
| S9 | Every checkov skip justified inline and listed in design.md | The table below lists them; conditional ones are added only if they fire. | Pass once task 3.4 confirms. |
| S10 | Log injection | `access_log_format` accepted any `$context` variable. Client-written values (`identity.userAgent`, `path`, `error.message`) are inserted into the JSON line unescaped, so a crafted header could forge or break log fields. | Code: `$context` allowlist (D4). Scenario "Access log format with a client-supplied value is rejected". Task 3.2. |
| S11 | Telemetry: no raw guest names in spans, metrics or logs | Access logs hold no body and, after S10, no client-written text. The `ip` field logs the client IP, which is personal data. | Accepted: the live format logs it, and retention is 14 days. Spans and app logs come from the function code, which is not in this repo. |
| S12 | OWASP API2, broken authentication | The route has no authorizer. | Accepted: CKV_AWS_309 skip; matches the live API. |
| S13 | OWASP API4, unrestricted resource consumption | Default route throttling 50 burst and 25 per second. No reserved concurrency. The inputs have no upper bound, but the account-level API Gateway limit still applies. | Accepted: CKV_AWS_115 skip. |
| S14 | Supply chain (dependency confusion) | `layers` accepts a layer from any account, and layer code runs with the role's credentials. Layer versions cannot be changed after publishing, so a versioned ARN pins the code. The example uses the AWS-published ADOT collector layer. The module has no package dependency on greeter-core. | Accepted: choosing a layer is the caller's decision. |
| S15 | New secrets | `environment_variables` is stored in plaintext in the plan and state, and nothing stops a caller passing a secret. | Code: the variable description says secrets do not belong there and names Secrets Manager or SSM as the place for them. Task 3.3. |
| S16 | Input reflection, error leakage (base checklist) | The handler is not in this repo; the module sets no gateway responses. | Not applicable. |
| S17 | Wave 1: traffic to a deployed stage, tokens, pinned actions, event payloads | This change adds no tooling, tokens, actions or workflow inputs. | Not applicable. |

Post-implementation walk (task 3.7), against the implemented module and example: S2 is closed by the second `managed_policy_arns` validation (task 3.1), S10 by the `$context` allowlist validation on `access_log_format` (task 3.2) and S15 by the `environment_variables` description (task 3.3); their tests pass. S1 and S7 are confirmed by `plan_iam` and `hcl_literals` (tasks 3.5 and 3.6), and S9 by checkov (task 3.4: every skip is inline and in the table below). The other rows are unchanged, and no new finding appeared.

### Checkov skips

The three skips the SAM template records on `GreeterFunction` are expected. The others below are checks that apply to the new resource types and that the live resources fail by design; each is justified here. Task 3.4 runs checkov 3.4.14 on the implemented module and confirms which of these fire. A skip that does not fire is not added. Any failure not in this table is fixed in the module, or added here with a reason and shown to the user, before a skip is written.

| Check | Resource | Inline reason (`#checkov:skip=<id>:<reason>`) | Why |
|---|---|---|---|
| CKV_AWS_117 | `aws_lambda_function.this` | Not in a VPC by design: the function only calls DynamoDB over the public AWS endpoint, and a VPC adds cold-start latency and NAT cost with no security gain | Recorded in the SAM template. |
| CKV_AWS_116 | `aws_lambda_function.this` | No DLQ: API Gateway invokes the function synchronously, DLQs apply only to async invocations, and failures return to the caller as HTTP 5xx | Recorded in the SAM template. |
| CKV_AWS_115 | `aws_lambda_function.this` | No reserved concurrency: backpressure is the API Gateway stage throttle, a deliberate design choice | Recorded in the SAM template. |
| CKV_AWS_272 | `aws_lambda_function.this` | No code signing: the live function has no code-signing config and the SAM build produces unsigned packages | Adding a code-signing config needs a Signer profile and a signed-artifact pipeline that do not exist, and would change the live function on import. Expected to fire; the template predates the Terraform check. |
| CKV_AWS_338 | `aws_cloudwatch_log_group.function`, `aws_cloudwatch_log_group.access` | 14-day retention matches the live log groups; the logs hold request metadata, not records that need a year's retention | Default 14 is the live value. A caller can raise `retention_in_days`, but checkov reads the default. Expected to fire on both groups. |
| CKV_AWS_309 | `aws_apigatewayv2_route.this` | Public greeting endpoint: the live route has no authorizer, and abuse is limited by stage throttling | Adding an authorizer changes the API contract for every client. Expected to fire. |
| CKV_AWS_290 | `aws_iam_role_policy.tracing` | X-Ray write actions support no resource types, so Resource "*" is the narrowest possible; accepted in the template and allowlisted in policy/iam.rego | May fire because the X-Ray actions are writes with `Resource "*"`. Skip only if it does. Task 3.4: did not fire (passed on `aws_iam_role_policy.tracing`), so no skip was added. |

Task 3.4 result (checkov 3.4.14, `checkov -d modules/lambda-http-api --framework terraform --compact`): before the conditional skips, 32 passed, 4 failed (CKV_AWS_338 on both log groups, CKV_AWS_272, CKV_AWS_309) and 3 skipped (CKV_AWS_115, 116, 117). With the inline skips for the checks that fired: 32 passed, 0 failed, 7 skipped (CKV_AWS_115, CKV_AWS_116, CKV_AWS_117, CKV_AWS_272, CKV_AWS_338 twice, CKV_AWS_309). No failure outside this table appeared.

## Risks / Trade-offs

- [The live code is an S3 object; the module takes a local `filename`] → The provider sets `source_code_hash` from the live `CodeSha256` on import. Card 7 passes the hash of the deployed package to plan no code change, or accepts one code update.
- [CloudFormation's `GetAtt LogGroup.Arn` ends in `:*`, the provider's log group `arn` does not] → If API Gateway stored the `:*` form as the stage's access log destination, Card 7 sees one in-place update to the stage's `destination_arn`. Not knowable from the inventory; Card 7 records it if it appears.
- [The inventory records template parameters, not deployed values] → Throttling, TTL and endpoint are shown at their defaults in D2. Card 7's plan confirms them.
- [With several routes the permission widens to `/*/*`] → Still limited to this API in this account. A caller that needs per-route permissions needs a later change with per-route statement IDs.
- [`managed_policy_arns` duplicates X-Ray access already in the tracing policy] → Kept because the live role has both.
- [Computed values are only checked through test overrides] → The overrides set the same values the real provider returns in the same shapes; Card 7's real plan is the end-to-end check.

## Migration Plan

New repository content only; nothing is deployed. Rollback is reverting the commit.
