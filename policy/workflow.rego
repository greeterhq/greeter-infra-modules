# CI has no AWS access, and CI workflows are hardened.
#
#   conftest test --policy policy --combine --namespace workflow .github/workflows/*.yml
#
# Input: the --combine list of {path, contents}, so every denial names the file.
# Per workflow it denies: top-level permissions other than exactly contents: read;
# id-token: write at workflow or job level; aws-actions/configure-aws-credentials;
# any secrets.<NAME> reference whose NAME contains AWS; and any actions/checkout
# step that does not set persist-credentials: false.
#
# Cost estimates (cost-estimates, add-cost-estimates). It also denies:
# pull_request_target in any workflow; bulk secret access (secrets: inherit,
# secrets[...], toJSON(secrets)); infracost/actions/setup; pull-requests: write
# outside the Cost estimate job of cost.yml; and any use of the
# INFRACOST_CLI_AUTHENTICATION_TOKEN secret outside that job. For cost.yml it
# also enforces the trigger types, the single Cost estimate job (exact
# permissions, timeout, no expression in run scripts), the base and head
# checkouts, the token check step, and the pinned diff action with its digest.
# conftest parses the YAML key `on` as the string "true", so both are read.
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

# --- Cost estimates ---------------------------------------------------------

cost_file_suffix := ".github/workflows/cost.yml"

cost_job_name := "Cost estimate"

token_name := "INFRACOST_CLI_AUTHENTICATION_TOKEN"

token_ref := `secrets\.INFRACOST_CLI_AUTHENTICATION_TOKEN`

token_expr := "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}"

diff_uses := "infracost/actions/diff@57439dfedd082925ec2ea437469312b772518f17"

diff_digest := "sha256:ee7fa104b8e611ee7950bff2b933b41f9a142f75e1cb72d5f521cc96be3de967"

base_ref := "${{ github.event.pull_request.base.sha }}"

head_ref := "${{ github.event.pull_request.head.sha }}"

token_gate := "steps.token.outputs.enabled == 'true'"

required_types := {"opened", "synchronize", "reopened", "closed"}

is_cost_file(file) if endswith(file.path, cost_file_suffix)

is_cost_job(file, job) if {
	is_cost_file(file)
	job.name == cost_job_name
}

is_diff(step) if startswith(step.uses, "infracost/actions/diff")

has_token(value) if {
	is_string(value)
	regex.match(token_ref, value)
}

mentions_token(x) if {
	walk(x, [_, value])
	has_token(value)
}

workflow_on(file) := file.contents["true"]

workflow_on(file) := file.contents.on if not file.contents["true"]

event_names(on) := {name | some name, _ in on} if is_object(on)

event_names(on) := {name | some name in on} if is_array(on)

event_names(on) := {on} if is_string(on)

cost_jobs contains [file.path, key, job] if {
	some file in input
	is_cost_file(file)
	some key, job in file.contents.jobs
	job.name == cost_job_name
}

cost_steps contains [path, step_name(step, index), step] if {
	some [path, _, job] in cost_jobs
	some index, step in job.steps
}

cost_diff_paths contains path if {
	some [path, _, step] in cost_steps
	is_diff(step)
}

token_step_paths contains path if {
	some [path, _, step] in cost_steps
	step.id == "token"
}

# Triggers and job shape.

deny contains msg if {
	some file in input
	"pull_request_target" in event_names(workflow_on(file))
	msg := sprintf("%s: pull_request_target is not allowed", [file.path])
}

deny contains msg if {
	some file in input
	is_cost_file(file)
	types := {t | some t in workflow_on(file).pull_request.types}
	types != required_types
	msg := sprintf("%s: pull_request types must be exactly opened, synchronize, reopened and closed", [file.path])
}

deny contains msg if {
	some file in input
	is_cost_file(file)
	count(object.get(file.contents, "jobs", {})) != 1
	msg := sprintf("%s: the workflow must have exactly one job, named %s", [file.path, cost_job_name])
}

deny contains msg if {
	some file in input
	is_cost_file(file)
	named := {key | some [path, key, _] in cost_jobs; path == file.path}
	count(named) != 1
	msg := sprintf("%s: the workflow must have exactly one job, named %s", [file.path, cost_job_name])
}

# Permissions, timeout and run scripts of the Cost estimate job.

deny contains msg if {
	some [path, key, job] in cost_jobs
	not job.permissions == {"contents": "read", "pull-requests": "write"}
	msg := sprintf("%s: job %s (%s) permissions must be exactly contents: read and pull-requests: write", [path, key, cost_job_name])
}

deny contains msg if {
	some [path, key, job] in cost_jobs
	not job["timeout-minutes"]
	msg := sprintf("%s: job %s (%s) must set timeout-minutes", [path, key, cost_job_name])
}

