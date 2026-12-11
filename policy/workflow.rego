# CI has no AWS access, and CI workflows are hardened.
#
#   conftest test --policy policy --combine --namespace workflow .github/workflows/*.yml
#
# Input: the --combine list of {path, contents}, so every denial names the file.
# Per workflow it denies: top-level permissions other than exactly contents: read;
# id-token: write at workflow or job level; aws-actions/configure-aws-credentials;
# any secrets.<NAME> reference whose NAME contains AWS; and any actions/checkout
# step that does not set persist-credentials: false.
package workflow

import rego.v1

deny contains msg if {
	some file in input
	not file.contents.permissions == {"contents": "read"}
	msg := sprintf("%s: top-level permissions must be exactly contents: read", [file.path])
}

deny contains msg if {
	some file in input
	file.contents.permissions["id-token"] == "write"
	msg := sprintf("%s: id-token: write is not allowed; CI has no AWS access", [file.path])
}

deny contains msg if {
	some file in input
	some name, job in file.contents.jobs
	job.permissions["id-token"] == "write"
	msg := sprintf("%s: job %s grants id-token: write; CI has no AWS access", [file.path, name])
}

steps contains [file.path, step_name(step, index), step] if {
	some file in input
	some job in file.contents.jobs
	some index, step in job.steps
}

step_name(step, _) := step.name

step_name(step, index) := sprintf("#%d (%s)", [index + 1, step.uses]) if {
	not step.name
	step.uses
}

step_name(step, index) := sprintf("#%d", [index + 1]) if {
	not step.name
	not step.uses
}

deny contains msg if {
	some [path, name, step] in steps
	startswith(step.uses, "aws-actions/configure-aws-credentials")
	msg := sprintf("%s: step %s uses aws-actions/configure-aws-credentials; CI has no AWS access", [path, name])
}

deny contains msg if {
	some [path, name, step] in steps
	startswith(step.uses, "actions/checkout@")
	not step["with"]["persist-credentials"] == false
	msg := sprintf("%s: step %s must set persist-credentials: false", [path, name])
}

deny contains msg if {
	some file in input
	walk(file.contents, [_, value])
	is_string(value)
	some match in regex.find_all_string_submatch_n(`secrets\.([A-Za-z0-9_]+)`, value, -1)
	contains(upper(match[1]), "AWS")
	msg := sprintf("%s: references secret %s; CI has no AWS access", [file.path, match[1]])
}
