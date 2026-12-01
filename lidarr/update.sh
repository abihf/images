#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

LIDARR_REPO="Lidarr/Lidarr"
LIDARR_VERSION="$(get_latest_github_release_tag "$LIDARR_REPO" true | sed 's/^v//')"
[[ "$LIDARR_VERSION" =~ ^[0-9]+(\.[0-9]+){3}$ ]]
update_dhi_var "LIDARR_VERSION" "$LIDARR_VERSION"
echo "Updated Lidarr version to $LIDARR_VERSION"
