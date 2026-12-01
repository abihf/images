#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

SONARR_REPO="Sonarr/Sonarr"
SONARR_BRANCH="develop"
SONARR_COMMIT=$(get_latest_github_commit "$SONARR_REPO" "$SONARR_BRANCH")
SONARR_COMMIT_COUNT=$(get_number_of_commits "$SONARR_REPO" "$SONARR_COMMIT")
[[ "$SONARR_COMMIT" =~ ^[0-9a-f]{40}$ && "$SONARR_COMMIT_COUNT" =~ ^[0-9]+$ ]]
update_dhi_var "SONARR_COMMIT" "$SONARR_COMMIT"
update_dhi_var "SONARR_REVISION" "$SONARR_COMMIT_COUNT"
update_dhi_var "SONARR_BRANCH" "$SONARR_BRANCH"
echo "Latest Sonarr commit: $SONARR_COMMIT ($SONARR_COMMIT_COUNT) on $SONARR_REPO ($SONARR_BRANCH)"
