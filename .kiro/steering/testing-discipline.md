---
inclusion: always
---
# Testing discipline (greeter-infra-modules)

- TDD: write the failing test before the implementation. Show it red for the right reason: an undeclared resource or output, a missing variable, or a failed assert or expect_failures. Never a syntax error.
- NEVER edit a file under any tests/ directory to make it pass. If a test looks wrong, stop and say so.
- Naming: modules/<module>/tests/<requirement-slug>.tftest.hcl holds one run per scenario, named after the scenario slug with hyphens turned into underscores. Policy unit tests live in policy/tests/<requirement-slug>_test.rego as test_<scenario_slug_with_underscores>.
- Every test file starts with mock_provider "aws" {}. Every run uses command = plan.
- Fixture files a test needs go under that module's tests/fixtures/.
