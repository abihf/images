# AGENT.md: Building secure images on dhi.io

Rules for adding or changing images in this repo. Base images come from Docker Hardened Images (`dhi.io`). Look at an existing image (`sonarr`, `restic`, `suwayomi`) before writing a new one.

## Layout

```
<app>/
  image.yaml   # the image, as a DHI definition (preferred), or
  Dockerfile   # the image, as a classic build
  update.sh    # bumps versions in image.yaml vars or Dockerfile ARGs
utils.sh       # helpers: get_latest_github_release_tag, get_latest_github_commit, update_docker_arg, update_dhi_var
update-all.sh  # runs every */update.sh
dhi.spec.json  # JSON schema for image.yaml, used for validation
```

- Published to `ghcr.io/abihf/images/<app>` (`:latest` and `:<git sha>`), `linux/amd64` only.
- CI (`.github/workflows/build.yml`) builds only the directories whose `image.yaml` or `Dockerfile` changed, preferring `image.yaml` when both exist. It also generates an SBOM and a provenance attestation.
- `scan.yml` runs Trivy weekly. Findings are CRITICAL and HIGH.
- Add a row to the README table for each new image.

## Choosing a base

- Use `dhi.io/...` for every stage. The exception is `ubuntu-dev`, which is a dev image and pins `ubuntu` by digest.
- **Runtime stage:** use the smallest DHI image that already contains what the app needs, for example `dhi.io/eclipse-temurin:27-alpine` for a JAR. Use `dhi.io/alpine-base:<ver>-dev` only if you must `apk add` something.
- **Build stages:** use `-dev` or `-sdk` variants, for example `golang:*-alpine*-dev`, `dotnet:*-sdk-alpine*` and `node:*-alpine*-dev`. Never ship them as the final stage.
- Pin the exact tag (`3.24`, `1.26-alpine3.24-dev`). Never use `latest`. For non-DHI bases, also pin `@sha256:` and write an `update.sh` that refreshes it.
- Check that the tag exists first: `docker buildx imagetools inspect dhi.io/<name>:<tag>`. This needs `docker login dhi.io`.

## DHI YAML definitions

A Docker Hardened Image definition is a declarative YAML file, built by the `dhi.io/build` frontend instead of the Dockerfile parser. Prefer it for new images. Use `Dockerfile` only when the build needs something the definition cannot express.

### Skeleton

```yaml
# syntax=dhi.io/build:2-alpine3.24

name: My App
image: ghcr.io/abihf/images/my-app
variant: runtime
tags:
  - ${APP_VERSION}
platforms:
  - linux/amd64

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
    - '!busybox'
    - ca-certificates-bundle
    - tini
  builds:
    - name: app
      contents:
        packages:
          - busybox-binsh
          - libarchive-tools
        files:
          - url: https://github.com/org/app/releases/download/v${APP_VERSION}/app_${APP_VERSION}.tar.gz
            path: /app.tar.gz
            uid: 0
            gid: 0
      pipeline:
        - name: extract
          runs: |
            set -eux -o pipefail
            bsdtar -xf /app.tar.gz -C /
      outputs:
        - source: /app
          target: /app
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

work-dir: /app
ports:
  - 8080/tcp

entrypoint:
  - /sbin/tini
  - --
cmd:
  - /app/app
  - --data=/config
```

### Rules and gotchas

- The `# syntax=` line selects the frontend version and the distro: `2-alpine3.24`, `2-alpine3.23`, `2-debian13`, and so on. It must match the package repositories.
- `variant: runtime` is the production image. Set `accounts.run-as: nonroot` (UID 65532), exclude the shell and package manager, and do anything that needs them in `contents.builds`, copying only the resulting files into the image with `outputs`.
- Package exclusions use `!`: `- '!busybox'`, `- '!busybox-binsh'`, `- '!ssl_client'`. Exclude the shell and package manager unless the app really needs them, then check with `docker export <container> | tar -t`.
- Alpine's `icu-data-en` depends on `/bin/sh`; use `icu-data-full` instead to keep BusyBox out. ICU data is the largest library cost, so only add it when the app needs it.
- A build stage's pipeline runs with `/bin/sh`, so include `busybox-binsh` in that stage's `packages`. Pipeline steps have no network by default; add `privileged: true` for `pip`, `npm`, `dotnet restore` and similar downloads. Keep it off for compile and assemble steps.
- Downloads use `files`, not `curl`: `url`, `path`, `uid`, `gid`, optional `checksum` (a `sha256:` digest or, for `git+https://...#<commit>` URLs, the commit). Use `git+https://github.com/org/repo.git#${COMMIT}` with `checksum: ${COMMIT}` for source checkouts.
- `contents.builds[].caches` is a list of `{path, sharing}`. Use `sharing: locked` for dependency caches that must not be written concurrently.
- For a stage that installs Python wheels, add the interpreter's headers (`python-3.14-dev` on Alpine) or Nuitka/C extensions will not compile.
- `paths` creates files (`type: file` with `content`), directories (`type: directory`), and symlinks (`type: symlink`). Set `uid`/`gid`/`mode` explicitly; modes are octal strings such as `"0755"`.
- There is no `volumes` field. The frontend does not emit Docker `VOLUME` metadata, so create the directory with `paths` and document the mount. Containers that need persistence must mount `/config` explicitly.
- `tags` and other values support `${VAR}` from `vars`. Keep the version in `vars` so `update_dhi_var` can rewrite it.
- `entrypoint`/`cmd` are exec-form lists. Use absolute paths for binaries copied in at build time.
- `environment` sets image env vars; `work-dir` sets the working directory.

### Validate and build

