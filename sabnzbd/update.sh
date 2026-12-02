#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

PAR2_REPO="animetosho/par2cmdline-turbo"
PAR2_VERSION="$(get_latest_github_release_tag "$PAR2_REPO" true | sed 's/^v//')"
[[ "$PAR2_VERSION" =~ ^[0-9]+(\.[0-9]+)+$ ]]

UNRAR_REPO="EDM115/unrar-alpine"
UNRAR_VERSION=$(get_latest_github_release_tag "$UNRAR_REPO")
[[ "$UNRAR_VERSION" =~ ^[0-9]+(\.[0-9]+)+$ ]]

SABNZBD_REPO="sabnzbd/sabnzbd"
SABNZBD_VERSION="$(get_latest_github_release_tag "$SABNZBD_REPO" true | sed 's/^v//')"
[[ "$SABNZBD_VERSION" =~ ^[0-9]+(\.[0-9]+)+$ ]]

update_dhi_var "PAR2_VERSION" "$PAR2_VERSION"
update_dhi_var "UNRAR_VERSION" "$UNRAR_VERSION"
update_dhi_var "SABNZBD_VERSION" "$SABNZBD_VERSION"
echo "Latest par2cmdline-turbo release: $PAR2_VERSION"
echo "Latest unrar-alpine release: $UNRAR_VERSION"
echo "Latest SABnzbd release: $SABNZBD_VERSION"
