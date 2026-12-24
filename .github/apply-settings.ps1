# Run once after `gh auth login`. Applies repo security settings + branch ruleset.
$repo = "neohzhi/dusttrail"
gh api -X PATCH repos/$repo -f delete_branch_on_merge=true -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false -F has_wiki=false
'{"security_and_analysis":{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"}}}' | gh api -X PATCH repos/$repo --input -
gh api -X PUT repos/$repo/vulnerability-alerts
gh api -X PUT repos/$repo/automated-security-fixes
gh api -X PUT repos/$repo/private-vulnerability-reporting
gh api -X PUT repos/$repo/actions/permissions/workflow -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false
gh api -X POST repos/$repo/rulesets --input .github/rulesets/protect-main.json

