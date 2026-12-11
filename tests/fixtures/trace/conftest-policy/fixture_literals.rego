# Fixture policy for the captured conftest verify --report full output in
# tests/fixtures/trace/conftest-verify-report-full.txt. Not a real gate.
package fixture_literals

import rego.v1

deny contains msg if {
	input.value == "123456789012"
	msg := sprintf("fixture: %s", [input.value])
}
