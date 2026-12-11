# Requirement: Modules contain no account or region literals (module-quality-gates).
# Input is the conftest --parser hcl2 --combine shape: a list of {path, contents}.
package hcl_literals_test

import data.hcl_literals
import rego.v1

test_account_id_in_a_module_is_denied if {
	denials := hcl_literals.deny with input as [{
		"path": "modules/kms-key/main.tf",
		"contents": {"resource": {"aws_kms_key": {"this": [{"policy": "arn:aws:iam::123456789012:root"}]}}},
	}]
	some msg in denials
	contains(msg, "modules/kms-key/main.tf")
	contains(msg, "123456789012")
}

test_region_name_in_a_module_is_denied if {
	denials := hcl_literals.deny with input as [{
		"path": "modules/kms-key/main.tf",
		"contents": {"resource": {"aws_kms_key": {"this": [{"description": "logs.eu-west-2.amazonaws.com"}]}}},
	}]
	some msg in denials
	contains(msg, "modules/kms-key/main.tf")
	contains(msg, "eu-west-2")
}

test_module_without_literals_passes if {
	denials := hcl_literals.deny with input as [{
		"path": "modules/kms-key/main.tf",
		"contents": {
			"variable": {"region": [{"type": "${string}"}], "account_id": [{"type": "${string}"}]},
			"resource": {"aws_kms_key": {"this": [{
				"enable_key_rotation": true,
				"principal_service": "logs.${var.region}.amazonaws.com",
				"principal_aws": "arn:aws:iam::${var.account_id}:root",
				"version": "2012-10-17",
			}]}},
		},
	}]
	count(denials) == 0
}

test_tests_and_examples_are_not_checked if {
	denials := hcl_literals.deny with input as [
		{
			"path": "modules/kms-key/tests/fixtures/literals.tf",
			"contents": {"locals": [{"account": "123456789012", "region": "us-east-1"}]},
		},
		{
			"path": "examples/kms-key/main.tf",
			"contents": {"module": {"kms_key": [{"account_id": "123456789012", "region": "us-east-1"}]}},
		},
	]
	count(denials) == 0
}
