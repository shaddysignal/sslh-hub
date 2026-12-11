#!/bin/sh
# Apply the GitHub repository settings that the CI pipeline's protections rely on.
#
#   .github/scripts/repo-settings.sh [OWNER/REPO]
#
# Needs the GitHub CLI (gh), logged in with admin rights on the repository.
# Without an argument it acts on the repository of the current directory.
# Every step sets a value or skips what already exists, so the script can be
# run again. Run it once the workflow that uses the "release" environment is
# on the default branch.
#
# What it sets:
#   1. Environment "release": only the default branch may use it, so only that
#      branch's workflow can read the Docker Hub secrets stored in it. (The
#      token for ghcr.io is not a stored secret and is not covered by this.)
#   2. Actions: only GitHub's own actions and docker/* may run.
#   3. Workflow token: read-only unless a job asks for more; Actions cannot
#      approve pull requests.
#   4. Workflows on pull requests from forks wait for approval.
#   5. Dependabot alerts and security updates are on.
#   6. Ruleset for the default branch: no force pushes, no deletion, changes
#      arrive through a pull request on which the Lint and Build and test jobs
#      have passed. No approval by a second person is required.
#
# Secrets are not touched. Afterwards store the Docker Hub credentials in the
# environment and delete the repository-level copies:
#
#   gh secret set DOCKERHUB_USERNAME       --env release
#   gh secret set DOCKERHUB_TOKEN          --env release   # read and write scope
#   gh secret set DOCKERHUB_OVERVIEW_TOKEN --env release   # read, write and delete scope
#   gh secret delete DOCKERHUB_USERNAME
#   gh secret delete DOCKERHUB_TOKEN
set -eu

if ! command -v gh >/dev/null 2>&1; then
    echo "repo-settings.sh: the GitHub CLI (gh) is required" >&2
    exit 1
fi

repo=${1:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}
# The workflow publishes from refs/heads/master only; keep the two in step.
branch=master
environment=release
ruleset="Protect $branch"

api() { gh api -H "Accept: application/vnd.github+json" "$@"; }
send() { # send METHOD PATH JSON
    printf '%s' "$3" | api -X "$1" "repos/$repo/$2" --input - >/dev/null
}

echo "$repo"

echo "1. environment '$environment': usable from '$branch' only"
# An environment that already selects its branches is left as it is, so that
# reviewers or a wait timer added to it by hand are not reset.
if [ "$(api "repos/$repo/environments/$environment" \
        --jq '.deployment_branch_policy.custom_branch_policies' 2>/dev/null)" = true ]; then
    echo "   already limited to selected branches"
else
    send PUT "environments/$environment" \
        '{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
fi
if api "repos/$repo/environments/$environment/deployment-branch-policies" \
        --jq '.branch_policies[].name' | grep -Fxq "$branch"; then
    echo "   branch policy already present"
else
    send POST "environments/$environment/deployment-branch-policies" \
        "{\"name\":\"$branch\",\"type\":\"branch\"}"
fi

echo "2. actions: GitHub's own and docker/* only"
send PUT actions/permissions '{"enabled":true,"allowed_actions":"selected"}'
send PUT actions/permissions/selected-actions \
    '{"github_owned_allowed":true,"verified_allowed":false,"patterns_allowed":["docker/*"]}'

echo "3. workflow token: read-only by default"
send PUT actions/permissions/workflow \
    '{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}'

echo "4. pull requests from forks: workflows wait for approval"
send PUT actions/permissions/fork-pr-contributor-approval \
    '{"approval_policy":"all_external_contributors"}'

echo "5. Dependabot alerts and security updates"
api -X PUT "repos/$repo/vulnerability-alerts" >/dev/null
api -X PUT "repos/$repo/automated-security-fixes" >/dev/null

echo "6. ruleset '$ruleset'"
if api "repos/$repo/rulesets" --jq '.[].name' | grep -Fxq "$ruleset"; then
    echo "   already present"
else
    send POST rulesets "$(cat <<EOF
{
  "name": "$ruleset",
  "target": "branch",
  "enforcement": "active",
  "conditions": {"ref_name": {"include": ["refs/heads/$branch"], "exclude": []}},
  "rules": [
    {"type": "deletion"},
    {"type": "non_fast_forward"},
    {"type": "pull_request", "parameters": {
      "required_approving_review_count": 0,
      "dismiss_stale_reviews_on_push": false,
      "require_code_owner_review": false,
      "require_last_push_approval": false,
      "required_review_thread_resolution": false}},
    {"type": "required_status_checks", "parameters": {
      "strict_required_status_checks_policy": false,
      "required_status_checks": [{"context": "Lint"}, {"context": "Build and test"}]}}
  ]
}
EOF
)"
fi

echo "done"
