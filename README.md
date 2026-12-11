# greeter-infra-modules

Terraform modules for greeterHQ (Wave 2, Card 6 of the roadmap):

- `kms-key`: one customer-managed key, rotation always on
- `dynamodb-counter`: the counter table, PITR and SSE always on
- `lambda-http-api`: function, execution role, log groups, HTTP API, stage and throttling
- `observability`: paging topic, alarms, SLO burn-rate alarms, dashboard and canary
- `github-oidc-role`: an IAM role GitHub Actions assumes through OIDC

Every account-specific value (account IDs, regions, names) is an input. Tests are `terraform test` plans against a mock provider; policy checks are conftest rules over offline plans. This repo's CI has no AWS access.
