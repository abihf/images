# AGENT.md: Building secure images

Rules for adding or changing images in this repo. Alpine images are built with the cbuild BuildKit frontend from `image.yaml`. Debian, Ubuntu and speedtest images stay on Dockerfiles, with base images from Docker Hardened Images (`dhi.io`). Look at an existing image (`sonarr`, `restic`, `suwayomi`) before writing a new one.

## Layout

```
<app>/
  image.yaml   # the image, as a cbuild definition (preferred), or
  Dockerfile   # the image, as a classic build
  update.sh    # bumps versions in image.yaml vars or Dockerfile ARGs
utils.sh       # helpers: get_latest_github_release_tag, get_latest_github_commit, get_github_tag_commit, update_docker_arg, update_dhi_var
update-all.sh  # runs every */update.sh
cbuild.schema.json  # JSON schema for image.yaml definitions
```

- Published to `ghcr.io/abihf/images/<app>` (`:latest` and `:<git sha>`), `linux/amd64` only.
- CI (`.github/workflows/build.yml`) builds only the directories whose `image.yaml` or `Dockerfile` changed, preferring `image.yaml` when both exist. It also generates an SBOM and a provenance attestation.
- `scan.yml` runs Trivy weekly. Findings are CRITICAL and HIGH.
- Add a row to the README table for each new image.

## Choosing a base

- Alpine `image.yaml` images have no base image: the runtime contains only the packages you list in `contents.packages`.
- Dockerfile images use `dhi.io/...` for every stage. The exception is `ubuntu-dev`, which is a dev image and pins `ubuntu` by digest.
- **Runtime stage:** use the smallest DHI image that already contains what the app needs, for example `dhi.io/eclipse-temurin:27-alpine` for a JAR. Use `dhi.io/alpine-base:<ver>-dev` only if you must `apk add` something.
- **Build stages:** use `-dev` or `-sdk` variants, for example `golang:*-alpine*-dev`, `dotnet:*-sdk-alpine*` and `node:*-alpine*-dev`. Never ship them as the final stage.
- Pin the exact tag (`3.24`, `1.26-alpine3.24-dev`). Never use `latest`. For non-DHI bases, also pin `@sha256:` and write an `update.sh` that refreshes it.
- Check that the tag exists first: `docker buildx imagetools inspect dhi.io/<name>:<tag>`. This needs `docker login dhi.io`.

## cbuild YAML definitions

