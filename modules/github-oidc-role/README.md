# github-oidc-role

One IAM role that GitHub Actions assumes through the account's existing OIDC
provider, plus one inline policy holding its permissions. The module does not
create the OIDC provider; pass its ARN as `oidc_provider_arn`.

The trust policy has a single statement: `sts:AssumeRoleWithWebIdentity` from
`oidc_provider_arn`, with `StringEquals` on `token.actions.githubusercontent.com:aud`
(`sts.amazonaws.com`) and on `token.actions.githubusercontent.com:sub`. One subject
is rendered as a string, several as a sorted list. No other condition operator is
used, and `subjects` rejects an empty list, a subject without the `repo:` prefix, and any
subject containing `*` or `${`.

Permissions come from `policy_json`, attached as one inline policy named
`policy_name`; no managed policy is attached. `policy_json` must be valid JSON and
must not have an `Allow` statement that uses `NotAction`. The plan is also checked
by the IAM policy rule in `policy/iam.rego`: no `*` in `Action`, and Resource `*`
only for allowlisted actions.

`path`, `description`, `tags`, `max_session_duration` and `permissions_boundary_arn`
default to the values of a role created with `aws iam create-role` and no options,
so an existing role can be adopted with `import` blocks without changes.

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
| [aws_iam_role.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_description"></a> [description](#input\_description) | Role description. None by default; pass the existing role's description exactly when adopting it with an import block. | `string` | `null` | no |
| <a name="input_max_session_duration"></a> [max\_session\_duration](#input\_max\_session\_duration) | Maximum session duration in seconds for the role. | `number` | `3600` | no |
| <a name="input_oidc_provider_arn"></a> [oidc\_provider\_arn](#input\_oidc\_provider\_arn) | ARN of the account's existing GitHub OIDC provider. The module trusts it and never creates it. | `string` | n/a | yes |
| <a name="input_path"></a> [path](#input\_path) | IAM path of the role. Pass the existing role's path exactly when adopting it with an import block. | `string` | `"/"` | no |
| <a name="input_permissions_boundary_arn"></a> [permissions\_boundary\_arn](#input\_permissions\_boundary\_arn) | ARN of the IAM policy used as the role's permissions boundary. None by default. | `string` | `null` | no |
| <a name="input_policy_json"></a> [policy\_json](#input\_policy\_json) | The role's permissions as an IAM policy document in JSON, attached as one inline policy. Build it with jsonencode(). | `string` | n/a | yes |
| <a name="input_policy_name"></a> [policy\_name](#input\_policy\_name) | Name of the inline policy on the role. Pass the existing policy's name exactly when adopting it with an import block. | `string` | n/a | yes |
| <a name="input_role_name"></a> [role\_name](#input\_role\_name) | Name of the IAM role. Pass the existing role's name exactly when adopting it with an import block. | `string` | n/a | yes |
| <a name="input_subjects"></a> [subjects](#input\_subjects) | GitHub OIDC subjects (the sub claim) allowed to assume the role, for example repo:<owner>/<repo>:ref:refs/heads/main. Matched exactly with StringEquals. | `list(string)` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the role. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_role_arn"></a> [role\_arn](#output\_role\_arn) | ARN of the IAM role. |
| <a name="output_role_name"></a> [role\_name](#output\_role\_name) | Name of the IAM role. |
<!-- END_TF_DOCS -->
