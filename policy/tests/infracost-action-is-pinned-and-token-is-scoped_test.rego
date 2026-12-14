# Requirement: Infracost action is pinned and token is scoped (cost-estimates).
# Workflow inputs use the conftest --combine shape (a list of {path, contents}).
# conftest parses the YAML key `on` as the string "true", so fixtures use "true".
# conftest drops YAML comments, so the `# v5.0.2` pin comment is checked by
# bin/check-action-pins, not here.
#
# Each denial must name the file and carry the phrase asserted below; none of
# these phrases is produced by the existing workflow rules.
package infracost_action_is_pinned_and_token_is_scoped_test

import data.workflow
import rego.v1

checkout_uses := "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"

diff_sha := "57439dfedd082925ec2ea437469312b772518f17"

digest := "sha256:ee7fa104b8e611ee7950bff2b933b41f9a142f75e1cb72d5f521cc96be3de967"

base_checkout := {
	"name": "Check out base",
	"uses": checkout_uses,
	"if": "github.event.action != 'closed'",
	"with": {"ref": "${{ github.event.pull_request.base.sha }}", "path": "base", "persist-credentials": false},
}

head_checkout := {
	"name": "Check out head",
	"uses": checkout_uses,
	"if": "github.event.action != 'closed'",
	"with": {"ref": "${{ github.event.pull_request.head.sha }}", "path": "head", "persist-credentials": false},
}

token_check := {
	"name": "Check token",
	"id": "token",
	"env": {"HAS_TOKEN": "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN != '' }}"},
	"run": `if [ "$HAS_TOKEN" = "true" ]; then echo "enabled=true" >> "$GITHUB_OUTPUT"; else echo "enabled=false" >> "$GITHUB_OUTPUT"; echo "::notice::Infracost token is empty, skipping the cost estimate"; fi`,
}

diff_step := {
	"name": "Infracost diff",
	"if": "steps.token.outputs.enabled == 'true'",
	"uses": concat("@", ["infracost/actions/diff", diff_sha]),
	"with": {
		"api-key": "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}",
		"version": digest,
		"base-path": "base",
		"head-path": "head",
	},
}

default_steps := [base_checkout, head_checkout, token_check, diff_step]

cost_job(steps) := {
	"name": "Cost estimate",
	"runs-on": "ubuntu-24.04",
	"timeout-minutes": 10,
	"permissions": {"contents": "read", "pull-requests": "write"},
	"steps": steps,
}

cost_workflow(steps) := {
	"name": "Cost",
	"true": {"pull_request": {"types": ["opened", "synchronize", "reopened", "closed"]}},
	"permissions": {"contents": "read"},
	"jobs": {"cost": cost_job(steps)},
}

cost_file(contents) := [{"path": ".github/workflows/cost.yml", "contents": contents}]

# object.union merges nested objects, so replace `with` by removing it first.
with_inputs(step, inputs) := object.union(object.remove(step, ["with"]), {"with": inputs})

other_workflow(job) := [{"path": ".github/workflows/other.yml", "contents": {
	"name": "Other",
	"true": {"push": {"branches": ["main"]}},
	"permissions": {"contents": "read"},
	"jobs": {"build": job},
}}]

test_action_is_pinned_by_sha_and_image_digest if {
	count(workflow.deny) == 0 with input as cost_file(cost_workflow(default_steps))

	by_tag := object.union(diff_step, {"uses": "infracost/actions/diff@v5.0.2"})
	tag_denials := workflow.deny with input as cost_file(cost_workflow([base_checkout, head_checkout, token_check, by_tag]))
	some tag_msg in tag_denials
	contains(tag_msg, "cost.yml")
	contains(tag_msg, diff_sha)

	no_version := with_inputs(diff_step, object.remove(diff_step.with, ["version"]))
	no_version_denials := workflow.deny with input as cost_file(cost_workflow([base_checkout, head_checkout, token_check, no_version]))
	some no_version_msg in no_version_denials
	contains(no_version_msg, "cost.yml")
	contains(no_version_msg, digest)

	by_other_digest := object.union(diff_step, {"with": {"version": "sha256:0000000000000000000000000000000000000000000000000000000000000000"}})
	other_digest_denials := workflow.deny with input as cost_file(cost_workflow([base_checkout, head_checkout, token_check, by_other_digest]))
	some other_digest_msg in other_digest_denials
	contains(other_digest_msg, "cost.yml")
	contains(other_digest_msg, digest)
}

