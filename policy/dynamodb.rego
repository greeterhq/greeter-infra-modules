# DynamoDB tables have PITR and SSE enabled.
#
#   conftest test --policy policy --namespace plan_dynamodb tmp/plans/<example>.json
#
# Input: a terraform show -json plan.
package plan_dynamodb

import rego.v1

tables contains rc if {
	some rc in input.resource_changes
	rc.type == "aws_dynamodb_table"
	rc.change.actions != ["delete"]
}

deny contains msg if {
	some rc in tables
	not rc.change.after.point_in_time_recovery[0].enabled == true
	msg := sprintf("%s: point-in-time recovery is not enabled", [rc.address])
}

deny contains msg if {
	some rc in tables
	not rc.change.after.server_side_encryption[0].enabled == true
	msg := sprintf("%s: server-side encryption is not enabled", [rc.address])
}
