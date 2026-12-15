# Requirement: The dispatch key is scoped to the Notify docs job (module-quality-gates).
# The yaml scenario is a minitest test in
# tests/scripts/the-dispatch-key-is-scoped-to-the-notify-docs-job_test.rb.
# Workflow inputs use the conftest --combine shape (a list of {path, contents}).
#
# Every deny test first asserts that the same workflow without the fault has no
# denial at all, so a denial in the faulty version can only come from the new rule.
# The new rule's messages name the file, the job key and the secret name.
package the_dispatch_key_is_scoped_to_the_notify_docs_job_test

import data.workflow
import rego.v1

key := "DISPATCH_APP_PRIVATE_KEY"

key_expr := "${{ secrets.DISPATCH_APP_PRIVATE_KEY }}"

exact_if := "github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')"

checkout := {"name": "Check out", "uses": "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1", "with": {"persist-credentials": false}}

token_step := {
	"name": "Mint a token for greeter-docs",
	"id": "app-token",
	"uses": "actions/create-github-app-token@f418cff399f7aef4c2f0ad47e25ca7a6abbdd6fc",
	"with": {
		"client-id": "${{ vars.DISPATCH_APP_CLIENT_ID }}",
		"private-key": key_expr,
		"owner": "greeterhq",
		"repositories": "greeter-docs",
		"permission-contents": "write",
	},
}

dispatch_step := {
	"name": "Send docs-refresh to greeter-docs",
	"env": {"GH_TOKEN": "${{ steps.app-token.outputs.token }}"},
	"run": "gh api repos/greeterhq/greeter-docs/dispatches -f event_type=docs-refresh -f 'client_payload[repo]=greeter-infra-modules'",
}

notify_job := {
	"name": "Notify docs",
	"needs": ["quality-gates", "openspec"],
	"if": exact_if,
	"runs-on": "ubuntu-24.04",
	"permissions": {},
	"steps": [token_step, dispatch_step],
}

gates_job := {"name": "Quality gates", "runs-on": "ubuntu-24.04", "steps": [checkout]}

build_job_with_key := {"name": "Build", "runs-on": "ubuntu-24.04", "steps": [checkout, {"name": "Use key", "run": "true", "env": {"KEY": key_expr}}]}

workflow_at(path, extra, jobs) := [{"path": path, "contents": object.union({"permissions": {"contents": "read"}, "jobs": jobs}, extra)}]

ci(jobs) := workflow_at(".github/workflows/ci.yml", {}, jobs)

notify_ci(job) := ci({"quality-gates": gates_job, "notify-docs": job})

# True when one message holds every part.
has_msg(msgs, parts) if {
	some msg in msgs
	every part in parts {
		contains(msg, part)
	}
}

test_key_in_another_job_is_denied if {
	baseline := workflow.deny with input as ci({"quality-gates": gates_job, "notify-docs": notify_job})
	count(baseline) == 0

	denied := workflow.deny with input as ci({"quality-gates": gates_job, "notify-docs": notify_job, "build": build_job_with_key})
	has_msg(denied, [".github/workflows/ci.yml", "build", key])
}

test_key_in_another_workflow_is_denied if {
	baseline := workflow.deny with input as workflow_at(".github/workflows/other.yml", {}, {"notify-docs": object.union(notify_job, {"steps": [dispatch_step]})})
	count(baseline) == 0

	denied := workflow.deny with input as workflow_at(".github/workflows/other.yml", {}, {"notify-docs": notify_job})
	has_msg(denied, [".github/workflows/other.yml", "notify-docs", key])
}

test_key_in_workflow_level_env_is_denied if {
	baseline := workflow.deny with input as notify_ci(notify_job)
	count(baseline) == 0

	denied := workflow.deny with input as workflow_at(".github/workflows/ci.yml", {"env": {"KEY": key_expr}}, {"quality-gates": gates_job, "notify-docs": notify_job})
	has_msg(denied, [".github/workflows/ci.yml", key])
}

# Allowed only in the private-key input of the token step. The second half keeps
# this test from passing while no rule exists: the same reference elsewhere in
# the job must be denied.
test_key_in_the_notify_docs_job_is_allowed if {
	allowed := workflow.deny with input as notify_ci(notify_job)
	every msg in allowed {
		not contains(msg, key)
	}

	elsewhere := workflow.deny with input as ci({"quality-gates": gates_job, "notify-docs": notify_job, "build": build_job_with_key})
	has_msg(elsewhere, [key])
}

test_key_elsewhere_in_the_notify_docs_job_is_denied if {
	baseline := workflow.deny with input as notify_ci(notify_job)
	count(baseline) == 0

	in_job_env := workflow.deny with input as notify_ci(object.union(notify_job, {"env": {"KEY": key_expr}}))
	has_msg(in_job_env, [".github/workflows/ci.yml", "notify-docs", key])

	in_run_script := workflow.deny with input as notify_ci(object.union(notify_job, {"steps": [token_step, object.union(dispatch_step, {"run": "echo ${{ secrets.DISPATCH_APP_PRIVATE_KEY }}"})]}))
	has_msg(in_run_script, [".github/workflows/ci.yml", "notify-docs", key])

	in_other_step := workflow.deny with input as notify_ci(object.union(notify_job, {"steps": [token_step, {"name": "Use key", "run": "true", "env": {"KEY": key_expr}}, dispatch_step]}))
	has_msg(in_other_step, [".github/workflows/ci.yml", "notify-docs", key])

	in_token_step_env := workflow.deny with input as notify_ci(object.union(notify_job, {"steps": [object.union(token_step, {"env": {"KEY": key_expr}}), dispatch_step]}))
	has_msg(in_token_step_env, [".github/workflows/ci.yml", "notify-docs", key])
}

test_notify_docs_reachable_from_a_pull_request_is_denied if {
	baseline := workflow.deny with input as notify_ci(notify_job)
	count(baseline) == 0

	no_if := workflow.deny with input as notify_ci(object.remove(notify_job, ["if"]))
	has_msg(no_if, [".github/workflows/ci.yml", "notify-docs"])

	always := workflow.deny with input as notify_ci(object.union(notify_job, {"if": "always()"}))
	has_msg(always, [".github/workflows/ci.yml", "notify-docs"])

	not_equal := workflow.deny with input as notify_ci(object.union(notify_job, {"if": "github.event_name != 'workflow_dispatch'"}))
	has_msg(not_equal, [".github/workflows/ci.yml", "notify-docs"])

	mentions_pull_request := workflow.deny with input as notify_ci(object.union(notify_job, {"if": "github.event_name == 'pull_request' || github.event_name == 'schedule'"}))
	has_msg(mentions_pull_request, [".github/workflows/ci.yml", "notify-docs"])
}
