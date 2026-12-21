# Docker Images

A collection of hardened Docker images for various applications, automatically built and published to GitHub Container Registry.

## 📦 Available Images

| Application | Description |
|-------------|-------------|
| [Plex](https://www.plex.tv/) | Media server platform (with amdgpu transcoding support) |
| [Sonarr](https://sonarr.tv/) | TV show automation |
| [Radarr](https://radarr.video/) | Movie automation |
| [Lidarr](https://lidarr.audio/) | Music automation |
| [Prowlarr](https://prowlarr.com/) | Indexer manager for *arr apps |
| [SABnzbd](https://sabnzbd.org/) | Usenet binary newsreader |
| [qBittorrent](https://www.qbittorrent.org/) | BitTorrent client |
| [AdGuardHome](https://adguard.com/adguard-home/) | DNS sinkhole & ad blocker |
| [Tautulli](https://www.tautulli.com/) | Plex Media Server monitoring, analytics and notifications |
| [Restic](https://restic.net/) | Fast, secure backup program |
| [Vaultwarden](https://github.com/dani-garcia/vaultwarden) | Bitwarden-compatible password manager server |
| [Speedtest](https://github.com/librespeed/speedtest-rust) | Network speed testing (librespeed-rs) |

## 🚀 Usage

All images are published to GitHub Container Registry (GHCR). Pull them using:

```bash
docker pull ghcr.io/abihf/images/[application]:latest
```

### Examples

```bash
# Pull Plex
docker pull ghcr.io/abihf/images/plex:latest

# Pull Sonarr
docker pull ghcr.io/abihf/images/sonarr:latest

# Pull specific SHA version
docker pull ghcr.io/abihf/images/overseerr:abc123def456
```

## 🔨 Building Locally

Alpine images are defined in `image.yaml` and built with the [cbuild](https://github.com/abihf/cbuild) BuildKit frontend, selected by each file's `# syntax` line:

```bash
docker buildx build --platform linux/amd64 -f radarr/image.yaml -t my-radarr --load radarr
docker run --rm -p 7878:7878 -v radarr-config:/config my-radarr
```

Vaultwarden keeps its data in `/data`:

```bash
docker buildx build --platform linux/amd64 -f vaultwarden/image.yaml -t my-vaultwarden --load vaultwarden
docker run --rm -p 8080:8080 -v vaultwarden-data:/data my-vaultwarden
```

Alpine images that set `run-as: nonroot` in `image.yaml` run as UID 65532; the others run as root. Mount a volume at `/config` to persist data; for a bind mount, make sure the image's user can write to it.

Speedtest, Suwayomi and ubuntu-dev are built from their `Dockerfile`:

```bash
cd suwayomi/
docker build -t my-suwayomi .
```

## 🔄 CI/CD

All images are automatically built and published via GitHub Actions when:
- Changes are pushed to `main` branch affecting the application directory
- Changes are made to the workflow file
- Manually triggered via workflow dispatch

### Workflow Features

- **Build caching**: Utilizes GitHub Actions cache with workflow-scoped keys
- **Attestations**: Build provenance attestations for supply chain security
- **Optimized compression**: Uses estargz compression with force-compression
- **OCI compliance**: Images use OCI media types

### Image Tags

Each build produces two tags:
- `latest` - Latest successful build from main
- `<sha>` - Git commit SHA for version pinning

## 🏗️ Architecture

- **Base Images**: Alpine images are built with cbuild and contain only the packages they list. Dockerfile images (Speedtest, Suwayomi, ubuntu-dev) use hardened base images from `dhi.io`
- **Platform**: Built for `linux/amd64`
- **Compression**: estargz for faster cold starts
- **Security**: Attestation signatures for verifiable builds

## 📝 Adding a New Image

1. Create a directory named after the application
2. Add an `image.yaml` (cbuild, for Alpine images) or a `Dockerfile` (other bases), and an `update.sh` that bumps its versions. See [AGENT.md](AGENT.md).
3. CI picks up the new directory automatically; no workflow file is needed
4. Update this README with the new application

## 🔐 Required Secrets

Configure these secrets in your GitHub repository:

| Secret | Description |
|--------|-------------|
| `DOCKER_USER` | Username for Docker Hardened Images registry |
| `DOCKER_PASSWORD` | Password/token for Docker Hardened Images registry |

## 🔗 Links

- [GitHub Container Registry](https://github.com/abihf?tab=packages&repo_name=images)
- [Docker Hardened Images](https://dhi.io)
