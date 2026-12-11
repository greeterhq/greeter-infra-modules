# kms-key

One customer-managed KMS key for greeterHQ services. Key rotation is always on.
The key policy has exactly the three statements of `EncryptionKey` in the
greeter-http template: the account root administers the key, CloudWatch Logs in
`region` may use it for log groups in `account_id`, and CloudWatch alarms may
publish to topics encrypted with it.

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
| [aws_kms_key.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_account_id"></a> [account\_id](#input\_account\_id) | 12-digit ID of the AWS account that owns the key. Used for the root principal and the log-group encryption context. | `string` | n/a | yes |
| <a name="input_description"></a> [description](#input\_description) | Key description. Pass the existing key's description exactly when adopting it with an import block. | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | AWS region the key lives in. Scopes the CloudWatch Logs service principal and encryption context in the key policy. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the key. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_key_arn"></a> [key\_arn](#output\_key\_arn) | ARN of the KMS key. |
| <a name="output_key_id"></a> [key\_id](#output\_key\_id) | ID of the KMS key. |
<!-- END_TF_DOCS -->
