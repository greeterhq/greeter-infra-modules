# Requirement: IAM identity policies have no wildcards (module-quality-gates).
# Input is a terraform show -json plan; only resource_changes is used.
package plan_iam_test

import data.plan_iam
import rego.v1

policy_change(type, address, document) := {
	"address": address,
	"type": type,
	"change": {"actions": ["create"], "after": {"policy": json.marshal(document)}},
}

allowlisted_actions := [
	"xray:PutTraceSegments",
	"xray:PutSpans",
	"xray:PutSpansForIndexing",
	"cloudwatch:PutMetricData",
	"cloudwatch:GetMetricData",
	"s3:ListAllMyBuckets",
]

test_wildcard_action_is_denied if {
	denials := plan_iam.deny with input as {"resource_changes": [
		policy_change("aws_iam_policy", "aws_iam_policy.service_star", {
			"Version": "2012-10-17",
			"Statement": {"Effect": "Allow", "Action": "s3:*", "Resource": "arn:aws:s3:::greeter-bucket"},
		}),
		policy_change("aws_iam_policy", "aws_iam_policy.describe_star", {
			"Version": "2012-10-17",
			"Statement": [{"Effect": "Allow", "Action": ["kms:Describe*"], "Resource": "arn:aws:kms:eu-west-2:123456789012:key/abc"}],
		}),
	]}
	some service_star in denials
	contains(service_star, "aws_iam_policy.service_star")
	some describe_star in denials
	contains(describe_star, "aws_iam_policy.describe_star")
}

test_resource_star_with_a_non_allowlisted_action_is_denied if {
	denials := plan_iam.deny with input as {"resource_changes": [policy_change("aws_iam_role_policy", "aws_iam_role_policy.mixed", {
		"Version": "2012-10-17",
		"Statement": [{"Effect": "Allow", "Action": ["xray:PutTraceSegments", "dynamodb:GetItem"], "Resource": "*"}],
	})]}
	some msg in denials
	contains(msg, "aws_iam_role_policy.mixed")
}

test_resource_star_with_only_allowlisted_actions_passes if {
	denials := plan_iam.deny with input as {"resource_changes": [
		policy_change("aws_iam_role_policy", "aws_iam_role_policy.telemetry", {
			"Version": "2012-10-17",
			"Statement": [{"Effect": "Allow", "Action": allowlisted_actions, "Resource": "*"}],
		}),
		policy_change("aws_iam_policy", "aws_iam_policy.single_allowlisted", {
			"Version": "2012-10-17",
			"Statement": {"Effect": "Allow", "Action": "s3:ListAllMyBuckets", "Resource": ["*"]},
		}),
	]}
	count(denials) == 0
}

test_inline_role_policy_is_checked if {
	denials := plan_iam.deny with input as {"resource_changes": [{
		"address": "aws_iam_role.app",
		"type": "aws_iam_role",
		"change": {"actions": ["create"], "after": {
			"name": "app",
			"assume_role_policy": json.marshal({
				"Version": "2012-10-17",
				"Statement": [{"Effect": "Allow", "Principal": {"Service": "lambda.amazonaws.com"}, "Action": "sts:AssumeRole"}],
			}),
			"inline_policy": [{"name": "everything", "policy": json.marshal({
				"Version": "2012-10-17",
				"Statement": [{"Effect": "Allow", "Action": "*", "Resource": "arn:aws:dynamodb:eu-west-2:123456789012:table/greetings"}],
			})}],
		}},
	}]}
	some msg in denials
	contains(msg, "aws_iam_role.app")
}

test_kms_key_policies_are_not_checked if {
	denials := plan_iam.deny with input as {"resource_changes": [policy_change("aws_kms_key", "module.kms_key.aws_kms_key.this", {
		"Version": "2012-10-17",
		"Statement": [{
			"Sid": "EnableRootAccount",
			"Effect": "Allow",
			"Principal": {"AWS": "arn:aws:iam::123456789012:root"},
			"Action": "kms:*",
			"Resource": "*",
		}],
	})]}
	count(denials) == 0
}
test_allow_with_notaction_is_denied if {
	denials := plan_iam.deny with input as {"resource_changes": [policy_change("aws_iam_role_policy", "aws_iam_role_policy.not_action", {
		"Version": "2012-10-17",
		"Statement": [{"Effect": "Allow", "NotAction": ["iam:*"], "Resource": "arn:aws:s3:::greeter-bucket"}],
	})]}
	some msg in denials
	contains(msg, "aws_iam_role_policy.not_action")
	contains(msg, "NotAction")
}
test_allow_with_notresource_is_denied if {
	denials := plan_iam.deny with input as {"resource_changes": [policy_change("aws_iam_policy", "aws_iam_policy.not_resource", {
		"Version": "2012-10-17",
		"Statement": {"Effect": "Allow", "Action": ["s3:GetObject"], "NotResource": "arn:aws:s3:::greeter-secrets/*"},
	})]}
	some msg in denials
	contains(msg, "aws_iam_policy.not_resource")
	contains(msg, "NotResource")
}
