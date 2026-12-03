#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
bash "$ROOT/scripts/build.sh"
open "${REACHABLE_BUILD_DIR:-$HOME/Library/Caches/Reachable}/Reachable.app"
