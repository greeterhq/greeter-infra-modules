mock_provider "aws" {}

# Fixture for tests/scripts/test-results-are-traced-to-openspec-scenarios_test.rb.
# bin/repo-trace looks up the line of each run block here. terraform test never runs it.

run "invalid_account_id_is_rejected" {
  command = plan
}

run "invalid_region_is_rejected" {
  command = plan
}
