# Modules contain no account or region literals.
#
#   conftest test --policy policy --parser hcl2 --combine --namespace hcl_literals <modules/**/*.tf>
#
# Input: the --combine list of {path, contents}. Every string value in a module
# file is checked for a 12-digit number (an account ID) or an AWS region name.
# Files under any tests/ or examples/ directory are skipped; bin/check also
# leaves them out of the file list.
package hcl_literals

import rego.v1

account_id_pattern := `(^|[^0-9])[0-9]{12}([^0-9]|$)`

region_pattern := `(us|eu|ap|sa|ca|me|af|il|mx)(-gov)?-(north|south|east|west|central|northeast|northwest|southeast|southwest)-[0-9]+`

skipped(path) if regex.match(`(^|/)(tests|examples)/`, path)

deny contains msg if {
	some file in input
	not skipped(file.path)
	walk(file.contents, [_, value])
	is_string(value)
	some pattern in [account_id_pattern, region_pattern]
	regex.match(pattern, value)
	msg := sprintf("%s: %q contains an account ID or region name; make it an input variable", [file.path, value])
}
