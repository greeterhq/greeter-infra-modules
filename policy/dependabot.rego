# Dependabot covers terraform and github-actions weekly.
#
#   conftest test --policy policy --namespace dependabot .github/dependabot.yml
#
# Input: the single dependabot.yml document. Requires a terraform entry with
# directories ["/modules/*"] and a github-actions entry, each weekly and each
# with a group whose update-types are exactly minor and patch.
package dependabot

import rego.v1

weekly_minor_and_patch(entry) if {
	entry.schedule.interval == "weekly"
	some group in entry.groups
	{update_type | some update_type in group["update-types"]} == {"minor", "patch"}
}

terraform_covered if {
	some entry in input.updates
	entry["package-ecosystem"] == "terraform"
	entry.directories == ["/modules/*"]
	weekly_minor_and_patch(entry)
}

actions_covered if {
	some entry in input.updates
	entry["package-ecosystem"] == "github-actions"
	weekly_minor_and_patch(entry)
}

deny contains msg if {
	not terraform_covered
	msg := "dependabot.yml needs a terraform entry with directories [\"/modules/*\"], a weekly schedule and a minor/patch group"
}

deny contains msg if {
	not actions_covered
	msg := "dependabot.yml needs a github-actions entry with a weekly schedule and a minor/patch group"
}
