FROM dhi.io/python:3.14-debian13-dev AS build

RUN apt-get update && apt-get install -y --no-install-recommends gcc libc6-dev ccache && rm -rf /var/lib/apt/lists/*
RUN --mount=type=cache,target=/root/.cache/pip \
    python3 -m pip install --break-system-packages 'Nuitka[onefile]==4.4.1' patchelf==0.19.3.0 zstandard

WORKDIR /app
ARG TAUTULLI_VERSION=2.19.1
ADD --link https://github.com/Tautulli/Tautulli.git#v${TAUTULLI_VERSION} /app
RUN --mount=type=cache,target=/root/.cache/Nuitka \
    PYTHONPATH=/app/lib python3 -m nuitka \
      --onefile --assume-yes-for-downloads --jobs=6 --lto=no \
      --output-dir=/out --output-filename=tautulli \
      --include-data-dir=data=data \
      --include-data-files=CHANGELOG.md=CHANGELOG.md \
      --include-data-files=LICENSE=LICENSE \
      --include-package-data=certifi \
      --include-package-data=ipwhois \
      --include-package-data=tzdata \
      --include-module=cheroot.ssl.builtin \
      Tautulli.py && mkdir /out/config

FROM dhi.io/static:20250419-glibc-debian13

COPY --from=build /out/tautulli /usr/local/bin/tautulli
# Nuitka leaves zlib as a system dependency.
COPY --from=build /usr/lib/x86_64-linux-gnu/libz.so.1 /usr/lib/x86_64-linux-gnu/libz.so.1
COPY --chown=65532:65532 --from=build /out/config /config
ENV TAUTULLI_DOCKER=True TZ=UTC

VOLUME ["/config"]
EXPOSE 8181

CMD ["/usr/local/bin/tautulli", "--nolaunch", "--datadir", "/config"]
