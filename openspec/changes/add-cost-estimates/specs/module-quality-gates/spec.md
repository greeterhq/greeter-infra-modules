## MODIFIED Requirements

### Requirement: CI has no AWS access
A conftest policy over `.github/workflows/*.yml` SHALL deny `id-token: write` at any level, any use of `aws-actions/configure-aws-credentials`, any reference to a secret whose name contains `AWS`, and any `INFRACOST_CLI_AUTHENTICATION_TOKEN` reference outside the `Cost estimate` job of `cost.yml`. Each `examples/<name>` root module SHALL configure the aws provider with dummy credentials and the four skip flags in the scenarios, so `bin/check` plans it with no AWS account.

#### Scenario: OIDC token permission is denied
- **WHEN** a workflow grants `id-token: write` at workflow or job level
- **THEN** the policy denies it, naming the workflow file

#### Scenario: AWS credentials action is denied
- **WHEN** a workflow step uses `aws-actions/configure-aws-credentials` at any version
- **THEN** the policy denies it, naming the workflow file and the step

#### Scenario: AWS secret reference is denied
- **WHEN** a workflow references `${{ secrets.AWS_ACCESS_KEY_ID }}`
- **THEN** the policy denies it, naming the workflow file and the secret name

#### Scenario: Examples plan without an AWS account
- **WHEN** an `examples/<name>` aws provider block is checked
- **THEN** it sets dummy `access_key` and `secret_key` and sets `skip_credentials_validation`, `skip_requesting_account_id`, `skip_metadata_api_check` and `skip_region_validation` to true, and a provider block missing any of these is denied naming the example

#### Scenario: Infracost token in the cost job is allowed
- **WHEN** the `Cost estimate` job in `cost.yml` references `${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}`
- **THEN** the policy reports no denial for that reference

#### Scenario: Infracost token outside the cost job is denied
- **WHEN** a job other than `Cost estimate` in `cost.yml`, or any job in another workflow (including one named `Cost estimate`), references `${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}`
- **THEN** the policy denies it, naming the workflow file, the job and the secret name
