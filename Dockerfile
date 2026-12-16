# Multi-stage build for Manga Backup Converter (Flutter Web UI + self-hosted
# `mangabackuputil serve` backend with Aidoku, Paperback, Tachi JVM, and
# headless WebKitGTK via xvfb-run).
#
# Build & run:
#   docker compose up --build
# or:
#   docker build -t manga-backup-converter .
#   docker run -p 8080:8080 -v mbc_data:/data manga-backup-converter

# ---- Stage 1: Build Flutter Web + packaged Linux CLI (with Corretto 21 & WebView helper) ----
FROM ubuntu:24.04 AS builder

ARG FLUTTER_VERSION=3.50.0
ENV DEBIAN_FRONTEND=noninteractive \
    FLUTTER_HOME=/opt/flutter \
    CARGO_HOME=/root/.cargo \
    RUSTUP_HOME=/root/.rustup \
    PATH=/opt/flutter/bin:/root/.cargo/bin:$PATH

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git unzip xz-utils clang cmake ninja-build pkg-config \
      build-essential libgtk-3-dev libwebkit2gtk-4.1-dev libsoup-3.0-dev \
      libsoup2.4-dev libjavascriptcoregtk-4.1-dev \
    && rm -rf /var/lib/apt/lists/*

# Install Rust (for desktop_webview_helper & scraper native assets)
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal

# Install Flutter SDK (includes Dart SDK)
RUN git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git "${FLUTTER_HOME}" \
    && flutter --disable-analytics \
    && flutter precache --web --linux

WORKDIR /src
COPY . .

RUN flutter pub get \
    && flutter build web --release \
    && dart run scripts/package_cli.dart --out /out/cli

# ---- Stage 2: Minimal runtime image ----
FROM debian:bookworm-slim AS runtime

ENV DEBIAN_FRONTEND=noninteractive \
    XDG_CONFIG_HOME=/data/config \
    XDG_CACHE_HOME=/data/cache

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl xvfb xauth x11vnc novnc websockify \
      libgtk-3-0 libwebkit2gtk-4.1-0 libsoup-3.0-0 \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 app \
    && mkdir -p /app/cli /app/web /data \
    && chown -R app:app /app /data

COPY --from=builder --chown=app:app /out/cli /app/cli
COPY --from=builder --chown=app:app /src/build/web /app/web
COPY --chown=app:app scripts/docker-entrypoint.sh /app/docker-entrypoint.sh
RUN chmod +x /app/docker-entrypoint.sh

USER app
WORKDIR /app
VOLUME ["/data"]
EXPOSE 8080 6080

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD curl -fsS http://127.0.0.1:8080/api/v1/health >/dev/null || exit 1

ENTRYPOINT ["/app/docker-entrypoint.sh"]
