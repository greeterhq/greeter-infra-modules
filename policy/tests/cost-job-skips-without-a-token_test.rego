# Requirement: Cost job skips without a token (cost-estimates).
# Workflow inputs use the conftest --combine shape (a list of {path, contents}).
# conftest parses the YAML key `on` as the string "true", so fixtures use "true".
#
# The behavior (a fork or Dependabot run with an empty secret writes a notice and
# succeeds) is enforced through the workflow structure: a `Check token` step with
# id `token` that writes a ::notice:: and an `enabled` output, and a diff step
# gated on that output. Each denial must name the file and carry the phrase
# asserted below; none of these phrases is produced by the existing rules.
package cost_job_skips_without_a_token_test

import data.workflow
import rego.v1

checkout_uses := "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"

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
	"uses": "infracost/actions/diff@57439dfedd082925ec2ea437469312b772518f17",
	"with": {
		"api-key": "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}",
		"version": "sha256:ee7fa104b8e611ee7950bff2b933b41f9a142f75e1cb72d5f521cc96be3de967",
		"base-path": "base",
		"head-path": "head",
	},
}

cost_file(steps) := [{"path": ".github/workflows/cost.yml", "contents": {
	"name": "Cost",
	"true": {"pull_request": {"types": ["opened", "synchronize", "reopened", "closed"]}},
	"permissions": {"contents": "read"},
	"jobs": {"cost": {
		"name": "Cost estimate",
		"runs-on": "ubuntu-24.04",
		"timeout-minutes": 10,
		"permissions": {"contents": "read", "pull-requests": "write"},
		"steps": steps,
	}},
}}]

test_empty_token_writes_a_notice_and_skips_the_diff if {
	count(workflow.deny) == 0 with input as cost_file([base_checkout, head_checkout, token_check, diff_step])

	silent := object.union(token_check, {"run": `if [ "$HAS_TOKEN" = "true" ]; then echo "enabled=true" >> "$GITHUB_OUTPUT"; else echo "enabled=false" >> "$GITHUB_OUTPUT"; fi`})
	no_notice := workflow.deny with input as cost_file([base_checkout, head_checkout, silent, diff_step])
	some notice_msg in no_notice
	contains(notice_msg, "cost.yml")
	contains(notice_msg, "Check token")
	contains(notice_msg, "::notice::")

	no_check := workflow.deny with input as cost_file([base_checkout, head_checkout, diff_step])
	some check_msg in no_check
	contains(check_msg, "cost.yml")
	contains(check_msg, "Check token")
}

test_diff_step_is_gated_on_the_token_check if {
	count(workflow.deny) == 0 with input as cost_file([base_checkout, head_checkout, token_check, diff_step])

	ungated := object.remove(diff_step, ["if"])
	no_if := workflow.deny with input as cost_file([base_checkout, head_checkout, token_check, ungated])
	some no_if_msg in no_if
	contains(no_if_msg, "cost.yml")
	contains(no_if_msg, "infracost/actions/diff")
	contains(no_if_msg, "steps.token.outputs.enabled == 'true'")

	other_if := object.union(diff_step, {"if": "github.event.action == 'opened'"})
	wrong_if := workflow.deny with input as cost_file([base_checkout, head_checkout, token_check, other_if])
	some wrong_if_msg in wrong_if
	contains(wrong_if_msg, "cost.yml")
	contains(wrong_if_msg, "steps.token.outputs.enabled == 'true'")

	no_env := object.remove(token_check, ["env"])
	no_comparison := workflow.deny with input as cost_file([base_checkout, head_checkout, no_env, diff_step])
	some env_msg in no_comparison
	contains(env_msg, "cost.yml")
	contains(env_msg, "Check token")
	contains(env_msg, "!= ''")
}
