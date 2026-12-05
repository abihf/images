
env_file="$(dirname "$0")/../.env"
[ -f "$env_file" ] && source "$env_file"

GITHUB_API="https://api.github.com"

function github_curl() {
  local headers=(
    -H "Accept: application/vnd.github+json"
    -H "X-GitHub-Api-Version: 2022-11-28"
  )

  if [ -n "${GITHUB_TOKEN:-}" ]; then
    headers+=(-H "Authorization: Bearer $GITHUB_TOKEN")
  fi

  curl -sL "${headers[@]}" "$@"
}

function get_latest_github_commit() {
  local repo="$1"
  local branch="${2:-main}"

  github_curl \
    "${GITHUB_API}/repos/${repo}/commits?per_page=1&sha=${branch}" | \
    jq -r '.[0].sha'
}

function get_github_tag_commit() {
  local repo="$1"
  local tag="$2"

  local type sha
  read -r type sha < <(github_curl "${GITHUB_API}/repos/${repo}/git/ref/tags/${tag}" | jq -r '.object | "\(.type // "") \(.sha // "")"')

  # annotated tags point to a tag object; peel it to the commit
  if [ "$type" = "tag" ]; then
    read -r type sha < <(github_curl "${GITHUB_API}/repos/${repo}/git/tags/${sha}" | jq -r '.object | "\(.type // "") \(.sha // "")"')
  fi

  [ "$type" = "commit" ] && [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { echo "could not resolve $repo@$tag to a commit" >&2; return 1; }
  echo "$sha"
}

function get_latest_github_release_tag() {
  local repo="$1"
  local only_release="${2:-false}"

  github_curl \
    "${GITHUB_API}/repos/${repo}/releases?per_page=10" | \
    jq -r --arg only_release "$only_release" '
      if $only_release == "true" then
        map(select(.prerelease | not))[0].tag_name
      else
        .[0].tag_name
      end
    '
}

function get_number_of_commits() {
  local repo="$1"
  local branch="${2:-main}"

  github_curl -I \
    "${GITHUB_API}/repos/${repo}/commits?per_page=1&sha=${branch}" \
    | grep -i '^Link:' | sed -E 's/^.*&page=([0-9]+)>; rel="last".*$/\1/'
}

function update_docker_arg() {
  local arg_name="$1"
  local new_value="$2"
  local dockerfile="$(dirname "$0")/Dockerfile"

  sed -i -E "s|^(ARG ${arg_name}=).*|\1${new_value}|" "$dockerfile"
}

function update_dhi_var() {
  local var_name="$1"
  local new_value="$2"
  local image_file="$(dirname "$0")/image.yaml"

  sed -i -E "/^vars:$/,/^[^[:space:]#]/ s/^(  ${var_name}: ).*/\1\"${new_value}\"/" "$image_file"
}
