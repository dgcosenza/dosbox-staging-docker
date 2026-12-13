#!/usr/bin/env bash
set -euo pipefail

DISP_NUM="${DISPLAY#:}"
DISP_NUM="${DISP_NUM:-1}"

# 1. X11 display socket must exist
[ -S "/tmp/.X11-unix/X${DISP_NUM}" ]

# 2. Core desktop processes must be alive
pgrep -x Xtigervnc >/dev/null
pgrep -x openbox >/dev/null
pgrep -f websockify >/dev/null

# 3. TigerVNC RFB (:5900) must return an RFB protocol banner
exec 3<>/dev/tcp/127.0.0.1/5900
IFS= read -r -t 2 -n 3 rfb_banner <&3 || true
exec 3>&-
[ "${rfb_banner}" = "RFB" ]

# 4. websockify (:6080) must accept loopback TCP connections
exec 4<>/dev/tcp/127.0.0.1/6080
exec 4>&-

# 5. NGINX HTTPS reverse proxy (:3001) must respond with an expected status
CODE="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 https://127.0.0.1:3001/)"
case "$CODE" in
  200|301|302|401) exit 0 ;;
  *) exit 1 ;;
esac
