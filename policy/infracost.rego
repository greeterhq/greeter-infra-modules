# Infracost costs only the greeter-http example.
#
#   conftest test --policy policy --namespace infracost infracost.yml
#
# Input: the single infracost.yml document. Requires version "0.3" and exactly
# one project, with path examples/greeter-http and type terraform. A config file
# turns off Infracost's auto-detection, which picked up docs/inventory and missed
# the example. Every denial names infracost.yml.
package infracost

import rego.v1

deny contains msg if {
	not input.version == "0.3"
	msg := "infracost.yml: version must be 0.3"
}

deny contains msg if {
	count(object.get(input, "projects", [])) != 1
	msg := "infracost.yml: projects must list exactly one project"
}

deny contains msg if {
	some project in object.get(input, "projects", [])
	not project.path == "examples/greeter-http"
	msg := "infracost.yml: the project must have path examples/greeter-http"
}

deny contains msg if {
	some project in object.get(input, "projects", [])
	not project.type == "terraform"
	msg := "infracost.yml: the project must have type terraform"
}
