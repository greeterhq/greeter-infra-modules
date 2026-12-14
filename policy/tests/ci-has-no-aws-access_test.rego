# Requirement: CI has no AWS access (module-quality-gates).
# Workflow inputs use the conftest --combine shape (a list of {path, contents}) so
# denials can name the workflow file. Examples inputs use --parser hcl2 --combine.
package ci_has_no_aws_access_test

import data.examples_provider
import data.workflow
import rego.v1

workflow_file(path, contents) := [{"path": path, "contents": contents}]

checkout := {"name": "Check out", "uses": "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1", "with": {"persist-credentials": false}}

test_oidc_token_permission_is_denied if {
	top := workflow.deny with input as workflow_file(".github/workflows/top.yml", {
		"permissions": {"contents": "read", "id-token": "write"},
		"jobs": {"build": {"runs-on": "ubuntu-24.04", "steps": [checkout]}},
	})
	some top_msg in top
	contains(top_msg, ".github/workflows/top.yml")
	contains(top_msg, "id-token")

	job := workflow.deny with input as workflow_file(".github/workflows/job.yml", {
		"permissions": {"contents": "read"},
		"jobs": {"deploy": {"runs-on": "ubuntu-24.04", "permissions": {"id-token": "write"}, "steps": [checkout]}},
	})
	some job_msg in job
	contains(job_msg, ".github/workflows/job.yml")
	contains(job_msg, "id-token")
}

test_aws_credentials_action_is_denied if {
	denials := workflow.deny with input as workflow_file(".github/workflows/deploy.yml", {
		"permissions": {"contents": "read"},
		"jobs": {"deploy": {"runs-on": "ubuntu-24.04", "steps": [
			checkout,
			{"name": "Configure AWS", "uses": "aws-actions/configure-aws-credentials@0000000000000000000000000000000000000000", "with": {"aws-region": "eu-west-2"}},
		]}},
	})
	some msg in denials
	contains(msg, ".github/workflows/deploy.yml")
	contains(msg, "Configure AWS")
	contains(msg, "aws-actions/configure-aws-credentials")
}

test_aws_secret_reference_is_denied if {
	denials := workflow.deny with input as workflow_file(".github/workflows/secret.yml", {
		"permissions": {"contents": "read"},
		"jobs": {"build": {"runs-on": "ubuntu-24.04", "steps": [
			checkout,
			{"name": "Use key", "run": "aws sts get-caller-identity", "env": {"KEY": "${{ secrets.AWS_ACCESS_KEY_ID }}"}},
		]}},
	})
	some msg in denials
	contains(msg, ".github/workflows/secret.yml")
	contains(msg, "AWS_ACCESS_KEY_ID")
}

infracost_token := "${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}"

cost_job_with_token := {
	"name": "Cost estimate",
	"runs-on": "ubuntu-24.04",
	"timeout-minutes": 10,
	"permissions": {"contents": "read", "pull-requests": "write"},
	"steps": [{"name": "Infracost diff", "uses": "infracost/actions/diff@57439dfedd082925ec2ea437469312b772518f17", "with": {"api-key": infracost_token}}],
}

token_workflow(path, job_key, job) := workflow_file(path, {
	"permissions": {"contents": "read"},
	"jobs": {job_key: job},
})

cost_yml(job_key, job) := token_workflow(".github/workflows/cost.yml", job_key, job)

build_job_with_token := {"runs-on": "ubuntu-24.04", "steps": [checkout, {"name": "Use token", "run": "true", "env": {"KEY": infracost_token}}]}

# Allowed in the Cost estimate job of cost.yml. The last assertion keeps this test
# from passing while no rule exists: the same reference elsewhere must be denied.
test_infracost_token_in_the_cost_job_is_allowed if {
	allowed := workflow.deny with input as cost_yml("cost", cost_job_with_token)
	every msg in allowed {
		not contains(msg, "INFRACOST_CLI_AUTHENTICATION_TOKEN")
	}

	elsewhere := workflow.deny with input as token_workflow(".github/workflows/ci.yml", "build", build_job_with_token)
	some elsewhere_msg in elsewhere
	contains(elsewhere_msg, "INFRACOST_CLI_AUTHENTICATION_TOKEN")
}

test_infracost_token_outside_the_cost_job_is_denied if {
	other_job := workflow.deny with input as cost_yml("build", build_job_with_token)
	some other_job_msg in other_job
	contains(other_job_msg, ".github/workflows/cost.yml")
	contains(other_job_msg, "build")
	contains(other_job_msg, "INFRACOST_CLI_AUTHENTICATION_TOKEN")

	other_file := workflow.deny with input as token_workflow(".github/workflows/ci.yml", "cost", cost_job_with_token)
	some other_file_msg in other_file
	contains(other_file_msg, ".github/workflows/ci.yml")
	contains(other_file_msg, "INFRACOST_CLI_AUTHENTICATION_TOKEN")
}

offline_provider := {
	"region": "eu-west-2",
	"access_key": "mock_access_key",
	"secret_key": "mock_secret_key",
	"skip_credentials_validation": true,
	"skip_requesting_account_id": true,
	"skip_metadata_api_check": true,
	"skip_region_validation": true,
}

example_provider(dir, provider) := {"path": concat("/", [dir, "providers.tf"]), "contents": {"provider": {"aws": [provider]}}}

test_examples_plan_without_an_aws_account if {
	denials := examples_provider.deny with input as [
		example_provider("examples/kms-key", offline_provider),
		{"path": "examples/kms-key/main.tf", "contents": {"module": {"kms_key": [{"source": "../../modules/kms-key"}]}}},
		example_provider("examples/no-region-skip", object.remove(offline_provider, ["skip_region_validation"])),
		example_provider("examples/no-secret-key", object.remove(offline_provider, ["secret_key"])),
		example_provider("examples/metadata-check-on", object.union(offline_provider, {"skip_metadata_api_check": false})),
	]

	every msg in denials {
		not contains(msg, "examples/kms-key")
	}

	some no_region_skip in denials
	contains(no_region_skip, "examples/no-region-skip")
	some no_secret_key in denials
	contains(no_secret_key, "examples/no-secret-key")
	some metadata_check_on in denials
	contains(metadata_check_on, "examples/metadata-check-on")
}