```bash
mise exec -- yajsv -s dhi.spec.json <app>/image.yaml
docker buildx build --platform linux/amd64 -f <app>/image.yaml -t my-app:test --load <app>
```

The `.vscode/settings.json` config points the YAML extension at the same schema for inline validation. `dhi.spec.json` is the schema from the catalog, vendored into this repo.

## Multi-stage pattern

In `image.yaml`, stages are `contents.builds` and artifacts move into the image with `outputs`. In a Dockerfile, the same rules apply with stages and `COPY --from`.

1. Fetch the source in its own stage and build in a `-dev` or `-sdk` stage.
2. Copy only the artifacts into the final stage: `COPY --link --chmod=0755 --from=builder /app/bin /usr/bin/app`.
3. Set `ENV SOURCE_DATE_EPOCH=0` in build stages so builds are reproducible.
4. Use cache mounts for package managers, so caches stay out of layers:
   `RUN --mount=type=cache,target=/go/pkg/mod ...`
5. Make the binary small and reproducible, for example Go `-ldflags "-s -w" --trimpath`. Target `GOAMD64=v3`, since only amd64 is built.
6. Use `ADD --link` and `COPY --link` so layers stay independent and cache well.

## Runtime hardening

These rules apply to both formats; the syntax below is Dockerfile, with `contents.packages`, `entrypoint`, `paths`, and `environment` as the `image.yaml` equivalents.

- **Non-root:** DHI images already define a `nonroot` user. Don't switch back to root in the final stage. Files copied in must be readable and, where needed, executable by that user. Use `--chmod=0755` or `--chmod=0644` on `ADD` and `COPY`. Most past permission bugs (e.g. `suwayomi`) came from missing `--chmod`.
- **Packages:** install the minimum, with `apk add --no-cache`. Don't add shells, compilers, curl, wget or sudo to the final stage.
- **Writable paths:** declare data paths with `VOLUME` or document them. The app must not need to write anywhere else. Set `HOME` or app data paths explicitly if the app writes to home.
- **PID 1:** use `tini` as the entrypoint for apps that spawn children: `ENTRYPOINT ["tini", "--"]`.
- **Telemetry:** disable runtime telemetry and diagnostics, for example `COMPlus_EnableDiagnostics=0`.
- **Secrets:** never put them in `ARG`, `ENV` or `COPY`. Build args are visible in image history. Pass runtime secrets as environment variables or files at deploy time.
- **Ports:** only `EXPOSE` the ports the app actually listens on.
- Prefer the exec form of `CMD` and `ENTRYPOINT`.

## Supply chain

- Fetch sources at a pinned commit or tag: `ADD --link https://github.com/org/repo.git#${COMMIT} /app` for a Dockerfile, or `files: [{url: "git+https://github.com/org/repo.git#${COMMIT}", checksum: ${COMMIT}, path: ...}]` for `image.yaml`. Release binaries go through a pinned version variable.
- No `curl | sh`, no unpinned downloads, and no `latest`.
- Every version, commit and digest lives in a variable so `update.sh` can rewrite it: `ARG NAME=value` on its own line in a Dockerfile, `NAME: "value"` under `vars:` in `image.yaml`.
- Redeclare an `ARG` inside each stage that uses it. In `image.yaml`, `${VAR}` substitution is available throughout the file.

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
- Validate fetched versions before writing them, for example `[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){3}$ ]]` for a 4-part release or `[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]]` for a commit. An empty API response must fail instead of blanking the file.
- `update-all.sh` picks up every `*/update.sh` automatically.
- Commit messages are `<app>: <change>`, for example `suwayomi: fix jar permissions`.

## Minimal example

DHI YAML (`<app>/image.yaml`), the default choice:

```yaml
# syntax=dhi.io/build:2-alpine3.24

name: My App
image: ghcr.io/abihf/images/my-app
variant: runtime
tags:
  - ${APP_VERSION}
platforms:
  - linux/amd64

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
    - '!busybox'
    - '!busybox-binsh'
    - '!ssl_client'
    - ca-certificates-bundle
    - tini
  builds:
    - name: app
      contents:
        packages:
          - busybox-binsh
          - libarchive-tools
        files:
          - url: https://github.com/org/app/releases/download/v${APP_VERSION}/app_${APP_VERSION}.tar.gz
            path: /app.tar.gz
            uid: 0
            gid: 0
      pipeline:
        - name: extract
          runs: |
            set -eux -o pipefail
            bsdtar -xf /app.tar.gz -C /
      outputs:
        - source: /app
          target: /app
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

work-dir: /app
ports:
  - 8080/tcp

entrypoint:
  - /sbin/tini
  - --
cmd:
  - /app/app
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

1. The definition validates: `mise exec -- yajsv -s dhi.spec.json <app>/image.yaml` when the image has one.
2. The build succeeds: `docker buildx build --platform linux/amd64 -f <app>/image.yaml -t <app>:test --load <app>`, or `docker build ./<app>` for a Dockerfile.
3. The container runs as non-root: `docker inspect <image> --format '{{.Config.User}}'` reports `65532`.
4. The app starts and can write to its volume paths when run as the intended user, with a fresh volume mounted at its data path.
5. The runtime image contains no shell, package manager, or build tools: `docker export <container> | tar -t` shows no `busybox`, `sh`, `apk`, compilers, or package caches.
6. `trivy image <image>` shows no new CRITICAL or HIGH findings. If a finding is unfixable, note why in the PR.
7. `docker images` shows a size in line with similar images here. If it is much larger, something build-only leaked into the final stage.
8. `bash <app>/update.sh` runs cleanly, changes only the version values, and is idempotent when run twice.
