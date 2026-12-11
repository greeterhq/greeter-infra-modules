# Requirement: CI workflows are hardened (module-quality-gates).
# The two bin/check-action-pins scenarios are minitest tests in
# tests/scripts/ci-workflows-are-hardened_test.rb; the three policy scenarios are here.
# Workflow inputs use the conftest --combine shape (a list of {path, contents}).
package ci_workflows_are_hardened_test

import data.dependabot
import data.workflow
import rego.v1

workflow_file(path, contents) := [{"path": path, "contents": contents}]

checkout := {"name": "Check out", "uses": "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1", "with": {"persist-credentials": false}}

job(steps) := {"build": {"runs-on": "ubuntu-24.04", "steps": steps}}

test_broad_workflow_permissions_are_denied if {
	missing := workflow.deny with input as workflow_file(".github/workflows/missing.yml", {"jobs": job([checkout])})
	some missing_msg in missing
	contains(missing_msg, ".github/workflows/missing.yml")
	contains(missing_msg, "permissions")

	write := workflow.deny with input as workflow_file(".github/workflows/write.yml", {"permissions": {"contents": "write"}, "jobs": job([checkout])})
	some write_msg in write
	contains(write_msg, ".github/workflows/write.yml")
	contains(write_msg, "permissions")

	extra := workflow.deny with input as workflow_file(".github/workflows/extra.yml", {"permissions": {"contents": "read", "pull-requests": "write"}, "jobs": job([checkout])})
	some extra_msg in extra
	contains(extra_msg, ".github/workflows/extra.yml")
	contains(extra_msg, "permissions")

	clean := workflow.deny with input as workflow_file(".github/workflows/clean.yml", {"permissions": {"contents": "read"}, "jobs": job([checkout])})
	count(clean) == 0
}

test_checkout_that_keeps_credentials_is_denied if {
	omitted := workflow.deny with input as workflow_file(".github/workflows/omitted.yml", {
		"permissions": {"contents": "read"},
		"jobs": job([{"name": "Check out", "uses": "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"}]),
	})
	some omitted_msg in omitted
	contains(omitted_msg, ".github/workflows/omitted.yml")
	contains(omitted_msg, "Check out")
	contains(omitted_msg, "persist-credentials")

	kept := workflow.deny with input as workflow_file(".github/workflows/kept.yml", {
		"permissions": {"contents": "read"},
		"jobs": job([{"name": "Check out", "uses": "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1", "with": {"persist-credentials": true}}]),
	})
	some kept_msg in kept
	contains(kept_msg, ".github/workflows/kept.yml")
	contains(kept_msg, "Check out")
	contains(kept_msg, "persist-credentials")
}

minor_and_patch := {"minor-and-patch": {"update-types": ["minor", "patch"]}}

terraform_entry := {
	"package-ecosystem": "terraform",
	"directories": ["/modules/*"],
	"schedule": {"interval": "weekly"},
	"groups": minor_and_patch,
}

actions_entry := {
	"package-ecosystem": "github-actions",
	"directory": "/",
	"schedule": {"interval": "weekly"},
	"groups": minor_and_patch,
}

dependabot_config(updates) := {"version": 2, "updates": updates}

# object.union merges nested objects, so replace groups by removing them first.
with_groups(entry, groups) := object.union(object.remove(entry, ["groups"]), {"groups": groups})

test_dependabot_covers_terraform_and_actions_weekly if {
	count(dependabot.deny) == 0 with input as dependabot_config([terraform_entry, actions_entry])

	count(dependabot.deny) > 0 with input as dependabot_config([actions_entry])
	count(dependabot.deny) > 0 with input as dependabot_config([terraform_entry])
	count(dependabot.deny) > 0 with input as dependabot_config([object.union(terraform_entry, {"directories": ["/"]}), actions_entry])
	count(dependabot.deny) > 0 with input as dependabot_config([terraform_entry, object.union(actions_entry, {"schedule": {"interval": "daily"}})])
	count(dependabot.deny) > 0 with input as dependabot_config([object.remove(terraform_entry, ["groups"]), actions_entry])
	count(dependabot.deny) > 0 with input as dependabot_config([terraform_entry, with_groups(actions_entry, {"all": {"update-types": ["major", "minor", "patch"]}})])
}
