# syntax=docker/dockerfile:1.7

ARG DEBIAN_BASE=debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
ARG DOSBOX_STAGING_VERSION=0.83.1
ARG DOSBOX_STAGING_SHA256=14c3703369e56125a425aea8ebb1a425823df58f9769f3e48b1b8ebbf2c6cf09
ARG NOVNC_VERSION=1.7.0
ARG NOVNC_SHA256=b1003a11b6e6e8d8f7f5e5586daae7f8ca651d8aee0aa155ff9ac841c48f52c6

# ---- Builder stage: compile official DOSBox Staging release natively ----
FROM ${DEBIAN_BASE} AS builder
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG DOSBOX_STAGING_VERSION
ARG DOSBOX_STAGING_SHA256
ARG DEBIAN_FRONTEND=noninteractive

WORKDIR /tmp/src
RUN set -eux; \
    apt-get update; \
    apt-get -y upgrade; \
    apt-get install -y --no-install-recommends \
      ca-certificates curl g++ gcc git libasio-dev libfluidsynth-dev libgl-dev \
      libiir-dev libopusfile-dev libpng-dev libsdl2-dev libsdl2-image-dev \
      libsdl2-net-dev libslirp-dev libspeexdsp-dev libxi-dev meson ninja-build \
      pkg-config zlib1g-dev; \
    curl -fsSLo /tmp/dosbox-staging.tar.gz \
      "https://github.com/dosbox-staging/dosbox-staging/archive/refs/tags/v${DOSBOX_STAGING_VERSION}.tar.gz"; \
    echo "${DOSBOX_STAGING_SHA256}  /tmp/dosbox-staging.tar.gz" | sha256sum -c -; \
    mkdir -p /staging; \
    tar -xzf /tmp/dosbox-staging.tar.gz --strip-components=1 -C /tmp/src; \
    git init -q; \
    git config user.email "build@localhost"; \
    git config user.name "build"; \
    git add CMakeLists.txt; \
    git commit -q -m "release v${DOSBOX_STAGING_VERSION}"; \
    if [ ! -d resources/shaders/misc ]; then sed -i "/'misc'/d" resources/shaders/meson.build; fi; \
    meson setup build \
      --buildtype=release \
      --prefix=/usr \
      --wrap-mode=nofallback \
      -Duse_mt32emu=false \
      -Duse_zlib_ng=false \
      -Duse_alsa=false \
      -Duse_opengl=true \
      -Duse_fluidsynth=true \
      -Duse_sdl2_net=true \
      -Duse_slirp=true \
      -Dunit_tests=disabled; \
    ninja -C build; \
    DESTDIR=/staging ninja -C build install; \
    strip /staging/usr/bin/dosbox; \
    rm -rf /tmp/src /tmp/dosbox-staging.tar.gz

# ---- Runtime rootfs stage ----
FROM ${DEBIAN_BASE} AS runtime-root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG NOVNC_VERSION
ARG NOVNC_SHA256
ARG DEBIAN_FRONTEND=noninteractive

RUN set -eux; \
    apt-get update; \
    apt-get -y upgrade; \
    apt-get install -y --no-install-recommends \
      apache2-utils ca-certificates curl dbus-x11 fonts-noto-color-emoji \
      fonts-noto-core libegl1 libfluidsynth3 libgl1 libgl1-mesa-dri libiir1 \
      libopusfile0 libpng16-16t64 libsdl2-2.0-0 libsdl2-image-2.0-0 \
      libsdl2-net-2.0-0 libslirp0 libspeexdsp1 libxi6 mesa-va-drivers \
      nginx-light openbox openssl passwd procps tigervnc-standalone-server \
      tini tzdata util-linux websockify xclip xdg-utils zlib1g; \
    curl -fsSLo /tmp/novnc.tar.gz \
      "https://github.com/novnc/noVNC/archive/refs/tags/v${NOVNC_VERSION}.tar.gz"; \
    echo "${NOVNC_SHA256}  /tmp/novnc.tar.gz" | sha256sum -c -; \
    mkdir -p /tmp/novnc-src /usr/share/novnc; \
    tar -xzf /tmp/novnc.tar.gz --strip-components=1 -C /tmp/novnc-src; \
    cp -a /tmp/novnc-src/app /tmp/novnc-src/core /tmp/novnc-src/vendor \
      /tmp/novnc-src/vnc.html /tmp/novnc-src/vnc_lite.html /tmp/novnc-src/LICENSE.txt \
      /usr/share/novnc/; \
    rm -rf /tmp/novnc.tar.gz /tmp/novnc-src; \
    groupadd --gid 1000 abc; \
    useradd --uid 1000 --gid 1000 --create-home --home-dir /config \
      --shell /bin/bash --comment 'DOSBox Staging desktop user' abc; \
    mkdir -p /defaults /config /dos /run/firefox-web /var/log/nginx /var/lib/nginx; \
    chown -R abc:abc /config /dos /run/firefox-web /var/log/nginx /var/lib/nginx; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

COPY --from=builder /staging/usr/ /usr/
COPY defaults/ /defaults/
COPY --chmod=0755 scripts/docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
COPY --chmod=0755 scripts/healthcheck.sh /usr/local/bin/healthcheck.sh

RUN set -eux; \
    if ldd /usr/bin/dosbox | grep 'not found'; then exit 1; fi; \
    /usr/bin/dosbox --version

# ---- Final stage: flattened rootfs (zero base-upgrade waste in Dive) ----
FROM scratch AS runtime

ARG DOSBOX_STAGING_VERSION
ARG BUILD_DATE=unknown
ARG IMAGE_REVISION=""
ARG IMAGE_SOURCE="https://github.com/dgcosenza/dosbox-staging-docker"

# hadolint ignore=DL3067
COPY --from=runtime-root / /

ENV PUID=1000 \
    PGID=1000 \
    TZ=Etc/UTC \
    HOME=/config \
    DISPLAY=:1 \
    TITLE="DOSBox Staging" \
    SCREEN_WIDTH=1440 \
    SCREEN_HEIGHT=900 \
    SCREEN_DEPTH=24 \
    PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

EXPOSE 3000 3001
VOLUME ["/config", "/dos"]

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD ["/usr/local/bin/healthcheck.sh"]

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/docker-entrypoint.sh"]

LABEL org.opencontainers.image.title="DOSBox Staging Web Desktop (Debian 13)" \
      org.opencontainers.image.description="Hardened multi-arch Debian 13 (trixie-slim) web-accessible DOSBox Staging desktop using TigerVNC, noVNC, and HTTPS NGINX proxy, maintained by Daniel G. Cosenza from FNX Labs." \
      org.opencontainers.image.url="https://hub.docker.com/r/dgcosenza/dosbox-staging" \
      org.opencontainers.image.source="${IMAGE_SOURCE}" \
      org.opencontainers.image.documentation="${IMAGE_SOURCE}#readme" \
      org.opencontainers.image.version="${DOSBOX_STAGING_VERSION}" \
      org.opencontainers.image.revision="${IMAGE_REVISION}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.licenses="GPL-2.0-or-later AND MIT" \
      org.opencontainers.image.vendor="Daniel G. Cosenza from FNX Labs" \
      org.opencontainers.image.authors="Daniel G. Cosenza from FNX Labs" \
      io.github.dgcosenza.dosbox_staging.upstream_version="${DOSBOX_STAGING_VERSION}"
