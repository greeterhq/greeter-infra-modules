# Requirement: Cost workflow comments on pull requests (cost-estimates).
# Workflow inputs use the conftest --combine shape (a list of {path, contents}).
# conftest parses the YAML key `on` as the string "true", so fixtures use "true".
# conftest drops YAML comments, so the `# v5.0.2` pin comment is checked by
# bin/check-action-pins, not here.
#
# Each denial must name the file (cost.yml) and carry the phrase asserted below;
# none of these phrases is produced by the existing workflow rules.
package cost_workflow_comments_on_pull_requests_test

import data.infracost
import data.workflow
import rego.v1

checkout_uses := "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"

diff_uses := "infracost/actions/diff@57439dfedd082925ec2ea437469312b772518f17"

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
	"uses": diff_uses,
	"with": {
		"api-key": "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}",
		"version": digest,
		"base-path": "base",
		"head-path": "head",
	},
}

triggers := {"pull_request": {"types": ["opened", "synchronize", "reopened", "closed"]}}

cost_job(steps) := {
	"name": "Cost estimate",
	"runs-on": "ubuntu-24.04",
	"timeout-minutes": 10,
	"permissions": {"contents": "read", "pull-requests": "write"},
	"steps": steps,
}

cost_workflow(on, steps) := {
	"name": "Cost",
	"true": on,
	"permissions": {"contents": "read"},
	"jobs": {"cost": cost_job(steps)},
}

cost_file(contents) := [{"path": ".github/workflows/cost.yml", "contents": contents}]

default_steps := [base_checkout, head_checkout, token_check, diff_step]

test_workflow_triggers_on_pull_request_events if {
	count(workflow.deny) == 0 with input as cost_file(cost_workflow(triggers, default_steps))

	missing_closed := workflow.deny with input as cost_file(cost_workflow({"pull_request": {"types": ["opened", "synchronize", "reopened"]}}, default_steps))
	some types_msg in missing_closed
	contains(types_msg, "cost.yml")
	contains(types_msg, "pull_request types")

	no_types := workflow.deny with input as cost_file(cost_workflow({"pull_request": null}, default_steps))
	some no_types_msg in no_types
	contains(no_types_msg, "cost.yml")
	contains(no_types_msg, "pull_request types")

	two_jobs := workflow.deny with input as cost_file(object.union(cost_workflow(triggers, default_steps), {"jobs": {"extra": {"name": "Extra", "runs-on": "ubuntu-24.04", "steps": [{"name": "Noop", "run": "true"}]}}}))
	some jobs_msg in two_jobs
	contains(jobs_msg, "cost.yml")
	contains(jobs_msg, "exactly one job")
}

test_base_and_head_are_checked_out_side_by_side if {
	count(workflow.deny) == 0 with input as cost_file(cost_workflow(triggers, default_steps))

	head_from_base := object.union(head_checkout, {"with": {"ref": "${{ github.event.pull_request.base.sha }}"}})
	wrong_head := workflow.deny with input as cost_file(cost_workflow(triggers, [base_checkout, head_from_base, token_check, diff_step]))
	some head_msg in wrong_head
	contains(head_msg, "cost.yml")
	contains(head_msg, "github.event.pull_request.head.sha")

	base_from_head := object.union(base_checkout, {"with": {"ref": "${{ github.event.pull_request.head.sha }}"}})
	wrong_base := workflow.deny with input as cost_file(cost_workflow(triggers, [base_from_head, head_checkout, token_check, diff_step]))
	some base_msg in wrong_base
	contains(base_msg, "cost.yml")
	contains(base_msg, "github.event.pull_request.base.sha")

	base_in_wrong_dir := object.union(base_checkout, {"with": {"path": "old"}})
	wrong_path := workflow.deny with input as cost_file(cost_workflow(triggers, [base_in_wrong_dir, head_checkout, token_check, diff_step]))
	some path_msg in wrong_path
	contains(path_msg, "cost.yml")
	contains(path_msg, "path base")
}

