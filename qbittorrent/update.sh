#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/../utils.sh"

QBT_REPO="qbittorrent/qBittorrent"
LIBBT_REPO="arvidn/libtorrent"

# Latest stable release, e.g. release-5.3.1 -> 5.3.1
QBT_TAG=$(get_latest_github_release_tag "$QBT_REPO" true)
QBT_VERSION="${QBT_TAG#release-}"
[[ "$QBT_VERSION" =~ ^[0-9]+(\.[0-9]+){2}$ ]] || { echo "bad QBT_VERSION: $QBT_VERSION (tag: $QBT_TAG)" >&2; exit 1; }

# Latest stable 2.0.x release (the overall latest is 2.1.x), e.g. v2.0.16 -> 2.0.16
LIBBT_TAG=$(github_curl "${GITHUB_API}/repos/${LIBBT_REPO}/releases?per_page=30" | jq -r '
  map(select((.prerelease | not) and (.tag_name | test("^v2\\.0\\.[0-9]+$"))))[0].tag_name // empty
')
LIBBT_VERSION="${LIBBT_TAG#v}"
[[ "$LIBBT_VERSION" =~ ^[0-9]+(\.[0-9]+){2}$ ]] || { echo "bad LIBBT_VERSION: $LIBBT_VERSION (tag: $LIBBT_TAG)" >&2; exit 1; }

QBT_COMMIT=$(get_github_tag_commit "$QBT_REPO" "release-${QBT_VERSION}")
[[ "$QBT_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "bad QBT_COMMIT: $QBT_COMMIT" >&2; exit 1; }

LIBBT_COMMIT=$(get_github_tag_commit "$LIBBT_REPO" "v${LIBBT_VERSION}")
[[ "$LIBBT_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "bad LIBBT_COMMIT: $LIBBT_COMMIT" >&2; exit 1; }

update_dhi_var "QBT_VERSION" "$QBT_VERSION"
update_dhi_var "QBT_COMMIT" "$QBT_COMMIT"
update_dhi_var "LIBBT_VERSION" "$LIBBT_VERSION"
update_dhi_var "LIBBT_COMMIT" "$LIBBT_COMMIT"
echo "qBittorrent: $QBT_VERSION ($QBT_COMMIT)"
echo "libtorrent: $LIBBT_VERSION ($LIBBT_COMMIT)"
