# Requirement: Cost job has least privilege (cost-estimates).
# Workflow inputs use the conftest --combine shape (a list of {path, contents}).
# conftest parses the YAML key `on` as the string "true", so fixtures use "true".
#
# Each denial must name the file and carry the phrase asserted below; none of
# these phrases is produced by the existing workflow rules.
package cost_job_has_least_privilege_test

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

default_steps := [base_checkout, head_checkout, token_check, diff_step]

triggers := {"pull_request": {"types": ["opened", "synchronize", "reopened", "closed"]}}

cost_job := {
	"name": "Cost estimate",
	"runs-on": "ubuntu-24.04",
	"timeout-minutes": 10,
	"permissions": {"contents": "read", "pull-requests": "write"},
	"steps": default_steps,
}

cost_workflow(job) := {
	"name": "Cost",
	"true": triggers,
	"permissions": {"contents": "read"},
	"jobs": {"cost": job},
}

cost_file(job) := [{"path": ".github/workflows/cost.yml", "contents": cost_workflow(job)}]

# object.union merges nested objects, so replace permissions by removing them first.
with_permissions(job, permissions) := object.union(object.remove(job, ["permissions"]), {"permissions": permissions})

test_cost_job_permissions_are_exact if {
	count(workflow.deny) == 0 with input as cost_file(cost_job)

	extra := workflow.deny with input as cost_file(with_permissions(cost_job, {"contents": "read", "pull-requests": "write", "issues": "write"}))
	some extra_msg in extra
	contains(extra_msg, "cost.yml")
	contains(extra_msg, "Cost estimate")
	contains(extra_msg, "contents: read and pull-requests: write")

	missing := workflow.deny with input as cost_file(with_permissions(cost_job, {"contents": "read"}))
	some missing_msg in missing
	contains(missing_msg, "cost.yml")
	contains(missing_msg, "contents: read and pull-requests: write")

	absent := workflow.deny with input as cost_file(object.remove(cost_job, ["permissions"]))
	some absent_msg in absent
	contains(absent_msg, "cost.yml")
	contains(absent_msg, "contents: read and pull-requests: write")
}

test_other_jobs_cannot_write_pull_requests if {
	count(workflow.deny) == 0 with input as cost_file(cost_job)

	denials := workflow.deny with input as [{"path": ".github/workflows/other.yml", "contents": {
		"name": "Other",
		"true": {"push": {"branches": ["main"]}},
		"permissions": {"contents": "read"},
		"jobs": {"label": {
			"name": "Label",
			"runs-on": "ubuntu-24.04",
			"permissions": {"contents": "read", "pull-requests": "write"},
			"steps": [{"name": "Noop", "run": "true"}],
		}},
	}}]
	some msg in denials
	contains(msg, "other.yml")
	contains(msg, "label")
	contains(msg, "pull-requests: write")
}

# The id-token and AWS credentials action denials already exist. The new rule is
# the exact-permissions check, which must also reject the job.
test_cost_job_has_no_aws_access if {
	with_oidc := with_permissions(cost_job, {"contents": "read", "pull-requests": "write", "id-token": "write"})
	oidc := workflow.deny with input as cost_file(with_oidc)
	some oidc_msg in oidc
	contains(oidc_msg, "cost.yml")
	contains(oidc_msg, "contents: read and pull-requests: write")

	aws_step := {"name": "Configure AWS", "uses": "aws-actions/configure-aws-credentials@0000000000000000000000000000000000000000", "with": {"aws-region": "eu-west-2"}}
	aws := workflow.deny with input as cost_file(object.union(object.remove(cost_job, ["steps"]), {"steps": array.concat(default_steps, [aws_step])}))
	some aws_msg in aws
	contains(aws_msg, "cost.yml")
	contains(aws_msg, "Configure AWS")
	contains(aws_msg, "aws-actions/configure-aws-credentials")
}

test_cost_job_has_a_timeout if {
	count(workflow.deny) == 0 with input as cost_file(cost_job)

	denials := workflow.deny with input as cost_file(object.remove(cost_job, ["timeout-minutes"]))
	some msg in denials
	contains(msg, "cost.yml")
	contains(msg, "Cost estimate")
	contains(msg, "timeout-minutes")
}

test_pull_request_target_trigger_is_denied if {
	denials := workflow.deny with input as [{"path": ".github/workflows/label.yml", "contents": {
		"name": "Label",
		"true": {"pull_request_target": {"types": ["opened"]}},
		"permissions": {"contents": "read"},
		"jobs": {"label": {"name": "Label", "runs-on": "ubuntu-24.04", "steps": [{"name": "Noop", "run": "true"}]}},
	}}]
	some msg in denials
	contains(msg, "label.yml")
	contains(msg, "pull_request_target")
}

test_expressions_in_run_scripts_are_denied if {
	count(workflow.deny) == 0 with input as cost_file(cost_job)

	echo_ref := {"name": "Echo ref", "run": "echo ${{ github.event.pull_request.head.ref }}"}
	denials := workflow.deny with input as cost_file(object.union(object.remove(cost_job, ["steps"]), {"steps": array.concat(default_steps, [echo_ref])}))
	some msg in denials
	contains(msg, "cost.yml")
	contains(msg, "Echo ref")
	contains(msg, "expression in a run script")
}