An Alpine image definition is a declarative YAML file, built by the cbuild frontend (https://github.com/abihf/cbuild) instead of the Dockerfile parser. Prefer it for new Alpine images. Use `Dockerfile` only when the build needs something the definition cannot express.

cbuild rejects unknown keys, so there are no `variant`, `tags` or `platforms` fields; the image is always `linux/amd64`.

### Skeleton

```yaml
# syntax=ghcr.io/abihf/cbuild:1-alpine3.24

name: My App
image: ghcr.io/abihf/images/my-app

vars:
  APP_VERSION: "1.2.3"

contents:
  repositories:
    - https://dhi.io/apk/alpine/v3.24/main
    - https://dl-cdn.alpinelinux.org/alpine/v3.24/main
    - https://dl-cdn.alpinelinux.org/alpine/v3.24/community
  keyring:
    - https://dhi.io/keyring/dhi-apk@docker-0F81AD7700D99184.rsa.pub
  packages:
    - ca-certificates-bundle
    - tini
  sources:
    - name: app-dist
      url: https://github.com/org/app/releases/download/v${APP_VERSION}/app_${APP_VERSION}.tar.gz
      extract: tar
  builds:
    - name: app
      contents:
        packages:
          - busybox-binsh
      pipeline:
        - name: copy app
          copy:
            from: app-dist
            target: /app
        - name: fix mode
          runs: chmod 0755 /app/app
      outputs:
        - source: /app/app
          target: /usr/bin/app
          uid: 0
          gid: 0

accounts:
  run-as: nonroot
  users:
    - name: nonroot
      uid: 65532
      gid: 65532
  groups:
    - name: nonroot
      gid: 65532
      members:
        - nonroot

paths:
  - type: directory
    path: /config
    uid: 65532
    gid: 65532
    mode: "0755"

environment:
  SSL_CERT_FILE: /etc/ssl/certs/ca-certificates.crt

ports:
  - 8080/tcp

entrypoint:
  - /sbin/tini
  - --
cmd:
  - /usr/bin/app
  - --data=/config
```

### Rules and gotchas

- The `# syntax=` line selects the frontend version and the distro: `ghcr.io/abihf/cbuild:1-alpine3.24`. It must match the package repositories.
- The runtime image gets only the packages in `contents.packages`, so there is no shell unless you list one (for example `busybox-binsh`). Declare `accounts` with a nonroot user (UID 65532). Set `run-as: nonroot` when the app can run unprivileged; images that need root (for example restic reading backup sources, adguardhome binding ports 53 and 80, plex, qbittorrent) omit `run-as` and keep root as before. Do anything that needs a shell, compiler or fetch in `contents.builds`, copying only the resulting files into the image with build-level `outputs`.
- Gotcha: if a runtime package depends on `/bin/sh`, apk installs a shell provider (`busybox-binsh`, `dash-binsh` and `yash-binsh` all pull in busybox), so `!busybox-binsh` doesn't work. Check the dependency tree first. To avoid it, stage the needed libraries from a build stage (see qbittorrent). `icu-data-full` avoids `icu-data-en`'s `/bin/sh` dependency.
- Staged libraries have no apk database entries, so Trivy and the SBOM won't see them. Rebuild when Alpine ships fixes for them.
- Build stages have their own `contents.packages`. Top-level `contents.sources` and runtime `contents.copy` are not visible inside builds; a pipeline step must `copy` a source or another build in, or use `imports`.
- Pipeline steps have no network by default. Add `network: true` only to steps that fetch dependencies (`npm ci`, `go mod download`, `pip`). Keep it off for compile and assemble steps.
- Downloads use `contents.sources` (top-level), not `curl`. Each entry has a unique `name`, a `url`, optional `checksum` (64 hex, optionally `sha256:`-prefixed; use `sha256:${VAR}`) and optional `extract: tar|zip`. Source and build names share one namespace. Copy a source into a build with a pipeline `copy` step, or into the runtime with `contents.copy`. A copy takes `from`, `source`, `target`, optional `include`/`exclude`, `mode`, `uid`/`gid` and `link` (default `true`; use `link: false` when existing ancestor metadata or destination symlinks matter). HTTPS sources need no `network: true`.
- `mode` (octal string, e.g. `"0755"`) sets the permissions of a plain HTTPS source (default `"0644"`) or of a `copy`, where an explicit mode also applies to nested directories. Not allowed on a source with `extract` or on git sources. For an extracted archive, `chmod` in a pipeline step (see the example below), or set `mode` on the copy. An explicit copy mode also applies to nested directories, so use `"0755"` for directories when copying trees. A plain HTTPS source is one file: copies from it reject `source`, `include` and `exclude`, and need a full `target` filename.
- Git sources use `git+https://github.com/org/repo.git#${COMMIT}`, where `COMMIT` is a full 40- or 64-hex commit SHA; tags and branches are rejected. `checksum` is optional and, if set, must equal `${COMMIT}`. Git sources cannot use `extract` or `mode`.
- `keep-git-dir: true` on a git source keeps its `.git` directory. Use it only when the build needs git metadata, for example adguardhome's `version.sh`. It is omitted by default.
- Tags are not commits, so a tag-pinned source needs a `*_COMMIT` var. `update.sh` resolves it with `get_github_tag_commit` and keeps the `*_VERSION` var only if it is used for metadata.
- Caches are per step: `pipeline[].caches` is a list of `{path, id?}`. They are mutable accelerators that may start empty; required artifacts must go in build-level `outputs` or a runtime `contents.copy`.
- `cache-key` and step-level `outputs` are rejected. Dependency layers come from copies: copy only the manifests and lockfiles (`copy` with `include`), run the install, then merge the full source with a later copy. Keep `/go/pkg/mod`-style dependency stores in the stage when offline compiles matter; compiler and download caches stay as `caches`.
- `imports` mounts another build's files read-only into a step (`from`, `source`, `target`). Imports are not copied into the runtime image.
- For a stage that installs Python wheels, add the interpreter's headers (`python-3.14-dev` on Alpine) or Nuitka/C extensions will not compile.
- `paths` creates files (`type: file` with `content`) or directories (`type: directory`). Set `uid`/`gid`/`mode` explicitly; modes are octal strings such as `"0755"`.
- cbuild runtime images have no `/tmp` unless you declare it. When the app writes temp files, add a `paths` entry `type: directory`, `path: /tmp`, `mode: "0777"`. cbuild does not keep the sticky bit, so `1777` is not applied.
- There is no `volumes` field. The frontend does not emit Docker `VOLUME` metadata, so create the directory with `paths` and document the mount. Containers that need persistence must mount `/config` explicitly.
- `${VAR}` is YAML substitution in spec fields such as `url`, `checksum`, `environment`, `cmd` and `accounts`. `vars` are not forwarded to build steps and `runs` is not interpolated: pass a value a step needs with that step's `environment` (it applies to that command only), and use shell variables in `runs`. Keep versions in `vars` so `update_dhi_var` can rewrite them.
- `entrypoint`/`cmd` are exec-form lists. Use absolute paths for binaries copied in at build time.
- `environment` sets image env vars; `work-dir` sets the working directory.

### Validate and build

From the repository root, validate the definition before building. The local schema checks structure; the build checks resolved values and references between sources and stages.

```bash
app=sonarr  # replace with the app directory
mise exec -- yajsv -s cbuild.schema.json "$app/image.yaml"
docker buildx build --platform linux/amd64 -f "$app/image.yaml" --load -t "$app:local" "$app"
```

To validate all definitions, run `mise exec -- yajsv -s cbuild.schema.json */image.yaml`.

Local frontend changes are tested with a locally built cbuild frontend; see the cbuild README.

## Multi-stage pattern

In `image.yaml`, stages are `contents.builds`. Build-level `outputs` and runtime `contents.copy` move artifacts into the runtime image. In a Dockerfile, the same rules apply with stages and `COPY --from`.

1. Fetch the source in its own stage and build in a `-dev` or `-sdk` stage.
2. Copy only the artifacts into the final stage: `COPY --link --chmod=0755 --from=builder /app/bin /usr/bin/app`.
3. Set `ENV SOURCE_DATE_EPOCH=0` in build stages so builds are reproducible.
4. Use cache mounts for package managers, so caches stay out of layers:
   `RUN --mount=type=cache,target=/go/pkg/mod ...`
5. Make the binary small and reproducible, for example Go `-ldflags "-s -w" --trimpath`. Target `GOAMD64=v3`, since only amd64 is built.
6. Use `ADD --link` and `COPY --link` so layers stay independent and cache well.

cbuild equivalents, in `image.yaml`:

- Build-level `environment` sets `SOURCE_DATE_EPOCH: "0"` (and other build env) for a build.
- Step `caches` (`pipeline[].caches`) replace cache mounts.
- Build-level `outputs` copy artifacts into the runtime image. A runtime `contents.copy` can place a source or build tree instead; it replaces the equivalent build output, so never declare both for one file. Step-level `outputs` are not supported (see Rules).

## Runtime hardening

These rules apply to both formats; the syntax below is Dockerfile, with `contents.packages`, `entrypoint`, `paths`, and `environment` as the `image.yaml` equivalents.

- **Non-root:** Dockerfile images on DHI already define a `nonroot` user. cbuild images declare `accounts` with a nonroot user (uid/gid 65532). Set `run-as: nonroot` when the app can run unprivileged; images that need root omit `run-as` and stay root, as before. Don't switch to root in the final stage unless the app needs it. Files copied in must be readable and, where needed, executable by that user. Use `--chmod=0755` or `--chmod=0644` on `ADD` and `COPY`. Most past permission bugs (e.g. `suwayomi`) came from missing `--chmod`.
- **Packages:** install the minimum, with `apk add --no-cache`. Don't add shells, compilers, curl, wget or sudo to the final stage.
- **Writable paths:** declare data paths with `VOLUME` or document them. The app must not need to write anywhere else. Set `HOME` or app data paths explicitly if the app writes to home.
- **PID 1:** use `tini` as the entrypoint for apps that spawn children: `ENTRYPOINT ["tini", "--"]`.
- **Telemetry:** disable runtime telemetry and diagnostics, for example `COMPlus_EnableDiagnostics=0`.
- **Secrets:** never put them in `ARG`, `ENV` or `COPY`. Build args are visible in image history. Pass runtime secrets as environment variables or files at deploy time.
- **Ports:** only `EXPOSE` the ports the app actually listens on.
- Prefer the exec form of `CMD` and `ENTRYPOINT`.

## Supply chain

- Fetch sources at a pinned commit or tag: `ADD --link https://github.com/org/repo.git#${COMMIT} /app` for a Dockerfile. For `image.yaml`, pin a commit in `contents.sources` and `copy` it into the build:

  ```yaml
  sources:
    - name: repo
      url: git+https://github.com/org/repo.git#${COMMIT}
  ```

  Release binaries go through a pinned version variable.
- No `curl | sh`, no unpinned downloads, and no `latest`.
- Every version, commit and digest lives in a variable so `update.sh` can rewrite it: `ARG NAME=value` on its own line in a Dockerfile, `NAME: "value"` under `vars:` in `image.yaml`.
- Redeclare an `ARG` inside each stage that uses it (Dockerfile only). In `image.yaml`, `${VAR}` works in spec fields but not in `runs`; `vars` are not forwarded to build steps, so pass a value with the step's `environment`.

## update.sh

```bash
#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/../utils.sh"

VERSION="$(get_latest_github_release_tag "Org/Repo" | sed 's/^v//')"
update_dhi_var "APP_VERSION" "$VERSION"   # image.yaml
# update_docker_arg "APP_VERSION" "$VERSION"   # Dockerfile
echo "Updated app to $VERSION"
```

- `update.sh` must be idempotent and must only touch version values: `vars` entries in `image.yaml` or `ARG` lines in a `Dockerfile`.
- `update_dhi_var` rewrites only the named key inside the `vars:` block, so two images can share a `vars` name without collisions.
- Validate fetched versions before writing them, for example `[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){3}$ ]]` for a 4-part release or `[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]]` for a commit. An empty API response must fail instead of blanking the file. `get_github_tag_commit` already checks the SHA and fails on an empty response.
- `update-all.sh` picks up every `*/update.sh` automatically.
- Commit messages are `<app>: <change>`, for example `suwayomi: fix jar permissions`.

## Minimal example

cbuild YAML (`<app>/image.yaml`), the default choice:

```yaml
# syntax=ghcr.io/abihf/cbuild:1-alpine3.24

name: My App
image: ghcr.io/abihf/images/my-app

vars:
  APP_VERSION: "1.2.3"

contents:
  repositories:
    - https://dhi.io/apk/alpine/v3.24/main
    - https://dl-cdn.alpinelinux.org/alpine/v3.24/main
    - https://dl-cdn.alpinelinux.org/alpine/v3.24/community
  keyring:
    - https://dhi.io/keyring/dhi-apk@docker-0F81AD7700D99184.rsa.pub
  packages:
    - ca-certificates-bundle
    - tini
  sources:
    - name: app-dist
      url: https://github.com/org/app/releases/download/v${APP_VERSION}/app_${APP_VERSION}.tar.gz
      extract: tar
  builds:
    - name: app
      contents:
        packages:
          - busybox-binsh
      pipeline:
        - name: copy app
          copy:
            from: app-dist
            target: /app
        - name: fix mode
          runs: chmod 0755 /app/app
      outputs:
        - source: /app/app
          target: /usr/bin/app
          uid: 0
          gid: 0

accounts:
  run-as: nonroot
  users:
    - name: nonroot
      uid: 65532
      gid: 65532
  groups:
    - name: nonroot
      gid: 65532
      members:
        - nonroot

paths:
  - type: directory
    path: /config
    uid: 65532
    gid: 65532
    mode: "0755"

ports:
  - 8080/tcp

entrypoint:
  - /sbin/tini
  - --
cmd:
  - /usr/bin/app
  - --config
  - /config
```

Classic Dockerfile, when the app needs something the YAML cannot express:

```dockerfile
FROM dhi.io/golang:1.26-alpine3.24-dev AS builder
ENV SOURCE_DATE_EPOCH=0
ARG APP_VERSION=1.2.3
ADD --link https://github.com/org/app.git#v${APP_VERSION} /app
WORKDIR /app
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    GOAMD64=v3 go build -ldflags "-s -w" -trimpath -o app ./cmd/app

FROM dhi.io/alpine-base:3.24-dev
RUN apk add --no-cache tini
COPY --link --chmod=0755 --from=builder /app/app /usr/bin/app
EXPOSE 8080
VOLUME ["/config"]
ENTRYPOINT ["tini", "--"]
CMD ["app", "--config", "/config"]
```

## Verification checklist

Run these before committing:

1. Validate all `image.yaml` files from the repository root: `mise exec -- yajsv -s cbuild.schema.json */image.yaml`.
2. The build succeeds: `docker buildx build --platform linux/amd64 -f <app>/image.yaml -t <app>:test --load <app>`, or `docker build ./<app>` for a Dockerfile.
3. Images with `run-as: nonroot` run as non-root: `docker inspect <image> --format '{{.Config.User}}'` reports `nonroot` (cbuild writes the name, not the UID, into the image config). Images that omit `run-as` run as root; note that in the PR.
4. The app starts and can write to its volume paths when run as the intended user, with a fresh volume mounted at its data path.
5. The runtime image contains no shell, package manager, or build tools: `docker export <container> | tar -t` shows no `busybox`, `sh`, `apk`, compilers, or package caches. Exception: restic keeps busybox (shell parity). qbittorrent has no shell: Qt and its libraries are staged from its build stage. List kept packages in `contents.packages` and note them in the PR.
6. `trivy image <image>` shows no new CRITICAL or HIGH findings. If a finding is unfixable, note why in the PR.
7. `docker images` shows a size in line with similar images here. If it is much larger, something build-only leaked into the final stage.
8. `bash <app>/update.sh` runs cleanly, changes only the version values, and is idempotent when run twice.
