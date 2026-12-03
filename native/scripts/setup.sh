#!/bin/bash
# Local workstation dependencies only. Never installs or runs code on a robot.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SUITE="$HOME/Library/Application Support/com.pollen-robotics.reachy-mini"
PIN=22751b0f3f15a871bf35cf47d67829cc021a7fdb
xcrun --find swiftc >/dev/null
command -v python3 >/dev/null
if [[ ! -x "$SUITE/apps_venv/bin/python" || ! -x "$SUITE/uv" ]]; then
  echo 'Reachy Mini Control and its initialized desktop environment are required on this Mac.' >&2
  echo 'The simulation can still be built with scripts/build.sh.' >&2
  exit 1
fi
"$SUITE/apps_venv/bin/python" -c 'from reachy_mini.media.webrtc_client_gstreamer import GstWebRTCClient; print("Installed Reachy camera receiver available")'
if [[ ! -d "$ROOT/vendor/lampOS/.git" ]]; then
  mkdir -p "$ROOT/vendor"
  GIT_LFS_SKIP_SMUDGE=1 git clone --no-checkout --filter=blob:none --depth=1 --branch lamp-voice https://github.com/autonomous-ai/lampOS.git "$ROOT/vendor/lampOS"
  git -C "$ROOT/vendor/lampOS" fetch --depth=1 origin "$PIN"
  GIT_LFS_SKIP_SMUDGE=1 git -C "$ROOT/vendor/lampOS" checkout --detach "$PIN"
fi
if [[ "$(git -C "$ROOT/vendor/lampOS" rev-parse HEAD)" != "$PIN" ]]; then
  echo "lampOS source differs from verified commit $PIN; leaving the checkout unchanged." >&2
  echo 'Review the new version before installing its CLI.' >&2
  exit 1
fi
if [[ ! -x "$ROOT/.venv/bin/python" ]]; then
  "$SUITE/uv" venv --python "$SUITE/apps_venv/bin/python" "$ROOT/.venv"
fi
"$SUITE/uv" pip install --python "$ROOT/.venv/bin/python" "$ROOT/vendor/lampOS/lampOS/dev/python"
"$ROOT/.venv/bin/lm" --help
echo 'Local tools ready. No robot configuration or physical actuation performed.'
