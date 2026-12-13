# syntax=docker/dockerfile:1.7

ARG DEBIAN_BASE=debian:13.8-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
ARG DOSBOX_STAGING_VERSION=0.83.1
ARG DOSBOX_STAGING_SHA256=14c3703369e56125a425aea8ebb1a425823df58f9769f3e48b1b8ebbf2c6cf09
ARG ZLIB_NG_VERSION=2.3.3
ARG ZLIB_NG_SHA256=f9c65aa9c852eb8255b636fd9f07ce1c406f061ec19a2e7d508b318ca0c907d1
ARG MUNT_TAG=munt_2_8_4
ARG MUNT_SHA256=75f29ed4b56c830e71005ce2d3ffc0b6b19a89ca8e3119054fa0d315b8bcc384
ARG IIR1_VERSION=1.11.1
ARG IIR1_SHA256=ee3ffd1c8b7d406cd5610d537a9e033d93e00f5db208ea0341f0dbd0472e486a
ARG NOVNC_VERSION=1.7.0
ARG NOVNC_SHA256=b1003a11b6e6e8d8f7f5e5586daae7f8ca651d8aee0aa155ff9ac841c48f52c6

# ---- Builder stage: compile official DOSBox Staging release via CMake + Ninja ----
FROM ${DEBIAN_BASE} AS builder
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG DOSBOX_STAGING_VERSION
ARG DOSBOX_STAGING_SHA256
ARG ZLIB_NG_VERSION
ARG ZLIB_NG_SHA256
ARG MUNT_TAG
ARG MUNT_SHA256
ARG IIR1_VERSION
ARG IIR1_SHA256
ARG DEBIAN_FRONTEND=noninteractive

WORKDIR /tmp/src
RUN set -eux; \
    apt-get update; \
    apt-get -y upgrade; \
    apt-get install -y --no-install-recommends \
      ca-certificates cmake curl g++ gcc git libasio-dev libasound2-dev \
      libfluidsynth-dev libgl-dev libopusfile-dev libpng-dev \
      libsdl2-dev libsdl2-image-dev libsdl2-net-dev libslirp-dev \
      libspeexdsp-dev libxi-dev ninja-build pkg-config zlib1g-dev; \
    # 1. Build static zlib-ng (SHA-256 verified)
    curl -fsSLo /tmp/zlib-ng.tar.gz \
      "https://github.com/zlib-ng/zlib-ng/archive/refs/tags/${ZLIB_NG_VERSION}.tar.gz"; \
    echo "${ZLIB_NG_SHA256}  /tmp/zlib-ng.tar.gz" | sha256sum -c -; \
    mkdir -p /tmp/zlib-ng; \
    tar -xzf /tmp/zlib-ng.tar.gz --strip-components=1 -C /tmp/zlib-ng; \
    cmake -S /tmp/zlib-ng -B /tmp/zlib-ng/build -G Ninja \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=/usr/local \
      -DBUILD_SHARED_LIBS=OFF \
      -DZLIB_ENABLE_TESTS=OFF \
      -DZLIBNG_ENABLE_TESTS=OFF; \
    cmake --build /tmp/zlib-ng/build; \
    cmake --install /tmp/zlib-ng/build; \
    # 2. Build static libmt32emu (Roland MT-32 emulation, SHA-256 verified)
    curl -fsSLo /tmp/munt.tar.gz \
      "https://github.com/munt/munt/archive/refs/tags/${MUNT_TAG}.tar.gz"; \
    echo "${MUNT_SHA256}  /tmp/munt.tar.gz" | sha256sum -c -; \
    mkdir -p /tmp/munt; \
    tar -xzf /tmp/munt.tar.gz --strip-components=1 -C /tmp/munt; \
    cmake -S /tmp/munt/mt32emu -B /tmp/munt/build -G Ninja \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=/usr/local \
      -Dlibmt32emu_SHARED=OFF \
      -Dlibmt32emu_BUILD_TESTING=OFF; \
    cmake --build /tmp/munt/build; \
    cmake --install /tmp/munt/build; \
    # 3. Build static iir1 (SHA-256 verified; avoids Debian libiir-dev missing static target)
    curl -fsSLo /tmp/iir1.tar.gz \
      "https://github.com/berndporr/iir1/archive/refs/tags/${IIR1_VERSION}.tar.gz"; \
    echo "${IIR1_SHA256}  /tmp/iir1.tar.gz" | sha256sum -c -; \
    mkdir -p /tmp/iir1; \
    tar -xzf /tmp/iir1.tar.gz --strip-components=1 -C /tmp/iir1; \
    cmake -S /tmp/iir1 -B /tmp/iir1/build -G Ninja \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=/usr/local \
      -DIIR1_BUILD_TESTING=OFF \
      -DIIR1_BUILD_DEMO=OFF; \
    cmake --build /tmp/iir1/build; \
    cmake --install /tmp/iir1/build; \
    # 4. Build official DOSBox Staging release (SHA-256 verified)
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
    awk '/fluid_synth_set_portamento_time_mode/{print "#if (FLUIDSYNTH_VERSION_MAJOR > 2 || (FLUIDSYNTH_VERSION_MAJOR == 2 && (FLUIDSYNTH_VERSION_MINOR > 4 || (FLUIDSYNTH_VERSION_MINOR == 4 && FLUIDSYNTH_VERSION_MICRO >= 6))))"} {print} /FLUID_PORTAMENTO_TIME_MODE_XG_GS/{print "#endif"}' src/midi/fluidsynth.cpp > src/midi/fluidsynth.cpp.tmp && mv src/midi/fluidsynth.cpp.tmp src/midi/fluidsynth.cpp; \
    PKG_CONFIG_PATH=/usr/local/lib/pkgconfig \
    cmake -S /tmp/src -B /tmp/src/build -G Ninja \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=/usr \
      -DCMAKE_PREFIX_PATH=/usr/local \
      -DUSE_SYSTEM_LIBS=ON \
      -DOPT_TESTS=OFF \
      -DOPT_DOCUMENTATION=OFF \
      -DOPT_OPENGL=ON \
      -DOPT_MT32EMU=ON; \
    cmake --build /tmp/src/build; \
    DESTDIR=/staging cmake --install /tmp/src/build; \
    mkdir -p /staging/usr/local/lib; \
    find /usr/local/lib -name 'libiir.so*' -exec cp -a -t /staging/usr/local/lib {} +; \
    strip /staging/usr/bin/dosbox; \
    rm -rf /tmp/src /tmp/zlib-ng /tmp/munt /tmp/iir1 /tmp/*.tar.gz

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
      fonts-noto-core libasound2t64 libatomic1 libegl1 libfluidsynth3 libgl1 \
      libgl1-mesa-dri libopusfile0 libpng16-16t64 libsdl2-2.0-0 \
      libsdl2-image-2.0-0 libsdl2-net-2.0-0 libslirp0 libspeexdsp1 libxi6 \
      mesa-va-drivers nginx-light openbox openssl passwd procps \
      tigervnc-standalone-server tini tzdata util-linux websockify xclip \
      xdg-utils zlib1g; \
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
    ldconfig; \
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