deny contains msg if {
	some file in input
	some key, job in file.contents.jobs
	job.permissions["pull-requests"] == "write"
	not is_cost_job(file, job)
	msg := sprintf("%s: job %s has pull-requests: write; only the %s job in cost.yml may", [file.path, key, cost_job_name])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	contains(step.run, "${{")
	msg := sprintf("%s: step %s has an expression in a run script; ${{ }} is not allowed in the %s job", [path, name, cost_job_name])
}

# Checkouts.

has_checkout(job, ref, dir) if {
	some step in job.steps
	startswith(step.uses, "actions/checkout@")
	step["with"].ref == ref
	step["with"].path == dir
}

deny contains msg if {
	some [path, _, job] in cost_jobs
	not has_checkout(job, base_ref, "base")
	msg := sprintf("%s: %s needs an actions/checkout step with ref %s and path base", [path, cost_job_name, base_ref])
}

deny contains msg if {
	some [path, _, job] in cost_jobs
	not has_checkout(job, head_ref, "head")
	msg := sprintf("%s: %s needs an actions/checkout step with ref %s and path head", [path, cost_job_name, head_ref])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	startswith(step.uses, "actions/checkout@")
	not step["if"] == "github.event.action != 'closed'"
	msg := sprintf("%s: step %s must be skipped when the action is closed (if: github.event.action != 'closed')", [path, name])
}

# Token check step.

deny contains msg if {
	some [path, _, _] in cost_jobs
	not path in token_step_paths
	msg := sprintf("%s: %s needs a step named Check token with id token, which writes enabled to GITHUB_OUTPUT", [path, cost_job_name])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	step.id == "token"
	not contains(step.run, "::notice::")
	msg := sprintf("%s: step %s must write a ::notice:: when the token is empty", [path, name])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	step.id == "token"
	not contains(step.run, "GITHUB_OUTPUT")
	msg := sprintf("%s: step %s must write enabled to GITHUB_OUTPUT", [path, name])
}

compares_token(step) if {
	some _, value in step.env
	contains(value, "secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN != ''")
}

deny contains msg if {
	some [path, name, step] in cost_steps
	step.id == "token"
	not compares_token(step)
	msg := sprintf("%s: step %s must set an env value that compares the token with != ''", [path, name])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	step.id == "token"
	some _, value in step.env
	has_token(value)
	not contains(value, "!= ''")
	msg := sprintf("%s: step %s must not put the token in env, only the comparison != ''", [path, name])
}

# Diff action: structure in the Cost estimate job.

deny contains msg if {
	some [path, _, _] in cost_jobs
	not path in cost_diff_paths
	msg := sprintf("%s: %s must run infracost/actions/diff", [path, cost_job_name])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	is_diff(step)
	not step["with"]["base-path"] == "base"
	msg := sprintf("%s: step %s (infracost/actions/diff) must set base-path: base", [path, name])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	is_diff(step)
	not step["with"]["head-path"] == "head"
	msg := sprintf("%s: step %s (infracost/actions/diff) must set head-path: head", [path, name])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	is_diff(step)
	contains(step["if"], "closed")
	msg := sprintf("%s: step %s (infracost/actions/diff) must run when the action is closed", [path, name])
}

deny contains msg if {
	some [path, name, step] in cost_steps
	is_diff(step)
	not step["if"] == token_gate
	msg := sprintf("%s: step %s (infracost/actions/diff) must have if: %s", [path, name, token_gate])
}

# Diff action: pin and inputs wherever it is used.

deny contains msg if {
	some [path, name, step] in steps
	is_diff(step)
	not step.uses == diff_uses
	msg := sprintf("%s: step %s must use %s", [path, name, diff_uses])
}

deny contains msg if {
	some [path, name, step] in steps
	is_diff(step)
	not step["with"].version == diff_digest
	msg := sprintf("%s: step %s (infracost/actions/diff) must set version: %s", [path, name, diff_digest])
}

deny contains msg if {
	some [path, name, step] in steps
	is_diff(step)
	not step["with"]["api-key"] == token_expr
	msg := sprintf("%s: step %s (infracost/actions/diff) must set api-key to %s", [path, name, token_expr])
}

deny contains msg if {
	some [path, name, step] in steps
	startswith(step.uses, "infracost/actions/setup")
	msg := sprintf("%s: step %s uses infracost/actions/setup, the legacy v0.10 action; use infracost/actions/diff", [path, name])
}

# Where the Infracost token may appear.

deny contains msg if {
	some file in input
	mentions_token(file.contents.env)
	msg := sprintf("%s: %s is referenced in workflow-level env", [file.path, token_name])
}

