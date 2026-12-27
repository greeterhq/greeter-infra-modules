---
inclusion: fileMatch
fileMatchPattern: "**/*.tf"
---
# Terraform module rules (greeter-infra-modules)

- Every account-specific value is an input variable: account IDs, regions, names and ARNs. Modules hard-code none of them. Region and account literals may appear only under tests/ and examples/.
- Every physical name is an input, so Card 7 can adopt existing resources with import blocks. No name_prefix, no random names.
- Every variable has a type and a description. Anything with a format has a validation block with a clear error_message.
- Build policy documents with jsonencode(). Modules use no data sources: tests run against mock providers and examples plan offline.
- IAM identity policies: no "*" in Action. Resource "*" only for actions that support no resource types (the allowlist in policy/iam.rego). The exception is cloudwatch:PutMetricData: it is off the allowlist, and is allowed on "*" only with a StringEquals condition on cloudwatch:namespace.
- Properties that must always hold (DynamoDB PITR and SSE, KMS key rotation, log-group encryption, X-Ray active tracing) have no input that turns them off.
- terraform { required_version = ">= 1.10" } and aws ">= 6.0, < 7.0".
- Every OpenSpec scenario has one terraform test run (or one rego test) named after it. Tests use mock_provider "aws" and command = plan.
- Every checkov skip is inline (#checkov:skip=CKV_AWS_NNN:reason) and is listed in the change's design.md.
- Run terraform fmt. Keep each modules/*/README.md current with terraform-docs.
