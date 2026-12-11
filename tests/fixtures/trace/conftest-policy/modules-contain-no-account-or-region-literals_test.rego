# Fixture rego tests for the captured conftest verify --report full output.
# test_account_id_in_a_module_is_denied passes. test_region_name_in_a_module_is_denied
# fails ON PURPOSE (the fixture policy does not deny regions) so the capture has
# one PASS and one FAIL for bin/repo-trace to parse.
package fixture_literals_test

import data.fixture_literals
import rego.v1

test_account_id_in_a_module_is_denied if {
	some msg in fixture_literals.deny with input as {"value": "123456789012"}
	contains(msg, "123456789012")
}

test_region_name_in_a_module_is_denied if {
	some msg in fixture_literals.deny with input as {"value": "eu-west-2"}
	contains(msg, "eu-west-2")
}
