#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

VAULTWARDEN_REPO="dani-garcia/vaultwarden"

# vaultwarden tags have no "v" prefix
VAULTWARDEN_VERSION="$(get_latest_github_release_tag "$VAULTWARDEN_REPO" true)"
[[ "$VAULTWARDEN_VERSION" =~ ^[0-9]+(\.[0-9]+){2}$ ]] || { echo "bad VAULTWARDEN_VERSION: $VAULTWARDEN_VERSION" >&2; exit 1; }
VAULTWARDEN_COMMIT="$(get_github_tag_commit "$VAULTWARDEN_REPO" "$VAULTWARDEN_VERSION")"
[[ "$VAULTWARDEN_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "bad VAULTWARDEN_COMMIT: $VAULTWARDEN_COMMIT" >&2; exit 1; }

# Use the web vault version pinned by this vaultwarden release, so server and web vault stay compatible
WEB_VAULT_VERSION="$(curl -fsSL "https://raw.githubusercontent.com/${VAULTWARDEN_REPO}/${VAULTWARDEN_COMMIT}/docker/DockerSettings.yaml" \
  | sed -nE 's/^vault_version: *"?v?([^"]+)"?.*$/\1/p')"
[[ "$WEB_VAULT_VERSION" =~ ^[0-9]+(\.[0-9]+){2}[a-z0-9.-]*$ ]] || { echo "bad WEB_VAULT_VERSION: $WEB_VAULT_VERSION" >&2; exit 1; }

update_docker_arg "VAULTWARDEN_VERSION" "\"$VAULTWARDEN_VERSION\""
update_docker_arg "VAULTWARDEN_COMMIT" "\"$VAULTWARDEN_COMMIT\""
update_docker_arg "WEB_VAULT_VERSION" "\"$WEB_VAULT_VERSION\""
echo "Updated vaultwarden to $VAULTWARDEN_VERSION ($VAULTWARDEN_COMMIT), web vault $WEB_VAULT_VERSION"
