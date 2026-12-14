# IAM identity policies have no wildcards.
#
#   conftest test --policy policy --namespace plan_iam tmp/plans/<example>.json
#
# Input: a terraform show -json plan. Checks aws_iam_policy and
# aws_iam_role_policy `policy`, and every aws_iam_role `inline_policy`. Denies any
# action containing "*", Resource "*" unless every action of the statement
# is in the allowlist below (actions that support no resource types), and any
# Allow statement that uses NotAction or NotResource. KMS key
# policies are not identity policies and are not read. Policy documents that are
# unknown at plan time cannot be checked.
package plan_iam

import rego.v1

resource_star_allowlist := {
	"xray:PutTraceSegments",
	"xray:PutSpans",
	"xray:PutSpansForIndexing",
	"cloudwatch:PutMetricData",
	"cloudwatch:GetMetricData",
	"s3:ListAllMyBuckets",
}

as_array(value) := value if is_array(value)

as_array(value) := [value] if not is_array(value)

changes contains rc if {
	some rc in input.resource_changes
	rc.change.actions != ["delete"]
}

documents contains [rc.address, rc.change.after.policy] if {
	some rc in changes
	rc.type in {"aws_iam_policy", "aws_iam_role_policy"}
	is_string(rc.change.after.policy)
}

documents contains [rc.address, inline.policy] if {
	some rc in changes
	rc.type == "aws_iam_role"
	some inline in rc.change.after.inline_policy
	is_string(inline.policy)
}

statements contains [address, statement] if {
	some [address, text] in documents
	some statement in as_array(json.unmarshal(text).Statement)
}

deny contains msg if {
	some [address, statement] in statements
	statement.Effect == "Allow"
	some key in {"NotAction", "NotResource"}
	object.get(statement, key, null) != null
	msg := sprintf("%s: Allow statement uses %s, which grants more than it lists", [address, key])
}

deny contains msg if {
	some [address, statement] in statements
	some action in as_array(statement.Action)
	contains(action, "*")
	msg := sprintf("%s: IAM policy action %q contains \"*\"", [address, action])
}

deny contains msg if {
	some [address, statement] in statements
	"*" in as_array(statement.Resource)
	some action in as_array(statement.Action)
	not action in resource_star_allowlist
	msg := sprintf("%s: Resource \"*\" with action %q, which is not in the allowlist", [address, action])
}
