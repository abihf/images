#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

PAR2_REPO="animetosho/par2cmdline-turbo"
PAR2_VERSION="$(get_latest_github_release_tag "$PAR2_REPO" true | sed 's/^v//')"
[[ "$PAR2_VERSION" =~ ^[0-9]+(\.[0-9]+)+$ ]]
PAR2_COMMIT="$(get_github_tag_commit "$PAR2_REPO" "v$PAR2_VERSION")"
[[ "$PAR2_COMMIT" =~ ^[0-9a-f]{40}$ ]]

UNRAR_REPO="EDM115/unrar-alpine"
UNRAR_VERSION=$(get_latest_github_release_tag "$UNRAR_REPO")
[[ "$UNRAR_VERSION" =~ ^[0-9]+(\.[0-9]+)+$ ]]

SABNZBD_REPO="sabnzbd/sabnzbd"
SABNZBD_VERSION="$(get_latest_github_release_tag "$SABNZBD_REPO" true | sed 's/^v//')"
[[ "$SABNZBD_VERSION" =~ ^[0-9]+(\.[0-9]+)+$ ]]
# sabnzbd tags have no "v" prefix
SABNZBD_COMMIT="$(get_github_tag_commit "$SABNZBD_REPO" "$SABNZBD_VERSION")"
[[ "$SABNZBD_COMMIT" =~ ^[0-9a-f]{40}$ ]]

update_dhi_var "PAR2_COMMIT" "$PAR2_COMMIT"
update_dhi_var "UNRAR_VERSION" "$UNRAR_VERSION"
update_dhi_var "SABNZBD_COMMIT" "$SABNZBD_COMMIT"
echo "Latest par2cmdline-turbo release: $PAR2_VERSION ($PAR2_COMMIT)"
echo "Latest unrar-alpine release: $UNRAR_VERSION"
echo "Latest SABnzbd release: $SABNZBD_VERSION ($SABNZBD_COMMIT)"
