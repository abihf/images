#!/usr/bin/env bash
# Tests for utils.sh helpers. Run: bash utils_test.sh
set -uo pipefail

root=$(cd "$(dirname "$0")" && pwd)
fail=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then echo "ok   - $1"; else fail=1; echo "FAIL - $1"; printf '  expected: %s\n  actual:   %s\n' "$2" "$3"; fi
}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# --- update_dhi_var ---
app="$tmp/app"; mkdir "$app"
cat > "$app/image.yaml" <<'EOF'
vars:
  PLEX_URL: "https://old/x.deb"
  OTHER: "1"
env:
  PLEX_URL: keep
EOF
want='vars:
  PLEX_URL: "https://downloads.plex.tv/a/b.deb"
  OTHER: "1"
env:
  PLEX_URL: keep'
url=https://downloads.plex.tv/a/b.deb
esc=${url//\//\\/}  # same escaping as plex/update.sh
# $0 is the app's script path, so update_dhi_var edits "$app/image.yaml"
upd() { bash -c 'source "$1/utils.sh"; update_dhi_var PLEX_URL "$2"' "$app/update.sh" "$root" "$esc"; }
upd
check "update_dhi_var changes only vars PLEX_URL" "$want" "$(cat "$app/image.yaml")"
upd
check "update_dhi_var is idempotent" "$want" "$(cat "$app/image.yaml")"

# --- get_github_tag_commit ---
# utils.sh sources ../.env relative to this file; no such file exists, so it is a no-op.
source "$root/utils.sh"
A=$(printf 'a%.0s' {1..40}); C=$(printf 'c%.0s' {1..40})
T1=$(printf 'd%.0s' {1..40}); T2=$(printf 'e%.0s' {1..40}); T3=$(printf 'f%.0s' {1..40})
github_curl() { # stub: URL is the last argument
  case "${*: -1}" in
    */git/ref/tags/light)  echo "{\"object\":{\"type\":\"commit\",\"sha\":\"$A\"}}" ;;
    */git/ref/tags/annot)  echo "{\"object\":{\"type\":\"tag\",\"sha\":\"$T1\"}}" ;;
    */git/tags/$T1)        echo "{\"object\":{\"type\":\"commit\",\"sha\":\"$C\"}}" ;;
    */git/ref/tags/nested) echo "{\"object\":{\"type\":\"tag\",\"sha\":\"$T2\"}}" ;;
    */git/tags/$T2)        echo "{\"object\":{\"type\":\"tag\",\"sha\":\"$T3\"}}" ;;
    *) echo '{"message":"Not Found"}' ;;
  esac
}
out=$(get_github_tag_commit o/r light); check "lightweight tag prints commit sha" "$A" "$out"
out=$(get_github_tag_commit o/r annot); check "annotated tag peels to commit sha" "$C" "$out"
out=$(get_github_tag_commit o/r missing 2>/dev/null); rc=$?
check "missing tag prints nothing" "" "$out"
check "missing tag exits 1" 1 "$rc"
get_github_tag_commit o/r nested >/dev/null 2>&1; rc=$?
check "nested tag (tag->tag) exits 1" 1 "$rc"

# --- qbittorrent/update.sh with a stubbed curl (no network) ---
q="$tmp/q"; mkdir -p "$q/qbittorrent" "$q/bin"
cp "$root/utils.sh" "$q/"; cp "$root/qbittorrent/update.sh" "$q/qbittorrent/"
fx="$q/fixture.yaml"
printf 'vars:\n  LIBBT_VERSION: "0"\n  LIBBT_COMMIT: "0"\n  QBT_VERSION: "0"\n  QBT_COMMIT: "0"\n' > "$fx"
cat > "$q/bin/curl" <<EOF
#!/usr/bin/env bash
case "\${*: -1}" in
  */qBittorrent/releases*)   echo '[{"tag_name":"release-5.4.0rc1","prerelease":true},{"tag_name":"release-5.3.1","prerelease":false}]' ;;
  */libtorrent/releases*)    echo "\${LT_RELEASES}" ;;
  */git/ref/tags/release-*)  echo "{\"object\":{\"type\":\"commit\",\"sha\":\"$A\"}}" ;;
  */git/ref/tags/v*)         echo "{\"object\":{\"type\":\"commit\",\"sha\":\"$C\"}}" ;;
  *)                         echo '{"message":"Not Found"}' ;;
esac
EOF
chmod +x "$q/bin/curl"
# reset the fixture before each run; GITHUB_TOKEN is unset so the auth header never matters
upd() { cp "$fx" "$q/qbittorrent/image.yaml"; env -u GITHUB_TOKEN PATH="$q/bin:$PATH" LT_RELEASES="$1" bash "$q/qbittorrent/update.sh" >/dev/null 2>&1; }
want_ok=$(printf 'vars:\n  LIBBT_VERSION: "2.0.16"\n  LIBBT_COMMIT: "%s"\n  QBT_VERSION: "5.3.1"\n  QBT_COMMIT: "%s"\n' "$C" "$A")
upd '[{"tag_name":"v2.1.3","prerelease":false},{"tag_name":"v2.0.17rc1","prerelease":true},{"tag_name":"v2.0.16","prerelease":false}]'; rc=$?
check "qbittorrent update.sh exits 0" 0 "$rc"
check "qbittorrent update.sh picks stable 5.3.1 and 2.0.16" "$want_ok" "$(cat "$q/qbittorrent/image.yaml")"
upd '[{"tag_name":"v2.1.3","prerelease":false}]'; rc=$?
check "no stable 2.0.x release fails" 1 "$rc"
check "failed update leaves image.yaml unchanged" "$(cat "$fx")" "$(cat "$q/qbittorrent/image.yaml")"

exit "$fail"
