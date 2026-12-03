#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$(mktemp -d /tmp/reachable-tests.XXXXXX)"
trap 'rm -rf "$BIN"' EXIT
mkdir -p "$ROOT/evidence"
bash "$ROOT/scripts/build.sh"
RES="${REACHABLE_BUILD_DIR:-$HOME/Library/Caches/Reachable}/Reachable.app/Contents/Resources"
codesign --verify --deep --strict "${RES%/Contents/Resources}"
node --test "$ROOT"/../test/*.test.mjs
xcrun swiftc "$ROOT/Sources/CameraAuthorization.swift" "$ROOT/scripts/CameraAuthorizationTests.swift" -framework AVFoundation -o "$BIN/camera-permission"
"$BIN/camera-permission"
xcrun swift "$ROOT/scripts/CoreTests.swift" "$RES/intent-core.js" "$ROOT/evidence/camera-hand-trace.jsonl"
xcrun swiftc "$ROOT/Sources/HandGesture.swift" "$ROOT/scripts/HandTests.swift" -o "$BIN/gesture"
"$BIN/gesture"
MODEL=("$ROOT/Sources/Simulation.swift" "$ROOT/Sources/OperatorModel.swift" "$ROOT/Sources/HandGesture.swift")
VISION=("$ROOT/Sources/HandVision.swift" "$ROOT/scripts/FixtureFrames.swift")
xcrun swiftc "${MODEL[@]}" "$ROOT/scripts/OperatorTests.swift" -framework SceneKit -framework JavaScriptCore -o "$BIN/operator"
"$BIN/operator" "$RES"
xcrun swiftc "${MODEL[@]}" "$ROOT/scripts/FPVTests.swift" -framework SceneKit -framework JavaScriptCore -o "$BIN/fpv"
"$BIN/fpv" "$RES" "$ROOT/evidence/fpv"
xcrun swiftc "$ROOT/Sources/HandGesture.swift" "$ROOT/Sources/HandVision.swift" "$ROOT/Sources/HandTracker.swift" "$ROOT/scripts/VisionSmoke.swift" -framework Vision -framework AVFoundation -o "$BIN/smoke"
"$BIN/smoke"
xcrun swiftc "$ROOT/Sources/HandGesture.swift" "${VISION[@]}" "$ROOT/scripts/FixtureTests.swift" -framework Vision -framework AppKit -o "$BIN/fixtures"
"$BIN/fixtures" "$ROOT/fixtures" "$ROOT/evidence/vision-fixtures.json"
xcrun swiftc "${MODEL[@]}" "${VISION[@]}" "$ROOT/Sources/HandTracker.swift" "$ROOT/scripts/StreamingTests.swift" -framework SceneKit -framework JavaScriptCore -framework AVFoundation -framework Vision -o "$BIN/stream"
"$BIN/stream" "$RES" "$ROOT/fixtures" "$ROOT/evidence/streaming-fixtures.json"