test_token_reaches_the_action_through_api_key if {
	count(workflow.deny) == 0 with input as cost_file(cost_workflow(default_steps))

	no_key := with_inputs(diff_step, object.remove(diff_step.with, ["api-key"]))
	missing := workflow.deny with input as cost_file(cost_workflow([base_checkout, head_checkout, token_check, no_key]))
	some missing_msg in missing
	contains(missing_msg, "cost.yml")
	contains(missing_msg, "api-key")

	other_secret := object.union(diff_step, {"with": {"api-key": "${{ secrets.SOMETHING_ELSE }}"}})
	wrong := workflow.deny with input as cost_file(cost_workflow([base_checkout, head_checkout, token_check, other_secret]))
	some wrong_msg in wrong
	contains(wrong_msg, "cost.yml")
	contains(wrong_msg, "api-key")
}

test_token_in_a_job_level_env_is_denied if {
	job_env := object.union(cost_job(default_steps), {"env": {"INFRACOST_API_KEY": "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}"}})
	job_denials := workflow.deny with input as cost_file(object.union(cost_workflow(default_steps), {"jobs": {"cost": job_env}}))
	some job_msg in job_denials
	contains(job_msg, "cost.yml")
	contains(job_msg, "cost")
	contains(job_msg, "INFRACOST_CLI_AUTHENTICATION_TOKEN")
	contains(job_msg, "job-level env")

	workflow_env := object.union(cost_workflow(default_steps), {"env": {"INFRACOST_API_KEY": "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}"}})
	workflow_denials := workflow.deny with input as cost_file(workflow_env)
	some workflow_msg in workflow_denials
	contains(workflow_msg, "cost.yml")
	contains(workflow_msg, "INFRACOST_CLI_AUTHENTICATION_TOKEN")
	contains(workflow_msg, "workflow-level env")
}

test_token_in_any_other_place_is_denied if {
	count(workflow.deny) == 0 with input as cost_file(cost_workflow(default_steps))

	upload := {"name": "Upload report", "run": "true", "with": {"token": "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}"}}
	denials := workflow.deny with input as cost_file(cost_workflow(array.concat(default_steps, [upload])))
	some msg in denials
	contains(msg, "cost.yml")
	contains(msg, "Upload report")
	contains(msg, "INFRACOST_CLI_AUTHENTICATION_TOKEN")
	contains(msg, "only allowed")
}

test_bulk_secret_access_is_denied if {
	inherit := workflow.deny with input as other_workflow({"uses": "./.github/workflows/reusable.yml", "secrets": "inherit"})
	some inherit_msg in inherit
	contains(inherit_msg, "other.yml")
	contains(inherit_msg, "bulk secret access")

	bracket := workflow.deny with input as other_workflow({"runs-on": "ubuntu-24.04", "steps": [{"name": "Use key", "run": "true", "env": {"KEY": "${{ secrets['SOME_KEY'] }}"}}]})
	some bracket_msg in bracket
	contains(bracket_msg, "other.yml")
	contains(bracket_msg, "bulk secret access")

	to_json := workflow.deny with input as other_workflow({"runs-on": "ubuntu-24.04", "steps": [{"name": "Dump", "run": "true", "env": {"ALL": "${{ toJSON(secrets) }}"}}]})
	some to_json_msg in to_json
	contains(to_json_msg, "other.yml")
	contains(to_json_msg, "bulk secret access")
}

test_legacy_setup_action_is_denied if {
	denials := workflow.deny with input as other_workflow({"runs-on": "ubuntu-24.04", "steps": [
		{"name": "Set up Infracost", "uses": "infracost/actions/setup@0000000000000000000000000000000000000000", "with": {"api-key": "x"}},
	]})
	some msg in denials
	contains(msg, "other.yml")
	contains(msg, "Set up Infracost")
	contains(msg, "infracost/actions/setup")
}
