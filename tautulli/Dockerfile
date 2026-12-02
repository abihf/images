FROM dhi.io/python:3.14-alpine3.24-dev AS build
ENV SOURCE_DATE_EPOCH=0

RUN apk add --no-cache ccache gcc musl-dev python-3.14-dev
RUN --mount=type=cache,target=/root/.cache/pip \
    python3 -m pip install --disable-pip-version-check --target /build-deps \
      'Nuitka[onefile]==4.4.1' patchelf==0.19.3.0 zstandard==0.25.0

# musl's loader needs libpython preloaded to resolve CPython extension symbols.
RUN mkdir -p /build-tools && cp /build-deps/bin/patchelf /build-tools/ && \
    printf '%s\n' '#!/bin/sh' 'LD_PRELOAD=/usr/lib/libpython3.14.so.1.0 exec /lib/ld-musl-x86_64.so.1 --list "$@"' > /build-tools/ldd && \
    chmod 0755 /build-tools/ldd

WORKDIR /app
ARG TAUTULLI_VERSION=2.19.1
ADD --link https://github.com/Tautulli/Tautulli.git#v${TAUTULLI_VERSION} /app
RUN --mount=type=cache,target=/root/.cache/Nuitka \
    PATH="/build-tools:$PATH" PYTHONPATH=/app/lib:/build-deps python3 -m nuitka \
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

FROM dhi.io/static:20261020-musl-alpine3.24
# Nuitka leaves zlib as a system dependency.
COPY --link --from=build /usr/lib/libz.so.1.4 /usr/lib/libz.so.1
COPY --link --chmod=0755 --from=build /out/tautulli /usr/local/bin/tautulli
COPY --link --chown=65532:65532 --from=build /out/config /config
ENV TAUTULLI_DOCKER=True TZ=UTC
VOLUME ["/config"]
EXPOSE 8181
CMD ["/usr/local/bin/tautulli", "--nolaunch", "--datadir", "/config"]
