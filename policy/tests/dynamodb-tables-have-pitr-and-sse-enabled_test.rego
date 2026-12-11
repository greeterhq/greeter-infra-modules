# Requirement: DynamoDB tables have PITR and SSE enabled (module-quality-gates).
# Input is a terraform show -json plan; only resource_changes is used.
package plan_dynamodb_test

import data.plan_dynamodb
import rego.v1

table(address, pitr, sse) := {
	"address": address,
	"type": "aws_dynamodb_table",
	"change": {"actions": ["create"], "after": {
		"name": "greetings",
		"point_in_time_recovery": pitr,
		"server_side_encryption": sse,
	}},
}

enabled := [{"enabled": true}]

test_table_without_pitr_is_denied if {
	denials := plan_dynamodb.deny with input as {"resource_changes": [
		table("aws_dynamodb_table.no_pitr_block", [], enabled),
		table("aws_dynamodb_table.pitr_off", [{"enabled": false}], enabled),
	]}
	some no_block in denials
	contains(no_block, "aws_dynamodb_table.no_pitr_block")
	contains(no_block, "point-in-time recovery")
	some off in denials
	contains(off, "aws_dynamodb_table.pitr_off")
	contains(off, "point-in-time recovery")
}

test_table_without_sse_is_denied if {
	denials := plan_dynamodb.deny with input as {"resource_changes": [
		table("aws_dynamodb_table.no_sse_block", enabled, []),
		table("aws_dynamodb_table.sse_off", enabled, [{"enabled": false, "kms_key_arn": ""}]),
	]}
	some no_block in denials
	contains(no_block, "aws_dynamodb_table.no_sse_block")
	contains(no_block, "server-side encryption")
	some off in denials
	contains(off, "aws_dynamodb_table.sse_off")
	contains(off, "server-side encryption")
}

test_table_with_pitr_and_sse_passes if {
	denials := plan_dynamodb.deny with input as {"resource_changes": [table("module.counter.aws_dynamodb_table.this", enabled, [{"enabled": true, "kms_key_arn": ""}])]}
	count(denials) == 0
}
