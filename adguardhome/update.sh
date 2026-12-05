#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

ADGUARDHOME_REPO="AdguardTeam/AdGuardHome"
ADGUARDHOME_BRANCH="master"
ADGUARDHOME_COMMIT=$(get_latest_github_commit "$ADGUARDHOME_REPO" "$ADGUARDHOME_BRANCH")
[[ "$ADGUARDHOME_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "bad ADGUARDHOME_COMMIT: $ADGUARDHOME_COMMIT" >&2; exit 1; }
update_dhi_var "ADGUARDHOME_COMMIT" "$ADGUARDHOME_COMMIT"
echo "Latest AdGuardHome commit on $ADGUARDHOME_REPO ($ADGUARDHOME_BRANCH): $ADGUARDHOME_COMMIT"
