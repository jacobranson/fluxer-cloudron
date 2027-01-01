#!/bin/bash
# Opens a GitHub issue about the current workflow run, or comments on the one
# still open from an earlier failure of the same workflow.
#
# Needs GH_TOKEN with issues: write, and GitHub's own GITHUB_* variables.
set -euo pipefail

title="$GITHUB_WORKFLOW workflow is failing"
body="[This run]($GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID) did not finish. Close this issue once it's fixed; a later failure then opens a new one."

open=$(TITLE="$title" gh api "repos/$GITHUB_REPOSITORY/issues?state=open&creator=github-actions%5Bbot%5D&per_page=100" \
    --jq '[.[] | select(.title == env.TITLE) | .number][0] // empty')

if [[ -n "$open" ]]; then
    gh api "repos/$GITHUB_REPOSITORY/issues/$open/comments" -f body="$body" --jq .html_url
else
    gh api "repos/$GITHUB_REPOSITORY/issues" -f title="$title" -f body="$body" \
        -f "assignees[]=$GITHUB_REPOSITORY_OWNER" --jq .html_url
fi
