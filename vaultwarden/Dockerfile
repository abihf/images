ARG VAULTWARDEN_VERSION="1.37.5"
ARG VAULTWARDEN_COMMIT="6ed6921cc2b0e03b4d74189574d2a5e71c512e97"
ARG WEB_VAULT_VERSION="2026.10.1"

FROM alpine AS source-web
ARG WEB_VAULT_VERSION
WORKDIR /src
ADD https://github.com/dani-garcia/bw_web_builds/releases/download/v${WEB_VAULT_VERSION}/bw_web_v${WEB_VAULT_VERSION}.tar.gz /src/bw-web.tar.gz
RUN tar -xf bw-web.tar.gz

FROM alpine AS source-server
ARG VAULTWARDEN_COMMIT
ADD https://github.com/dani-garcia/vaultwarden.git#${VAULTWARDEN_COMMIT} /app

FROM lukemathwalker/cargo-chef:latest-rust-alpine AS chef
WORKDIR /app
COPY --link --from=source-server /app/rust-toolchain.toml /app/rust-toolchain.toml
RUN rustup show

FROM chef AS planner
COPY --link --from=source-server /app /app
RUN cargo chef prepare --recipe-path recipe.json

FROM chef AS builder 
RUN apk add --no-cache musl-dev openssl-dev openssl-libs-static libgcc-static mold
COPY --link --from=planner /app/recipe.json recipe.json
ENV RUSTFLAGS="-C target-feature=+crt-static -C link-arg=-fuse-ld=mold"
ENV CARGO_PROFILE_RELEASE_LTO=off
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/usr/local/cargo/git \
    --mount=type=cache,target=/app/target \
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS=$(nproc) \
    cargo chef cook --target x86_64-unknown-linux-musl \
      --release \
      --recipe-path recipe.json \
      --features "sqlite,enable_mimalloc"
COPY --link --from=source-server /app /app
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/usr/local/cargo/git \
    --mount=type=cache,target=/app/target \
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS=$(nproc) \
    cargo build --release --target x86_64-unknown-linux-musl --bin vaultwarden --features "sqlite,enable_mimalloc" && \
    cp target/x86_64-unknown-linux-musl/release/vaultwarden /app/vaultwarden

FROM scratch
COPY --link --from=builder /app/vaultwarden /vaultwarden
COPY --link --from=source-web /src/web-vault /web-vault
VOLUME /data
EXPOSE 8080
ENV DATA_FOLDER=/data
ENV WEB_VAULT_FOLDER=/web-vault
ENV ROCKET_ADDRESS=0.0.0.0
ENV ROCKET_PORT="8080"
ENV ROCKET_PROFILE=release
CMD ["/vaultwarden"]