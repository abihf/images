#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

TAUTULLI_REPO="Tautulli/Tautulli"
TAUTULLI_VERSION="$(get_latest_github_release_tag "$TAUTULLI_REPO" true | sed 's/^v//')"
[[ "$TAUTULLI_VERSION" =~ ^[0-9]+(\.[0-9]+){2}$ ]] || { echo "bad tautulli version: $TAUTULLI_VERSION" >&2; exit 1; }
TAUTULLI_COMMIT="$(get_github_tag_commit "$TAUTULLI_REPO" "v$TAUTULLI_VERSION")"
[[ "$TAUTULLI_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "bad tautulli commit: $TAUTULLI_COMMIT" >&2; exit 1; }
update_dhi_var "TAUTULLI_VERSION" "$TAUTULLI_VERSION"
update_dhi_var "TAUTULLI_COMMIT" "$TAUTULLI_COMMIT"
echo "Updated Tautulli to $TAUTULLI_VERSION ($TAUTULLI_COMMIT)"
