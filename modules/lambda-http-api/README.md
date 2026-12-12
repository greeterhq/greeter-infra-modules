# lambda-http-api

One Lambda function behind an HTTP API, matching `GreeterFunction`, its execution
role and inline policies, its log group, `HttpApi`, the `$default` stage, the
access log group and the invoke permission in the greeter-http template. X-Ray
active tracing, environment-variable encryption and log-group encryption with
`kms_key_arn` are always on and have no input. Every physical name, the account
and the region are inputs, so existing resources can be adopted with import blocks.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.10 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.0, < 7.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_apigatewayv2_api.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_api) | resource |
| [aws_apigatewayv2_integration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_integration) | resource |
| [aws_apigatewayv2_route.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_route) | resource |
| [aws_apigatewayv2_stage.default](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_stage) | resource |
| [aws_cloudwatch_log_group.access](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_cloudwatch_log_group.function](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.data](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.tracing](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy_attachment.managed](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_lambda_function.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lambda_function) | resource |
| [aws_lambda_permission.api](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lambda_permission) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_access_log_format"></a> [access\_log\_format](#input\_access\_log\_format) | Access log format of the $default stage: a JSON object of $context variables that includes $context.requestId. Formats that log a body or $input are rejected. | `string` | `"{\"requestId\":\"$context.requestId\",\"ip\":\"$context.identity.sourceIp\", \"requestTime\":\"$context.requestTime\",\"httpMethod\":\"$context.httpMethod\", \"routeKey\":\"$context.routeKey\",\"status\":\"$context.status\", \"protocol\":\"$context.protocol\",\"responseLength\":\"$context.responseLength\", \"integrationLatency\":\"$context.integrationLatency\"}"` | no |
| <a name="input_access_log_group_name"></a> [access\_log\_group\_name](#input\_access\_log\_group\_name) | Name of the CloudWatch Logs group that receives the API's access logs. | `string` | n/a | yes |
| <a name="input_account_id"></a> [account\_id](#input\_account\_id) | 12-digit ID of the AWS account that owns the API. Used to build the invoke permission's source ARN. | `string` | n/a | yes |
| <a name="input_api_name"></a> [api\_name](#input\_api\_name) | Name of the HTTP API. | `string` | n/a | yes |
| <a name="input_api_tags"></a> [api\_tags](#input\_api\_tags) | Extra tags for the API and the stage only, merged over tags. | `map(string)` | `{}` | no |
| <a name="input_data_policy_name"></a> [data\_policy\_name](#input\_data\_policy\_name) | Name of the inline role policy that grants access to the table and the key. | `string` | n/a | yes |
| <a name="input_environment_variables"></a> [environment\_variables](#input\_environment\_variables) | Environment variables of the function, for configuration only. The values are stored in plaintext in the Terraform plan and state, so secrets do not belong here: keep them in AWS Secrets Manager or SSM Parameter Store and pass only their names or ARNs. | `map(string)` | `{}` | no |
| <a name="input_filename"></a> [filename](#input\_filename) | Path to the function's deployment package (zip). | `string` | n/a | yes |
| <a name="input_function_name"></a> [function\_name](#input\_function\_name) | Name of the Lambda function. The function log group is named /aws/lambda/<function\_name>. | `string` | n/a | yes |
| <a name="input_function_tags"></a> [function\_tags](#input\_function\_tags) | Extra tags for the function and the role only, merged over tags. | `map(string)` | `{}` | no |
| <a name="input_handler"></a> [handler](#input\_handler) | Function handler, for example lambda\_function.handler. | `string` | n/a | yes |
| <a name="input_kms_key_arn"></a> [kms\_key\_arn](#input\_kms\_key\_arn) | ARN of the KMS key that encrypts the function's environment variables and both log groups. The role is granted kms:Decrypt on it. | `string` | n/a | yes |
| <a name="input_layers"></a> [layers](#input\_layers) | Lambda layer version ARNs to attach to the function. Layer code runs with the role's credentials, so pass only layers you trust, pinned to a version. | `list(string)` | `[]` | no |
| <a name="input_managed_policy_arns"></a> [managed\_policy\_arns](#input\_managed\_policy\_arns) | AWS-managed policy ARNs to attach to the role. Include AWSLambdaBasicExecutionRole so the function can write its logs. | `list(string)` | n/a | yes |
| <a name="input_memory_size"></a> [memory\_size](#input\_memory\_size) | Function memory in MB. | `number` | `256` | no |
| <a name="input_region"></a> [region](#input\_region) | AWS region the API and function live in. Used to build the invoke permission's source ARN. | `string` | n/a | yes |
| <a name="input_retention_in_days"></a> [retention\_in\_days](#input\_retention\_in\_days) | Retention of both log groups, in days. | `number` | `14` | no |
| <a name="input_role_name"></a> [role\_name](#input\_role\_name) | Name of the function's IAM execution role. | `string` | n/a | yes |
| <a name="input_routes"></a> [routes](#input\_routes) | Route keys of the API, each "<METHOD> /<path>". Every route gets its own AWS\_PROXY integration to the function. | `list(string)` | <pre>[<br/>  "POST /greetings"<br/>]</pre> | no |
| <a name="input_runtime"></a> [runtime](#input\_runtime) | Lambda runtime identifier. | `string` | `"ruby3.3"` | no |
| <a name="input_source_code_hash"></a> [source\_code\_hash](#input\_source\_code\_hash) | Base64-encoded SHA-256 of the deployment package. | `string` | n/a | yes |
| <a name="input_statement_id"></a> [statement\_id](#input\_statement\_id) | Statement ID of the permission that lets the API invoke the function. | `string` | n/a | yes |
| <a name="input_table_arn"></a> [table\_arn](#input\_table\_arn) | ARN of the DynamoDB table the function reads and writes. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags for every taggable resource: the function, the role, both log groups, the API and the stage. | `map(string)` | `{}` | no |
| <a name="input_throttle_burst"></a> [throttle\_burst](#input\_throttle\_burst) | Default route throttling burst limit of the $default stage. | `number` | `50` | no |
| <a name="input_throttle_rate"></a> [throttle\_rate](#input\_throttle\_rate) | Default route throttling rate limit of the $default stage, in requests per second. | `number` | `25` | no |
| <a name="input_timeout"></a> [timeout](#input\_timeout) | Function timeout in seconds. | `number` | `10` | no |
| <a name="input_tracing_policy_name"></a> [tracing\_policy\_name](#input\_tracing\_policy\_name) | Name of the inline role policy that grants the X-Ray write actions. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_access_log_group_name"></a> [access\_log\_group\_name](#output\_access\_log\_group\_name) | Name of the API's access log group. |
| <a name="output_api_endpoint"></a> [api\_endpoint](#output\_api\_endpoint) | Endpoint URL of the HTTP API. |
| <a name="output_api_id"></a> [api\_id](#output\_api\_id) | ID of the HTTP API. |
| <a name="output_execution_arn"></a> [execution\_arn](#output\_execution\_arn) | Execution ARN of the HTTP API, the prefix of its invoke permission source ARNs. |
| <a name="output_function_arn"></a> [function\_arn](#output\_function\_arn) | ARN of the Lambda function. |
| <a name="output_function_log_group_name"></a> [function\_log\_group\_name](#output\_function\_log\_group\_name) | Name of the function's log group. |
| <a name="output_function_name"></a> [function\_name](#output\_function\_name) | Name of the Lambda function. |
| <a name="output_role_arn"></a> [role\_arn](#output\_role\_arn) | ARN of the function's execution role. |
| <a name="output_role_name"></a> [role\_name](#output\_role\_name) | Name of the function's execution role. |
<!-- END_TF_DOCS -->