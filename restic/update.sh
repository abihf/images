#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

RESTIC_REPO="restic/restic"
RESTIC_VERSION="$(get_latest_github_release_tag "$RESTIC_REPO" | sed 's/^v//')"
[[ "$RESTIC_VERSION" =~ ^[0-9]+(\.[0-9]+){2}$ ]] || { echo "bad restic version: $RESTIC_VERSION" >&2; exit 1; }
RESTIC_COMMIT="$(get_github_tag_commit "$RESTIC_REPO" "v$RESTIC_VERSION")"
[[ "$RESTIC_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "bad restic commit: $RESTIC_COMMIT" >&2; exit 1; }
update_dhi_var "RESTIC_VERSION" "$RESTIC_VERSION"
update_dhi_var "RESTIC_COMMIT" "$RESTIC_COMMIT"
echo "Updated Restic to $RESTIC_VERSION ($RESTIC_COMMIT)"