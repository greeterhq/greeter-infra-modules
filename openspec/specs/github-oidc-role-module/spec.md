# github-oidc-role-module Specification

## Purpose
Defines the github-oidc-role Terraform module: one IAM role that GitHub Actions assumes through an existing OIDC provider, trusted only for named repository subjects, with permissions held as one inline policy, so a hand-made role can be imported without changes.

## Requirements

### Requirement: Trust policy allows only GitHub OIDC web identity
The trust policy SHALL have one Allow statement: principal Federated `oidc_provider_arn` (a required input validated as an IAM OIDC provider ARN), action `sts:AssumeRoleWithWebIdentity`, and a `StringEquals` condition on `token.actions.githubusercontent.com:aud` = `sts.amazonaws.com` and `token.actions.githubusercontent.com:sub` = `subjects` (a string for one subject, else a list). It SHALL NOT use `StringLike`. The module SHALL NOT create an OIDC provider.

#### Scenario: Trust policy has one web identity statement
- **WHEN** the module is planned with `oidc_provider_arn` `arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com` and one subject
- **THEN** the decoded trust policy has version `2012-10-17` and exactly one statement, Allow, principal Federated that ARN, action `sts:AssumeRoleWithWebIdentity`

#### Scenario: Trust condition uses StringEquals only
- **WHEN** the module is planned with valid inputs
- **THEN** the statement's `Condition` has exactly one operator, `StringEquals`, holding exactly the keys `token.actions.githubusercontent.com:aud` (`sts.amazonaws.com`) and `token.actions.githubusercontent.com:sub`

#### Scenario: One subject is rendered as a string
- **WHEN** `subjects` has exactly one entry
- **THEN** the trust policy's `token.actions.githubusercontent.com:sub` condition value is that string, not a list

#### Scenario: Several subjects are rendered as a list
- **WHEN** `subjects` has two or more entries
- **THEN** the `token.actions.githubusercontent.com:sub` condition value is a list of those subjects in sorted order

#### Scenario: Invalid OIDC provider ARN is rejected
- **WHEN** the module is planned with `oidc_provider_arn` `arn:aws:iam::123456789012:role/not-a-provider`
- **THEN** validation of `oidc_provider_arn` fails with an error saying it must be the ARN of an IAM OIDC provider for `token.actions.githubusercontent.com`

### Requirement: Subjects are non-empty repo subjects without wildcards
`subjects` SHALL be a non-empty list of strings. Validation SHALL reject any subject that does not start with `repo:`, any subject that contains `*` and any subject that contains `${`, and each error message SHALL name the problem.

#### Scenario: Empty subjects list is rejected
- **WHEN** the module is planned with `subjects` `[]`
- **THEN** validation of `subjects` fails with an error saying it must contain at least one subject

#### Scenario: Subject without the repo prefix is rejected
- **WHEN** the module is planned with `subjects` `["greeterhq/greeter-http"]`
- **THEN** validation of `subjects` fails with an error saying every subject must start with `repo:`

#### Scenario: Subject with a wildcard is rejected
- **WHEN** the module is planned with `subjects` `["repo:greeterhq/*:ref:refs/heads/main"]`
- **THEN** validation of `subjects` fails with an error saying a subject must not contain `*`

#### Scenario: Subject with a policy variable is rejected
- **WHEN** the module is planned with `subjects` `["repo:greeterhq/${token.actions.githubusercontent.com:sub}"]`
- **THEN** validation of `subjects` fails with an error saying a subject must not contain `${`

#### Scenario: Immutable repository subject is accepted
- **WHEN** the module is planned with `subjects` `["repo:greeterhq@343557488/greeter-http@1411751625:ref:refs/heads/main"]`
- **THEN** the plan succeeds and the `sub` condition value is exactly that subject

### Requirement: Permissions are one inline policy from policy_json
The module SHALL create one `aws_iam_role_policy` on the role, named by `policy_name` (a required input) with `policy_json` (a required input that must be valid JSON with no Allow statement that uses `NotAction`) as its document, unchanged. It SHALL attach no managed policy, as the live role has none. The IAM policy rule in module-quality-gates reads this policy, so `*` in `Action`, or Resource `*` outside its allowlist, fails `bin/check`.

#### Scenario: Inline policy uses policy_name and policy_json
- **WHEN** the module is planned with `policy_name` `greeter-http-slo-report` and a `policy_json` of one `cloudwatch:GetMetricData` statement on `*`
- **THEN** the planned inline policy has that name, belongs to the planned role, and its policy document equals `policy_json` exactly

#### Scenario: Invalid policy_json is rejected
- **WHEN** the module is planned with `policy_json` `not json`
- **THEN** validation of `policy_json` fails with an error saying it must be a valid JSON policy document

#### Scenario: Allow statement with NotAction is rejected
- **WHEN** the module is planned with a `policy_json` that has an Allow statement with `NotAction` `["iam:*"]` and Resource `*`
- **THEN** validation of `policy_json` fails with an error saying an Allow statement must not use `NotAction`

### Requirement: Role identity and session settings
`role_name` SHALL be a required input validated as an IAM role name (1-64 characters of letters, digits and `+=,.@_-`). `max_session_duration` SHALL default to 3600 and accept 3600 to 43200. `permissions_boundary_arn` SHALL default to none and be validated as an IAM policy ARN. `path` (default `/`), `description` (default none) and `tags` (default empty) SHALL be optional, so the live role can be reproduced exactly.

#### Scenario: Defaults reproduce the live role
- **WHEN** the module is planned with only the required inputs
- **THEN** the planned role has the given name, path `/`, max session duration 3600, no description, no permissions boundary and no tags

#### Scenario: Optional inputs are applied
- **WHEN** the module is planned with `path` `/ci/`, `description` `CI role`, `max_session_duration` 7200, a `permissions_boundary_arn` and `tags` `{ service = "greeter-http" }`
- **THEN** the planned role has exactly those values

#### Scenario: Invalid role name is rejected
- **WHEN** the module is planned with `role_name` `bad role name`
- **THEN** validation of `role_name` fails with an error saying it must be 1 to 64 characters of letters, digits and `+=,.@_-`

#### Scenario: Session duration out of range is rejected
- **WHEN** the module is planned with `max_session_duration` 900
- **THEN** validation of `max_session_duration` fails with an error saying it must be between 3600 and 43200 seconds

#### Scenario: Invalid permissions boundary ARN is rejected
- **WHEN** the module is planned with `permissions_boundary_arn` `not-an-arn`
- **THEN** validation of `permissions_boundary_arn` fails with an error saying it must be the ARN of an IAM policy

### Requirement: Role outputs
The module SHALL output `role_arn`, the ARN of the role, and `role_name`, its name.

#### Scenario: role_arn is the role ARN
- **WHEN** the planned role's ARN is `arn:aws:iam::123456789012:role/greeter-test`
- **THEN** output `role_arn` equals that ARN

#### Scenario: role_name is the role name
- **WHEN** the module is planned with `role_name` `greeter-test`
- **THEN** output `role_name` equals `greeter-test`
