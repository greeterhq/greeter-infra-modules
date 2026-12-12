# lambda-http-api-module Specification

## Purpose
Defines the lambda-http-api Terraform module: the greeter function, its execution role and invoke permission, its two encrypted log groups, and the HTTP API with its stage, routes and integrations, with inputs that can describe the greeter-http resources in docs/inventory/ exactly so they can be imported without changes.

## Requirements

### Requirement: Physical names are inputs
The module SHALL take every physical name as an input and apply it unchanged, with no prefix or generated suffix: `function_name`, `role_name`, `data_policy_name`, `tracing_policy_name`, `api_name`, `access_log_group_name` and `statement_id`. The function log group SHALL be named `/aws/lambda/<function_name>`. Validation SHALL reject an empty value for each name input.

#### Scenario: Names are applied unchanged
- **WHEN** the module is planned with `function_name` `greeter-http-dev-GreeterFunction-1InZLkwnskyH`, `role_name` `greeter-http-dev-GreeterFunctionRole-ZAinWKjFy4GR`, `data_policy_name` `GreeterFunctionRolePolicy0`, `tracing_policy_name` `GreeterFunctionRolePolicy1`, `api_name` `greeter-http-dev`, `access_log_group_name` `/aws/apigateway/greeter-http-dev-access` and `statement_id` `greeter-http-dev-GreeterFunctionPostGreetingPermission-PAGq5ez8wSlg`
- **THEN** the planned function, role, both inline policies, API, access log group and invoke permission carry exactly those names, and the function log group is named `/aws/lambda/greeter-http-dev-GreeterFunction-1InZLkwnskyH`

#### Scenario: Empty names are rejected
- **WHEN** the module is planned with each of `function_name`, `role_name`, `data_policy_name`, `tracing_policy_name`, `api_name`, `access_log_group_name` and `statement_id` set to `""`
- **THEN** the plan fails validation of each of those seven inputs

### Requirement: Function configuration with active tracing
The module SHALL create one Lambda function that uses the module's execution role and takes `handler`, `runtime` (default `ruby3.3`), `timeout` (default 10, 1 to 900), `memory_size` (default 256, 128 to 10240), `layers` (default none), `environment_variables` (default none), `filename` and `source_code_hash` from inputs. Its tracing mode SHALL always be `Active`, with no input that changes it.

#### Scenario: Defaults match the template globals
- **WHEN** the module is planned without `runtime`, `timeout` or `memory_size`
- **THEN** the planned function has runtime `ruby3.3`, timeout 10 and memory size 256

#### Scenario: Function inputs are applied
- **WHEN** the module is planned with `handler` `lambda_function.handler`, `runtime` `ruby3.4`, `timeout` 20, `memory_size` 512, one layer ARN, two environment variables, a `filename` and a `source_code_hash`
- **THEN** the planned function has exactly those values and its role is the module's execution role

#### Scenario: Tracing is always active
- **WHEN** the module is planned with every optional input set to a non-default value
- **THEN** the planned function has tracing mode `Active`

#### Scenario: Out-of-range timeout and memory are rejected
- **WHEN** the module is planned with `timeout` 0 and `memory_size` 64
- **THEN** the plan fails validation of `timeout` and `memory_size`

### Requirement: Environment variables are encrypted with the given key
The function's environment variables SHALL always be encrypted with `kms_key_arn`, a required input with no default whose validation rejects any value that is not a KMS key ARN. No input SHALL leave the function without that key.

#### Scenario: The function uses the given key
- **WHEN** the module is planned with `kms_key_arn` `arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1` and no environment variables
- **THEN** the planned function's KMS key ARN is that ARN

#### Scenario: An invalid key ARN is rejected
- **WHEN** the module is planned with `kms_key_arn` `alias/greeter-http`
- **THEN** the plan fails validation of `kms_key_arn`

### Requirement: Execution role with least-privilege policies
The role SHALL trust only `lambda.amazonaws.com` and attach each AWS-managed policy in `managed_policy_arns`, rejecting administrator, power-user and full-access policies. Inline policy `data_policy_name` SHALL allow DynamoDB `GetItem`, `PutItem` and `UpdateItem` on `table_arn`, and `kms:Decrypt` on `kms_key_arn`. Inline policy `tracing_policy_name` SHALL allow X-Ray `PutTraceSegments`, `PutSpans` and `PutSpansForIndexing` on `*`. The example's plan SHALL pass the IAM wildcard policy.

