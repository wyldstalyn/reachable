#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$(mktemp -d /tmp/reachable-demo.XXXXXX)"
trap 'rm -rf "$BIN"' EXIT
OUT="${1:-$ROOT/demo/$(date +%Y%m%d-%H%M%S)}"
bash "$ROOT/scripts/build.sh"
xcrun swiftc "$ROOT/Sources/Simulation.swift" "$ROOT/Sources/OperatorModel.swift" "$ROOT/Sources/HandGesture.swift" "$ROOT/Sources/HandVision.swift" "$ROOT/scripts/FixtureFrames.swift" "$ROOT/scripts/RenderDemo.swift" -framework SceneKit -framework JavaScriptCore -framework AVFoundation -framework Vision -o "$BIN/render"
"$BIN/render" "${REACHABLE_BUILD_DIR:-$HOME/Library/Caches/Reachable}/Reachable.app/Contents/Resources" "$ROOT/fixtures" "$OUT"
