# IAM identity policies have no wildcards.
#
#   conftest test --policy policy --namespace plan_iam tmp/plans/<example>.json
#
# Input: a terraform show -json plan. Checks aws_iam_policy and
# aws_iam_role_policy `policy`, and every aws_iam_role `inline_policy`. Denies any
# action containing "*", Resource "*" unless every action of the statement
# is in the allowlist below (actions that support no resource types), and any
# Allow statement that uses NotAction or NotResource. cloudwatch:PutMetricData
# supports no resource types either, but it is not on the allowlist: on
# Resource "*" it is allowed only when the statement has a StringEquals condition
# on cloudwatch:namespace whose value is a non-empty string or a non-empty list of
# non-empty strings. Any other operator or key does not count, and the rule does
# not fix which namespace. KMS key
# policies are not identity policies and are not read. Policy documents that are
# unknown at plan time cannot be checked.
package plan_iam

import rego.v1

resource_star_allowlist := {
	"xray:PutTraceSegments",
	"xray:PutSpans",
	"xray:PutSpansForIndexing",
	"cloudwatch:GetMetricData",
	"s3:ListAllMyBuckets",
}

# On Resource "*", this action is allowed only under a namespace limit.
namespace_limited_action := "cloudwatch:PutMetricData"

valid_namespaces(value) if {
	is_string(value)
	value != ""
}

valid_namespaces(value) if {
	is_array(value)
	count(value) > 0
	every member in value {
		is_string(member)
		member != ""
	}
}

# Only StringEquals counts. A missing or non-object Condition, or a missing key,
# leaves this undefined, so the statement is not limited.
namespace_limited(statement) if {
	valid_namespaces(statement.Condition.StringEquals["cloudwatch:namespace"])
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
	action != namespace_limited_action
	not action in resource_star_allowlist
	msg := sprintf("%s: Resource \"*\" with action %q, which is not in the allowlist", [address, action])
}

deny contains msg if {
	some [address, statement] in statements
	"*" in as_array(statement.Resource)
	namespace_limited_action in as_array(statement.Action)
	not namespace_limited(statement)
	msg := sprintf("%s: Resource \"*\" with action %q requires a StringEquals condition on cloudwatch:namespace with a non-empty namespace", [address, namespace_limited_action])
}
