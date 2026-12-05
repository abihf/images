#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"
PLEX_PASS=${PLEX_PASS:-xxxxxxxxxxxxxxxxxxxx}

PLEX_URL=$(curl -L \
  --header "X-Plex-Token:$PLEX_PASS" \
  'https://plex.tv/api/downloads/5.json?channel=plexpass' \
  | jq -r '.computer.Linux.releases[] | select(.build == "linux-x86_64" and .distro == "debian") | .url')
[[ "$PLEX_URL" =~ ^https://downloads\.plex\.tv/[A-Za-z0-9._/-]+\.deb$ ]] || { echo "bad PLEX_URL: $PLEX_URL" >&2; exit 1; }
# update_dhi_var's sed uses '/' as its delimiter, so escape the slashes in the URL here
update_dhi_var "PLEX_URL" "${PLEX_URL//\//\\/}"
echo "Latest Plex URL: $PLEX_URL"
