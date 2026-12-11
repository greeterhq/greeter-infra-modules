# dynamodb-counter

The greeting-counter DynamoDB table: string keys `PK` (hash) and `SK` (range),
on-demand billing, and TTL on `ttl_attribute` (default `expires_at`).
Point-in-time recovery and server-side encryption are always on. Deletion
protection defaults to on.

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
| [aws_dynamodb_table.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/dynamodb_table) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deletion_protection_enabled"></a> [deletion\_protection\_enabled](#input\_deletion\_protection\_enabled) | Whether the table has deletion protection. Defaults to true. | `bool` | `true` | no |
| <a name="input_table_name"></a> [table\_name](#input\_table\_name) | Physical name of the table. Pass the existing table's name exactly when adopting it with an import block. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the table. | `map(string)` | `{}` | no |
| <a name="input_ttl_attribute"></a> [ttl\_attribute](#input\_ttl\_attribute) | Name of the item attribute that holds the TTL expiry time (epoch seconds). | `string` | `"expires_at"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_table_arn"></a> [table\_arn](#output\_table\_arn) | ARN of the table. |
| <a name="output_table_name"></a> [table\_name](#output\_table\_name) | Name of the table. |
<!-- END_TF_DOCS -->