test_checkouts_are_skipped_on_close if {
	count(workflow.deny) == 0 with input as cost_file(cost_workflow(triggers, default_steps))

	base_always := object.remove(base_checkout, ["if"])
	base_runs := workflow.deny with input as cost_file(cost_workflow(triggers, [base_always, head_checkout, token_check, diff_step]))
	some base_msg in base_runs
	contains(base_msg, "cost.yml")
	contains(base_msg, "Check out base")
	contains(base_msg, "skipped when the action is closed")

	head_wrong_if := object.union(head_checkout, {"if": "github.event.action == 'opened'"})
	head_runs := workflow.deny with input as cost_file(cost_workflow(triggers, [base_checkout, head_wrong_if, token_check, diff_step]))
	some head_msg in head_runs
	contains(head_msg, "cost.yml")
	contains(head_msg, "Check out head")
	contains(head_msg, "skipped when the action is closed")
}

test_diff_compares_base_and_head if {
	count(workflow.deny) == 0 with input as cost_file(cost_workflow(triggers, default_steps))

	wrong_base_path := object.union(diff_step, {"with": {"base-path": "old"}})
	base_denials := workflow.deny with input as cost_file(cost_workflow(triggers, [base_checkout, head_checkout, token_check, wrong_base_path]))
	some base_msg in base_denials
	contains(base_msg, "cost.yml")
	contains(base_msg, "infracost/actions/diff")
	contains(base_msg, "base-path: base")

	# object.union merges nested objects, so replace `with` by removing it first.
	no_head_path := object.union(object.remove(diff_step, ["with"]), {"with": object.remove(diff_step.with, ["head-path"])})
	head_denials := workflow.deny with input as cost_file(cost_workflow(triggers, [base_checkout, head_checkout, token_check, no_head_path]))
	some head_msg in head_denials
	contains(head_msg, "cost.yml")
	contains(head_msg, "infracost/actions/diff")
	contains(head_msg, "head-path: head")

	no_diff := workflow.deny with input as cost_file(cost_workflow(triggers, [base_checkout, head_checkout, token_check]))
	some no_diff_msg in no_diff
	contains(no_diff_msg, "cost.yml")
	contains(no_diff_msg, "infracost/actions/diff")
}

test_diff_still_runs_when_the_pull_request_is_closed if {
	count(workflow.deny) == 0 with input as cost_file(cost_workflow(triggers, default_steps))

	skipped_on_close := object.union(diff_step, {"if": "github.event.action != 'closed' && steps.token.outputs.enabled == 'true'"})
	denials := workflow.deny with input as cost_file(cost_workflow(triggers, [base_checkout, head_checkout, token_check, skipped_on_close]))
	some msg in denials
	contains(msg, "cost.yml")
	contains(msg, "infracost/actions/diff")
	contains(msg, "must run when the action is closed")
}

# Scenario: Only the greeter-http example is costed. The input is infracost.yml
# parsed by conftest (no --combine), so every denial names the file literally.
# The phrases asserted below are the contract; the `infracost` policy does not
# exist yet, so each deny set is undefined and this test is red.
greeter_http_project := {"path": "examples/greeter-http", "name": "greeter-http-example", "type": "terraform"}

infracost_config(projects) := {"version": "0.3", "projects": projects}

test_only_the_greeter_http_example_is_costed if {
	count(infracost.deny) == 0 with input as infracost_config([greeter_http_project])

	wrong_version := infracost.deny with input as object.union(infracost_config([greeter_http_project]), {"version": "0.2"})
	some version_msg in wrong_version
	contains(version_msg, "infracost.yml")
	contains(version_msg, "version must be 0.3")

	no_projects := infracost.deny with input as infracost_config([])
	some none_msg in no_projects
	contains(none_msg, "infracost.yml")
	contains(none_msg, "exactly one project")

	two_projects := infracost.deny with input as infracost_config([greeter_http_project, object.union(greeter_http_project, {"path": "docs/inventory", "name": "inventory"})])
	some two_msg in two_projects
	contains(two_msg, "infracost.yml")
	contains(two_msg, "exactly one project")

	other_path := infracost.deny with input as infracost_config([object.union(greeter_http_project, {"path": "docs/inventory"})])
	some path_msg in other_path
	contains(path_msg, "infracost.yml")
	contains(path_msg, "path examples/greeter-http")

	other_type := infracost.deny with input as infracost_config([object.union(greeter_http_project, {"type": "autodetect"})])
	some type_msg in other_type
	contains(type_msg, "infracost.yml")
	contains(type_msg, "type terraform")
}
