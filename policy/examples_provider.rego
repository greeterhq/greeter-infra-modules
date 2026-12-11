# Examples plan without an AWS account.
#
#   conftest test --policy policy --parser hcl2 --combine --namespace examples_provider examples/*/*.tf
#
# Input: the --combine list of {path, contents}. Each examples/<name> directory
# needs an aws provider block with non-empty dummy access_key and secret_key and
# the four skip flags set to true.
package examples_provider

import rego.v1

skip_flags := [
	"skip_credentials_validation",
	"skip_requesting_account_id",
	"skip_metadata_api_check",
	"skip_region_validation",
]

example_dir(path) := concat("/", array.slice(split(path, "/"), 0, 2))

examples contains example_dir(file.path) if {
	some file in input
	startswith(file.path, "examples/")
}

non_empty_string(value) if {
	is_string(value)
	value != ""
}

offline(dir) if {
	some file in input
	example_dir(file.path) == dir
	some provider in file.contents.provider.aws
	non_empty_string(provider.access_key)
	non_empty_string(provider.secret_key)
	every flag in skip_flags {
		provider[flag] == true
	}
}

deny contains msg if {
	some dir in examples
	not offline(dir)
	msg := sprintf("%s: the aws provider must set dummy access_key and secret_key and set %s to true", [dir, concat(", ", skip_flags)])
}
