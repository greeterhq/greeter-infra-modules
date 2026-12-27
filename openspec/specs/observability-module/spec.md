# observability-module Specification

## Purpose
Defines the observability Terraform module: the paging topic and optional email subscription, the API and SLO burn-rate alarms, the SLO dashboard, and the health canary with its artifacts bucket, role and success alarm, with inputs that can describe the greeter-http resources in docs/inventory/ exactly so they can be imported without changes.

## Requirements

### Requirement: Physical names are inputs
The module SHALL take every physical name as an input and apply it unchanged: `topic_name`, `dashboard_name` (default `<stack_name>-slo`), `bucket_name`, `canary_role_name`, `canary_name` and one name input for each of the nine alarms. `canary_name` SHALL be at most 21 characters of lowercase letters, digits, hyphens and underscores. The names of the four window alarms SHALL NOT contain `"` or `\`.

#### Scenario: Names are applied unchanged
- **WHEN** the module is planned with `topic_name` `greeter-http-dev-PagingTopic-jyIxyqpFdQuo`, `bucket_name` `greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx`, `canary_role_name` `greeter-http-dev-CanaryRole-5TiEM3P8I6WB`, `canary_name` `greeter-http-dev`, `dashboard_name` `greeter-http-dev-slo` and the nine alarm names of the dev stack
- **THEN** the planned topic, bucket, role, canary, dashboard and each of the nine alarms carry exactly those names

#### Scenario: Empty names are rejected
- **WHEN** the module is planned with each of `topic_name`, `bucket_name`, `canary_role_name`, `canary_name`, `dashboard_name` and the nine alarm name inputs set to `""`
- **THEN** the plan fails validation of each of those fourteen inputs

#### Scenario: A 22-character canary name is rejected
- **WHEN** the module is planned with `canary_name` `greeter-http-stage-abc` (22 characters)
- **THEN** the plan fails validation of `canary_name`

#### Scenario: A canary name with an uppercase letter is rejected
- **WHEN** the module is planned with `canary_name` `Greeter-http`
- **THEN** the plan fails validation of `canary_name`

#### Scenario: A canary name with a space is rejected
- **WHEN** the module is planned with `canary_name` `greeter http`
- **THEN** the plan fails validation of `canary_name`

#### Scenario: Window alarm names that would break a composite rule are rejected
- **WHEN** the module is planned with each of `fast_burn_long_alarm_name`, `fast_burn_short_alarm_name`, `slow_burn_long_alarm_name` and `slow_burn_short_alarm_name` set to `a") OR ALARM("b`
- **THEN** the plan fails validation of each of those four inputs

### Requirement: Paging topic is encrypted and email is optional
The paging topic SHALL always be encrypted with `kms_key_arn`, with no input that turns encryption off; the topic's key setting is the key ID of that ARN, as CloudFormation stored it. A subscription with protocol `email` SHALL exist only when `alarm_email` is not empty. `alarm_email` SHALL be a sensitive input.

#### Scenario: The topic is encrypted with the given key
- **WHEN** the module is planned with `kms_key_arn` `arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1` and `topic_display_name` unset
- **THEN** the planned topic has KMS key `06ab9d34-f2a4-4ef9-a86c-a4db94d738a1` and display name `greeter-http paging alarms`

#### Scenario: No email means no subscription
- **WHEN** the module is planned without `alarm_email`
- **THEN** the plan contains no SNS subscription

#### Scenario: An email creates one subscription
- **WHEN** the module is planned with `alarm_email` `oncall@example.com`
- **THEN** the plan contains one subscription on the paging topic with protocol `email` and endpoint `oncall@example.com`

#### Scenario: The email address is sensitive
- **WHEN** the module is planned with `alarm_email` `oncall@example.com`
- **THEN** `alarm_email` is a sensitive value in the plan, and the subscription is still planned

### Requirement: API alarms notify the paging topic
The 5xx and p95 latency alarms SHALL read `AWS/ApiGateway` for the `ApiId` dimension `api_id`, with thresholds `http_5xx_threshold` (default 0.05) and `latency_p95_threshold_ms` (default 300), and SHALL notify the paging topic on ALARM and OK.

#### Scenario: The 5xx alarm matches the template
- **WHEN** the module is planned with `api_id` `q2ypn34esg` and default thresholds
- **THEN** the 5xx alarm reads metric `5xx` in `AWS/ApiGateway` with dimension `ApiId` `q2ypn34esg`, statistic `Average`, period 60, 5 evaluation periods, `GreaterThanThreshold` 0.05 and missing data `notBreaching`

#### Scenario: The latency alarm matches the template
- **WHEN** the module is planned with `api_id` `q2ypn34esg` and default thresholds
- **THEN** the latency alarm reads metric `Latency` in `AWS/ApiGateway` with dimension `ApiId` `q2ypn34esg`, extended statistic `p95`, period 60, 5 evaluation periods, `GreaterThanThreshold` 300 and missing data `notBreaching`

#### Scenario: Thresholds can be changed
- **WHEN** the module is planned with `http_5xx_threshold` 0.1 and `latency_p95_threshold_ms` 500
- **THEN** the 5xx alarm threshold is 0.1 and the latency alarm threshold is 500

#### Scenario: Both alarms notify the paging topic on ALARM and OK
- **WHEN** the module is planned with default inputs
- **THEN** each of the two alarms has the paging topic as its only alarm action and its only OK action

### Requirement: Burn-rate alarms page through composite alarms
Four burn-rate window alarms SHALL read `greeterHQ/greeter-http` `Requests` for this stack: 1h and 5m at 14.4x, 6h and 30m at 6x, against an error budget of 0.001, all inputs with those defaults, and SHALL have no actions. `FastBurnPageAlarm` and `SlowBurnTicketAlarm` SHALL be composite alarms over each pair of windows that notify the paging topic.

#### Scenario: Window alarms read the request metric of this stack
- **WHEN** the module is planned with `stack_name` `greeter-http-dev`
- **THEN** each window alarm has the metric queries `ratio` (expression `IF(total > 0, FILL(errors, 0) / total, 0)`), `errors` and `total` (statistic `Sum`, namespace `greeterHQ/greeter-http`, metric `Requests`), and `total` has dimensions `Service` `greeter-http`, `Stack` `greeter-http-dev` and `Synthetic` `false`, and `errors` adds `Outcome` `server_error`

#### Scenario: Default windows and thresholds match the template
- **WHEN** the module is planned with default burn inputs
- **THEN** the four alarms have periods 3600, 300, 21600 and 1800 and thresholds 0.0144, 0.0144, 0.006 and 0.006, each with 1 evaluation period, 1 datapoint to alarm, `GreaterThanThreshold` and missing data `notBreaching`

#### Scenario: Burn inputs change thresholds and periods
- **WHEN** the module is planned with `error_budget` 0.01, `fast_burn_rate` 10 and `fast_burn_long_period` 7200
- **THEN** the two fast alarms have threshold 0.1 and the long one has period 7200

#### Scenario: Window alarms have no actions
- **WHEN** the module is planned with default inputs
- **THEN** none of the four window alarms has an alarm, OK or insufficient-data action

#### Scenario: Composite alarms combine each pair and notify the paging topic
- **WHEN** the module is planned with the dev alarm names
- **THEN** `FastBurnPageAlarm` has rule `ALARM("greeter-http-dev-FastBurn1hAlarm-cReyXlUAWw8y") AND ALARM("greeter-http-dev-FastBurn5mAlarm-UrfF9guph3oY")`, `SlowBurnTicketAlarm` has the same form over the 6h and 30m alarms, and each has the paging topic as its only alarm and OK action

### Requirement: SLO dashboard shows the four SLO widgets
The SLO dashboard SHALL be named `<stack_name>-slo` unless `dashboard_name` is set, and SHALL hold four widgets: availability SLI, error budget remaining, burn rate and p95 latency. The error budget (`error_budget`) and the latency objective (`latency_p95_threshold_ms`) SHALL come from inputs.

#### Scenario: The dashboard is named after the stack
- **WHEN** the module is planned with `stack_name` `greeter-http-stage` and no `dashboard_name`
- **THEN** the dashboard is named `greeter-http-stage-slo`

#### Scenario: The dashboard body matches the template
- **WHEN** the module is planned with `region` `eu-west-2`, `stack_name` `greeter-http-dev`, `api_id` `q2ypn34esg` and default inputs
- **THEN** the dashboard body, decoded, equals the body in `greeter-http-dev.processed.json` after its `${AWS::Region}`, `${AWS::StackName}` and `${HttpApi}` substitutions, with four widgets titled `Availability SLI (28d)`, `Error budget remaining (28d)`, `Burn rate` and `Latency p95`

#### Scenario: Error budget and latency objective come from inputs
- **WHEN** the module is planned with `error_budget` 0.01 and `latency_p95_threshold_ms` 500
- **THEN** the budget expressions divide by 0.01, and the latency widget annotation has value 500 and label `Objective (500 ms)`

### Requirement: Canary artifacts bucket is encrypted, private and expiring
The canary artifacts bucket SHALL always be encrypted with `kms_key_arn` using SSE-KMS, SHALL block all public access, and SHALL expire objects after `artifact_expiration_days` (default 30). No input SHALL turn encryption or the public access block off.

#### Scenario: The bucket is encrypted with the given key
- **WHEN** the module is planned with `kms_key_arn` `arn:aws:kms:eu-west-2:123456789012:key/06ab9d34-f2a4-4ef9-a86c-a4db94d738a1`
- **THEN** the bucket's default encryption is `aws:kms` with that ARN

#### Scenario: All public access is blocked
- **WHEN** the module is planned with every optional input set to a non-default value
- **THEN** the bucket's public access block has block public ACLs, block public policy, ignore public ACLs and restrict public buckets all true

#### Scenario: Objects expire after 30 days by default
- **WHEN** the module is planned without `artifact_expiration_days`
- **THEN** the bucket has one enabled lifecycle rule `expire-canary-artifacts` that expires objects after 30 days

#### Scenario: The expiry can be changed
- **WHEN** the module is planned with `artifact_expiration_days` 7
- **THEN** the lifecycle rule expires objects after 7 days

#### Scenario: A zero-day expiry is rejected
- **WHEN** the module is planned with `artifact_expiration_days` 0
- **THEN** the plan fails validation of `artifact_expiration_days`

### Requirement: Canary role has least-privilege access
The canary role SHALL trust `lambda.amazonaws.com` only. Its policy SHALL allow `s3:PutObject`, `s3:GetObject` and `s3:GetBucketLocation` on the bucket, `s3:ListAllMyBuckets` on `*`, `cloudwatch:PutMetricData` on `*` only in the namespace `CloudWatchSynthetics`, log writes only to `/aws/lambda/cwsyn-*` in this region and account, and `kms:GenerateDataKey` and `kms:Decrypt` on `kms_key_arn`.

#### Scenario: Only Lambda can assume the role
- **WHEN** the module is planned with default inputs
- **THEN** the role's trust policy has one Allow statement for `sts:AssumeRole` with principal service `lambda.amazonaws.com` and nothing else

#### Scenario: The policy matches the template
- **WHEN** the module is planned with `region` `eu-west-2`, `account_id` `123456789012`, bucket `greeter-http-dev-canaryartifactsbucket-3swuyf1tkpnx` and a key ARN
- **THEN** the role policy `canary-permissions`, decoded, has five statements in this order: the three S3 actions on the bucket ARN and `<bucket ARN>/*`; `s3:ListAllMyBuckets` on `*`; `cloudwatch:PutMetricData` on `*` with the condition `StringEquals` `cloudwatch:namespace` `CloudWatchSynthetics`; `logs:CreateLogGroup`, `logs:CreateLogStream` and `logs:PutLogEvents` on `arn:aws:logs:eu-west-2:123456789012:log-group:/aws/lambda/cwsyn-*`; `kms:GenerateDataKey` and `kms:Decrypt` on the key ARN
- **AND** every action and resource is the template's, and the namespace condition is the one intended difference from the template

#### Scenario: The plan passes the IAM policy rule
- **WHEN** the module is planned with default inputs
- **THEN** no action in the policy contains `*`, and exactly two statements have Resource `*`: the first holds only `s3:ListAllMyBuckets`, and the second holds only `cloudwatch:PutMetricData` with the condition `StringEquals` `cloudwatch:namespace` `CloudWatchSynthetics`

### Requirement: Health canary runs the packaged script on a schedule
The canary SHALL run the script shipped in the module (the template's inline script, moved to a file) with handler `index.handler` on `schedule_expression` (default `rate(5 minutes)`) and `runtime_version` (default `syn-nodejs-puppeteer-9.0`), with `GREETER_BASE_URL` set from `api_endpoint`. `CanarySuccessAlarm` SHALL treat missing data as breaching.

#### Scenario: Canary defaults match the template
- **WHEN** the module is planned with default inputs
- **THEN** the canary has runtime `syn-nodejs-puppeteer-9.0`, handler `index.handler`, schedule `rate(5 minutes)`, run timeout 60 seconds, starts after creation, uses the module's role and has artifact location `s3://<bucket name>/canary`

#### Scenario: Canary inputs are applied
- **WHEN** the module is planned with `schedule_expression` `rate(10 minutes)` and `runtime_version` `syn-nodejs-puppeteer-10.0`
- **THEN** the canary has exactly that schedule and runtime

#### Scenario: The canary runs the packaged script
- **WHEN** the module is planned with default inputs
- **THEN** the canary's zip file is built from the module's script file, whose content equals the `Script` of `HealthCanary` in `greeter-http-dev.processed.json`, packaged as `nodejs/node_modules/index.js`

#### Scenario: The base URL comes from the API endpoint
- **WHEN** the module is planned with `api_endpoint` `https://q2ypn34esg.execute-api.eu-west-2.amazonaws.com`
- **THEN** the canary's environment variable `GREETER_BASE_URL` is that URL

#### Scenario: The success alarm treats missing data as breaching
- **WHEN** the module is planned with default inputs
- **THEN** the success alarm reads `CloudWatchSynthetics` `SuccessPercent` with dimension `CanaryName` set to the canary name, statistic `Average`, period 300, 1 evaluation period, `LessThanThreshold` 100 and missing data `breaching`, and notifies the paging topic on ALARM and OK

### Requirement: Region, account and stack are validated and outputs are exposed
`region`, `account_id` and `stack_name` SHALL be required inputs, each with validation whose error message says what is wrong. The module SHALL output `topic_arn`, `canary_name`, `dashboard_name` and the name of every alarm.

#### Scenario: An invalid region is rejected
- **WHEN** the module is planned with `region` `london`
- **THEN** the plan fails validation of `region`

#### Scenario: An invalid account ID is rejected
- **WHEN** the module is planned with `account_id` `12345`
- **THEN** the plan fails validation of `account_id`

#### Scenario: An invalid stack name is rejected
- **WHEN** the module is planned with `stack_name` `greeter http`
- **THEN** the plan fails validation of `stack_name`

#### Scenario: Outputs expose the topic, canary, dashboard and alarms
- **WHEN** the module is planned with the dev names and computed values set by overrides
- **THEN** the outputs `topic_arn`, `canary_name`, `dashboard_name` and the nine alarm name outputs equal the planned resources' ARN and names