#### Scenario: Only Lambda can assume the role
- **WHEN** the module is planned
- **THEN** the decoded trust policy has version `2012-10-17` and one statement allowing service principal `lambda.amazonaws.com` action `sts:AssumeRole`, with no other principal

#### Scenario: Managed policies are attached
- **WHEN** the module is planned with `managed_policy_arns` `arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole` and `arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess`
- **THEN** the plan attaches exactly those two policies to the role

#### Scenario: Data policy is scoped to the table and the key
- **WHEN** the module is planned with a `table_arn` and a `kms_key_arn`
- **THEN** the decoded `data_policy_name` policy has exactly two statements: the three DynamoDB actions on `table_arn`, and `kms:Decrypt` on `kms_key_arn`

#### Scenario: Tracing policy allows only the three X-Ray write actions
- **WHEN** the module is planned
- **THEN** the decoded `tracing_policy_name` policy has exactly one statement, allowing `xray:PutTraceSegments`, `xray:PutSpans` and `xray:PutSpansForIndexing` on `*`

#### Scenario: Invalid table and managed policy ARNs are rejected
- **WHEN** the module is planned with `table_arn` `GreetingsTable` and a `managed_policy_arns` entry that is a customer-managed policy ARN
- **THEN** the plan fails validation of `table_arn` and `managed_policy_arns`

#### Scenario: Broad managed policies are rejected
- **WHEN** the module is planned with `managed_policy_arns` holding `arn:aws:iam::aws:policy/AdministratorAccess`
- **THEN** the plan fails validation of `managed_policy_arns`

### Requirement: Encrypted log groups with validated retention
The module SHALL create the function log group and the `access_log_group_name` log group, both always encrypted with `kms_key_arn`, with no input that turns encryption off. Both SHALL use `retention_in_days` (default 14), whose validation SHALL accept only the retention values CloudWatch Logs accepts: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 and 3653.

#### Scenario: Both log groups are encrypted with the key
- **WHEN** the module is planned with a `kms_key_arn`
- **THEN** both planned log groups have that ARN as their KMS key

#### Scenario: Retention defaults to 14 days
- **WHEN** the module is planned without `retention_in_days`
- **THEN** both planned log groups retain logs for 14 days

#### Scenario: Retention can be changed
- **WHEN** the module is planned with `retention_in_days` 30
- **THEN** both planned log groups retain logs for 30 days

#### Scenario: Unsupported retention is rejected
- **WHEN** the module is planned with `retention_in_days` 0
- **THEN** the plan fails validation of `retention_in_days`

### Requirement: HTTP API, routes and default stage
The module SHALL create one HTTP API named `api_name` with one route per entry in `routes` (default `["POST /greetings"]`), each with an AWS_PROXY integration to the function using payload format 2.0, and a `$default` stage with auto-deploy, default route throttling (`throttle_burst` default 50, `throttle_rate` default 25) and access logging to the access log group. `access_log_format` SHALL default to the template's format and SHALL reject a format that logs a body or a client-supplied value.

#### Scenario: The default route is POST /greetings
- **WHEN** the module is planned without `routes`
- **THEN** the plan has one route, `POST /greetings`, on an API with protocol `HTTP`

#### Scenario: Each route has a proxy integration to the function
- **WHEN** the module is planned with `routes` `["POST /greetings", "GET /greetings"]`
- **THEN** the plan has two routes, each targeting its own integration of type `AWS_PROXY`, method `POST`, payload format version `2.0` and the function's invoke ARN as its URI

#### Scenario: The default stage auto-deploys with route throttling
- **WHEN** the module is planned without `throttle_burst` or `throttle_rate`
- **THEN** the planned stage is named `$default`, has auto-deploy on, and its default route settings have burst limit 50 and rate limit 25

#### Scenario: Throttling can be changed
- **WHEN** the module is planned with `throttle_burst` 100 and `throttle_rate` 40
- **THEN** the planned stage's default route settings have burst limit 100 and rate limit 40

#### Scenario: Access logs use the template format by default
- **WHEN** the module is planned without `access_log_format`
- **THEN** the stage's access log destination is the access log group's ARN and its format is exactly the `AccessLogSettings.Format` string of `HttpApiApiGatewayDefaultStage` in docs/inventory/greeter-http-dev.processed.json