deny contains msg if {
	some file in input
	some key, job in file.contents.jobs
	mentions_token(job.env)
	msg := sprintf("%s: job %s references %s in job-level env", [file.path, key, token_name])
}

deny contains msg if {
	some file in input
	some key, job in file.contents.jobs
	not is_cost_job(file, job)
	mentions_token(job)
	msg := sprintf("%s: job %s references %s; only the %s job in cost.yml may", [file.path, key, token_name, cost_job_name])
}

deny contains msg if {
	some [path, key, job] in cost_jobs
	mentions_token(object.remove(job, ["steps", "env"]))
	msg := sprintf("%s: job %s references %s outside its steps", [path, key, token_name])
}

stripped_step(step) := stripped if {
	is_diff(step)
	stripped := object.union(
		object.remove(step, ["with"]),
		{"with": object.remove(object.get(step, "with", {}), ["api-key"])},
	)
}

stripped_step(step) := object.remove(step, ["env"]) if {
	step.id == "token"
	not is_diff(step)
}

stripped_step(step) := step if {
	not is_diff(step)
	not step.id == "token"
}

deny contains msg if {
	some [path, name, step] in cost_steps
	mentions_token(stripped_step(step))
	msg := sprintf("%s: step %s references %s; it is only allowed in the Check token step env and the diff step api-key", [path, name, token_name])
}

# Bulk secret access, in every workflow.

deny contains msg if {
	some file in input
	some key, job in file.contents.jobs
	job.secrets == "inherit"
	msg := sprintf("%s: job %s uses secrets: inherit (bulk secret access is not allowed)", [file.path, key])
}

deny contains msg if {
	some file in input
	walk(file.contents, [_, value])
	is_string(value)
	some match in regex.find_all_string_submatch_n(`(?i)(secrets\s*\[|toJSON\(\s*secrets\s*\))`, value, -1)
	msg := sprintf("%s: bulk secret access (%s) is not allowed", [file.path, match[0]])
}

# --- Dispatch key -----------------------------------------------------------
# DISPATCH_APP_PRIVATE_KEY may appear only as the private-key input of the token
# step of the Notify docs job in ci.yml, and that job must not be reachable from a
# pull_request run: its `if` must be exactly notify_if.

ci_file_suffix := ".github/workflows/ci.yml"

notify_job_name := "Notify docs"

dispatch_key_name := "DISPATCH_APP_PRIVATE_KEY"

dispatch_key_ref := `secrets\.DISPATCH_APP_PRIVATE_KEY`

notify_if := "github.event_name == 'schedule' || (github.event_name == 'push' && github.ref == 'refs/heads/main')"

token_action := "actions/create-github-app-token@"

is_notify_job(file, job) if {
	endswith(file.path, ci_file_suffix)
	job.name == notify_job_name
}

has_dispatch_key(value) if {
	is_string(value)
	regex.match(dispatch_key_ref, value)
}

mentions_dispatch_key(x) if {
	walk(x, [_, value])
	has_dispatch_key(value)
}

is_token_step(step) if startswith(step.uses, token_action)

without_private_key(step) := object.union(
	object.remove(step, ["with"]),
	{"with": object.remove(object.get(step, "with", {}), ["private-key"])},
) if {
	is_token_step(step)
}

without_private_key(step) := step if {
	not is_token_step(step)
}

deny contains msg if {
	some file in input
	mentions_dispatch_key(object.remove(file.contents, ["jobs"]))
	msg := sprintf("%s: %s is referenced outside any job (workflow level)", [file.path, dispatch_key_name])
}

deny contains msg if {
	some file in input
	some key, job in file.contents.jobs
	not is_notify_job(file, job)
	mentions_dispatch_key(job)
	msg := sprintf("%s: job %s references %s; only the %s job in ci.yml may", [file.path, key, dispatch_key_name, notify_job_name])
}

deny contains msg if {
	some file in input
	some key, job in file.contents.jobs
	is_notify_job(file, job)
	mentions_dispatch_key(object.remove(job, ["steps"]))
	msg := sprintf("%s: job %s references %s outside its steps", [file.path, key, dispatch_key_name])
}

deny contains msg if {
	some file in input
	some key, job in file.contents.jobs
	is_notify_job(file, job)
	some step in job.steps
	mentions_dispatch_key(without_private_key(step))
	msg := sprintf("%s: job %s references %s outside the private-key input of its token step", [file.path, key, dispatch_key_name])
}

deny contains msg if {
	some file in input
	some key, job in file.contents.jobs
	is_notify_job(file, job)
	not job["if"] == notify_if
	msg := sprintf("%s: job %s (%s) must have if: %s so no pull_request run can reach it", [file.path, key, notify_job_name, notify_if])
}
