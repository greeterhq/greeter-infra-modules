<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.10 |
| <a name="requirement_archive"></a> [archive](#requirement\_archive) | >= 2.4, < 3.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.0, < 7.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_archive"></a> [archive](#provider\_archive) | 2.8.1 |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_cloudwatch_composite_alarm.fast_burn_page](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_composite_alarm) | resource |
| [aws_cloudwatch_composite_alarm.slow_burn_ticket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_composite_alarm) | resource |
| [aws_cloudwatch_dashboard.slo](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_dashboard) | resource |
| [aws_cloudwatch_metric_alarm.canary_success](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.fast_burn_long](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.fast_burn_short](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.http_5xx](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.http_latency_p95](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.slow_burn_long](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_cloudwatch_metric_alarm.slow_burn_short](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_metric_alarm) | resource |
| [aws_iam_role.canary](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.canary](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_s3_bucket.artifacts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.artifacts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_public_access_block.artifacts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.artifacts](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_sns_topic.paging](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/sns_topic) | resource |
| [aws_sns_topic_subscription.email](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/sns_topic_subscription) | resource |
| [aws_synthetics_canary.health](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/synthetics_canary) | resource |
| [archive_file.canary](https://registry.terraform.io/providers/hashicorp/archive/latest/docs/data-sources/file) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_account_id"></a> [account\_id](#input\_account\_id) | 12-digit ID of the AWS account that owns the stack. Scopes the canary role's log group ARN. | `string` | n/a | yes |
| <a name="input_alarm_email"></a> [alarm\_email](#input\_alarm\_email) | Email address subscribed to the paging topic. Leave empty to create the topic with no subscription. It is personal data, so the variable is sensitive and stays out of plan output; the state still holds it. | `string` | `""` | no |
| <a name="input_api_endpoint"></a> [api\_endpoint](#input\_api\_endpoint) | Endpoint URL of the HTTP API. The canary reads it as GREETER\_BASE\_URL. | `string` | n/a | yes |
| <a name="input_api_id"></a> [api\_id](#input\_api\_id) | ID of the HTTP API that the 5xx and latency alarms and the latency widget read. | `string` | n/a | yes |
| <a name="input_artifact_expiration_days"></a> [artifact\_expiration\_days](#input\_artifact\_expiration\_days) | Number of days after which canary artifacts expire. | `number` | `30` | no |
| <a name="input_bucket_name"></a> [bucket\_name](#input\_bucket\_name) | Name of the canary artifacts bucket. | `string` | n/a | yes |
| <a name="input_canary_name"></a> [canary\_name](#input\_canary\_name) | Name of the Synthetics canary. CloudWatch Synthetics limits it to 21 characters. | `string` | n/a | yes |
| <a name="input_canary_role_name"></a> [canary\_role\_name](#input\_canary\_role\_name) | Name of the canary's IAM execution role. | `string` | n/a | yes |
| <a name="input_canary_success_alarm_name"></a> [canary\_success\_alarm\_name](#input\_canary\_success\_alarm\_name) | Name of the alarm on the canary's success percentage. | `string` | n/a | yes |
| <a name="input_dashboard_name"></a> [dashboard\_name](#input\_dashboard\_name) | Name of the SLO dashboard. Defaults to <stack\_name>-slo when null. | `string` | `null` | no |
| <a name="input_error_budget"></a> [error\_budget](#input\_error\_budget) | Error budget of the availability SLO, as a fraction of requests (0.001 is 99.9 percent availability). | `number` | `0.001` | no |
| <a name="input_fast_burn_long_alarm_name"></a> [fast\_burn\_long\_alarm\_name](#input\_fast\_burn\_long\_alarm\_name) | Name of the long-window fast-burn alarm (1 hour by default). | `string` | n/a | yes |
| <a name="input_fast_burn_long_period"></a> [fast\_burn\_long\_period](#input\_fast\_burn\_long\_period) | Period in seconds of the long fast-burn window. | `number` | `3600` | no |
| <a name="input_fast_burn_page_alarm_name"></a> [fast\_burn\_page\_alarm\_name](#input\_fast\_burn\_page\_alarm\_name) | Name of the composite alarm that pages when both fast-burn windows are in ALARM. | `string` | n/a | yes |
| <a name="input_fast_burn_rate"></a> [fast\_burn\_rate](#input\_fast\_burn\_rate) | Burn rate, as a multiple of the error budget, at which the fast-burn alarms fire. | `number` | `14.4` | no |
| <a name="input_fast_burn_short_alarm_name"></a> [fast\_burn\_short\_alarm\_name](#input\_fast\_burn\_short\_alarm\_name) | Name of the short-window fast-burn alarm (5 minutes by default). | `string` | n/a | yes |
| <a name="input_fast_burn_short_period"></a> [fast\_burn\_short\_period](#input\_fast\_burn\_short\_period) | Period in seconds of the short fast-burn window. | `number` | `300` | no |
| <a name="input_http_5xx_alarm_name"></a> [http\_5xx\_alarm\_name](#input\_http\_5xx\_alarm\_name) | Name of the HTTP API 5xx alarm. | `string` | n/a | yes |
| <a name="input_http_5xx_threshold"></a> [http\_5xx\_threshold](#input\_http\_5xx\_threshold) | The 5xx alarm fires when the average of the 5xx metric is above this value. | `number` | `0.05` | no |
| <a name="input_http_latency_p95_alarm_name"></a> [http\_latency\_p95\_alarm\_name](#input\_http\_latency\_p95\_alarm\_name) | Name of the HTTP API p95 latency alarm. | `string` | n/a | yes |
| <a name="input_kms_key_arn"></a> [kms\_key\_arn](#input\_kms\_key\_arn) | ARN of the KMS key that encrypts the paging topic and the canary artifacts bucket. The canary role is granted kms:GenerateDataKey and kms:Decrypt on it. | `string` | n/a | yes |
| <a name="input_latency_p95_threshold_ms"></a> [latency\_p95\_threshold\_ms](#input\_latency\_p95\_threshold\_ms) | The p95 latency alarm fires above this many milliseconds. It is also the latency objective on the SLO dashboard. | `number` | `300` | no |
| <a name="input_region"></a> [region](#input\_region) | AWS region of the stack. Scopes the canary role's log group ARN and the dashboard widgets. | `string` | n/a | yes |
| <a name="input_runtime_version"></a> [runtime\_version](#input\_runtime\_version) | CloudWatch Synthetics runtime version of the canary. | `string` | `"syn-nodejs-puppeteer-9.0"` | no |
| <a name="input_schedule_expression"></a> [schedule\_expression](#input\_schedule\_expression) | How often the canary runs, as a rate() or cron() expression. | `string` | `"rate(5 minutes)"` | no |
| <a name="input_slow_burn_long_alarm_name"></a> [slow\_burn\_long\_alarm\_name](#input\_slow\_burn\_long\_alarm\_name) | Name of the long-window slow-burn alarm (6 hours by default). | `string` | n/a | yes |
| <a name="input_slow_burn_long_period"></a> [slow\_burn\_long\_period](#input\_slow\_burn\_long\_period) | Period in seconds of the long slow-burn window. | `number` | `21600` | no |
| <a name="input_slow_burn_rate"></a> [slow\_burn\_rate](#input\_slow\_burn\_rate) | Burn rate, as a multiple of the error budget, at which the slow-burn alarms fire. | `number` | `6` | no |
| <a name="input_slow_burn_short_alarm_name"></a> [slow\_burn\_short\_alarm\_name](#input\_slow\_burn\_short\_alarm\_name) | Name of the short-window slow-burn alarm (30 minutes by default). | `string` | n/a | yes |
| <a name="input_slow_burn_short_period"></a> [slow\_burn\_short\_period](#input\_slow\_burn\_short\_period) | Period in seconds of the short slow-burn window. | `number` | `1800` | no |
| <a name="input_slow_burn_ticket_alarm_name"></a> [slow\_burn\_ticket\_alarm\_name](#input\_slow\_burn\_ticket\_alarm\_name) | Name of the composite alarm that raises a ticket when both slow-burn windows are in ALARM. | `string` | n/a | yes |
| <a name="input_stack_name"></a> [stack\_name](#input\_stack\_name) | Name of the stack. It is the Stack dimension of the request metrics, and the default dashboard name is <stack\_name>-slo. | `string` | n/a | yes |
| <a name="input_topic_display_name"></a> [topic\_display\_name](#input\_topic\_display\_name) | Display name of the paging topic. | `string` | `"greeter-http paging alarms"` | no |
| <a name="input_topic_name"></a> [topic\_name](#input\_topic\_name) | Name of the paging SNS topic. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_canary_name"></a> [canary\_name](#output\_canary\_name) | Name of the health canary. |
| <a name="output_canary_success_alarm_name"></a> [canary\_success\_alarm\_name](#output\_canary\_success\_alarm\_name) | Name of the alarm on the canary's success percentage. |
| <a name="output_dashboard_name"></a> [dashboard\_name](#output\_dashboard\_name) | Name of the SLO dashboard. |
| <a name="output_fast_burn_long_alarm_name"></a> [fast\_burn\_long\_alarm\_name](#output\_fast\_burn\_long\_alarm\_name) | Name of the long-window fast-burn alarm. |
| <a name="output_fast_burn_page_alarm_name"></a> [fast\_burn\_page\_alarm\_name](#output\_fast\_burn\_page\_alarm\_name) | Name of the composite alarm that pages on a fast burn. |
| <a name="output_fast_burn_short_alarm_name"></a> [fast\_burn\_short\_alarm\_name](#output\_fast\_burn\_short\_alarm\_name) | Name of the short-window fast-burn alarm. |
| <a name="output_http_5xx_alarm_name"></a> [http\_5xx\_alarm\_name](#output\_http\_5xx\_alarm\_name) | Name of the HTTP API 5xx alarm. |
| <a name="output_http_latency_p95_alarm_name"></a> [http\_latency\_p95\_alarm\_name](#output\_http\_latency\_p95\_alarm\_name) | Name of the HTTP API p95 latency alarm. |
| <a name="output_slow_burn_long_alarm_name"></a> [slow\_burn\_long\_alarm\_name](#output\_slow\_burn\_long\_alarm\_name) | Name of the long-window slow-burn alarm. |
| <a name="output_slow_burn_short_alarm_name"></a> [slow\_burn\_short\_alarm\_name](#output\_slow\_burn\_short\_alarm\_name) | Name of the short-window slow-burn alarm. |
| <a name="output_slow_burn_ticket_alarm_name"></a> [slow\_burn\_ticket\_alarm\_name](#output\_slow\_burn\_ticket\_alarm\_name) | Name of the composite alarm that raises a ticket on a slow burn. |
| <a name="output_topic_arn"></a> [topic\_arn](#output\_topic\_arn) | ARN of the paging topic. |
<!-- END_TF_DOCS -->