#!/usr/bin/env bash
set -euo pipefail

# Optional interactive noVNC display so remote browser users can click through
# Cloudflare Turnstile directly inside the container's WebKitGTK window (same
# outbound IP and TLS fingerprint as the server).
if [[ "${MBC_ENABLE_NOVNC:-0}" == "1" ]]; then
  export DISPLAY=:99
  Xvfb :99 -screen 0 1280x800x24 -nolisten tcp &
  sleep 0.5
  x11vnc -display :99 -rfbport 5900 -forever -shared -nopw -quiet &
  websockify --web=/usr/share/novnc 6080 127.0.0.1:5900 &
  export MBC_VNC_URL="${MBC_VNC_URL:-http://localhost:6080/vnc.html?autoconnect=true&resize=scale}"
fi

exec /app/cli/bin/mangabackupconverter_cli serve \
  --host 0.0.0.0 \
  --port "${PORT:-8080}" \
  --web-dir /app/web \
  --data-dir /data \
  "$@"