#### Scenario: Access log format with a body is rejected
- **WHEN** the module is planned with an `access_log_format` that contains `$input.body`
- **THEN** the plan fails validation of `access_log_format`

#### Scenario: Access log format with a client-supplied value is rejected
- **WHEN** the module is planned with an `access_log_format` that adds `"userAgent":"$context.identity.userAgent"` to the template's format
- **THEN** the plan fails validation of `access_log_format`

#### Scenario: Malformed route is rejected
- **WHEN** the module is planned with `routes` `["greetings"]`
- **THEN** the plan fails validation of `routes`

### Requirement: Invoke permission scoped to this API
The module SHALL create one Lambda permission, with statement ID `statement_id`, that lets principal `apigateway.amazonaws.com` perform `lambda:InvokeFunction` on the function only from this API's execution ARN. With one route, the source ARN SHALL be `<execution ARN>/*/<method>/<path>` of that route, as SAM generates it. With more than one route, it SHALL be `<execution ARN>/*/*`.

#### Scenario: A single route scopes the permission to that route
- **WHEN** the module is planned with `region` `eu-west-2`, `account_id` `123456789012`, the default `routes` and an API whose ID is `q2ypn34esg`
- **THEN** the planned permission has principal `apigateway.amazonaws.com`, action `lambda:InvokeFunction`, the function's name, and source ARN `arn:aws:execute-api:eu-west-2:123456789012:q2ypn34esg/*/POST/greetings`

#### Scenario: Several routes scope the permission to the API
- **WHEN** the module is planned with `region` `eu-west-2`, `account_id` `123456789012`, `routes` `["POST /greetings", "GET /greetings"]` and an API whose ID is `q2ypn34esg`
- **THEN** the planned permission's source ARN is `arn:aws:execute-api:eu-west-2:123456789012:q2ypn34esg/*/*`

### Requirement: Region, account, tags and outputs
`region` and `account_id` SHALL be required inputs whose validation errors say what is wrong. `function_tags` SHALL be merged over `tags` on the function and its role, and `api_tags` over `tags` on the API and its stage; both default to none and no other resource gets them. The module SHALL output `function_name`, `function_arn`, `role_arn`, `role_name`, `api_id`, `api_endpoint`, `execution_arn`, `function_log_group_name` and `access_log_group_name`.

#### Scenario: Invalid account ID is rejected
- **WHEN** the module is planned with `account_id` `12345`
- **THEN** the plan fails validation of `account_id`

#### Scenario: Invalid region is rejected
- **WHEN** the module is planned with `region` `EU West 2`
- **THEN** the plan fails validation of `region`

#### Scenario: SAM marker tags are reproduced
- **WHEN** the module is planned with no `tags`, `function_tags` `{ "lambda:createdBy" = "SAM" }` and `api_tags` `{ "httpapi:createdBy" = "SAM" }`
- **THEN** the function and the role have exactly the tags `{ "lambda:createdBy" = "SAM" }`, and the API and the `$default` stage have exactly the tags `{ "httpapi:createdBy" = "SAM" }`

#### Scenario: Marker tags stay off the log groups and the permission
- **WHEN** the module is planned with no `tags`, `function_tags` `{ "lambda:createdBy" = "SAM" }` and `api_tags` `{ "httpapi:createdBy" = "SAM" }`
- **THEN** neither log group has any tag, and the invoke permission carries no tag

#### Scenario: Function and API tags are merged over the common tags
- **WHEN** the module is planned with `tags` `{ service = "greeter-http", owner = "platform" }`, `function_tags` `{ owner = "greeter" }` and `api_tags` `{ "httpapi:createdBy" = "SAM" }`
- **THEN** the function and role have tags `{ service = "greeter-http", owner = "greeter" }`, the API and stage have `{ service = "greeter-http", owner = "platform", "httpapi:createdBy" = "SAM" }`, and both log groups have exactly `tags`

#### Scenario: Outputs expose the function, role, API and log groups
- **WHEN** the module is planned with known names and with the function ARN, role ARN, API ID, API endpoint and execution ARN set by plan-time overrides
- **THEN** the nine outputs equal the corresponding names and overridden values
