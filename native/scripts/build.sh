#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${REACHABLE_BUILD_DIR:-$HOME/Library/Caches/Reachable}/Reachable.app"
FINGERPRINT="$(python3 - "$ROOT" <<'PY'
import hashlib,pathlib,platform,subprocess,sys
root=pathlib.Path(sys.argv[1]);digest=hashlib.sha256()
files=sorted((root/'Sources').glob('*.swift'))+[
 root/'scripts/build.sh',root/'Reachable.entitlements',
 root/'scripts/reachy_camera.py',root.parent/'src/intent.js',
 root.parent/'src/native-bridge.js',root.parent/'public/assets/lamp-kinematics.json']
for path in files:
 digest.update(str(path.relative_to(root.parent)).encode());digest.update(path.read_bytes())
digest.update(platform.machine().encode())
digest.update(subprocess.check_output(['xcrun','swiftc','--version']))
digest.update(subprocess.check_output(['xcrun','--show-sdk-path']))
print(digest.hexdigest())
PY
)"
# Recompiling an unchanged ad-hoc app changes its code identity and can invalidate
# macOS camera consent. Reuse only a matching, intact signed bundle.
if [[ -x "$APP/Contents/MacOS/Reachable" ]] &&
   [[ "$(cat "$APP/Contents/Resources/build-fingerprint.txt" 2>/dev/null || true)" == "$FINGERPRINT" ]] &&
   codesign --verify --deep --strict "$APP" 2>/dev/null; then
  echo "Reusing verified build: $APP"
  exit 0
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
python3 - "$ROOT" "$APP" <<'PY'
import pathlib,sys,plistlib
root,app=map(pathlib.Path,sys.argv[1:])
core=(root.parent/'src/intent.js').read_text().replace('export ', '')
bridge=(root.parent/'src/native-bridge.js').read_text()
(app/'Contents/Resources/intent-core.js').write_text(core+bridge)
for src,dst in [(root.parent/'public/assets/lamp-kinematics.json','lamp-kinematics.json'),(root/'scripts/reachy_camera.py','reachy_camera.py')]:
 (app/'Contents/Resources'/dst).write_bytes(src.read_bytes())
info={'CFBundleExecutable':'Reachable','CFBundleIdentifier':'ai.obliqueresearch.reachable.local','CFBundleName':'Reachable','CFBundleDisplayName':'Reachable','CFBundlePackageType':'APPL','CFBundleShortVersionString':'0.2.0','CFBundleVersion':'4','LSMinimumSystemVersion':'14.0','NSHighResolutionCapable':True,'NSCameraUsageDescription':'Show a live local webcam view beside the simulation. Video stays on this Mac and is not recorded.','NSLocalNetworkUsageDescription':'View your Reachy camera and read robot status on your local network. Physical actuation is disabled.','NSAppTransportSecurity':{'NSAllowsLocalNetworking':True,'NSAllowsArbitraryLoads':True}}
with (app/'Contents/Info.plist').open('wb') as f:plistlib.dump(info,f)
PY
xcrun swiftc -target "$(uname -m)-apple-macosx14.0" -swift-version 5 -parse-as-library "$ROOT"/Sources/*.swift -o "$APP/Contents/MacOS/Reachable" -framework SwiftUI -framework SceneKit -framework JavaScriptCore -framework AVFoundation -framework Vision
printf '%s\n' "$FINGERPRINT" > "$APP/Contents/Resources/build-fingerprint.txt"
codesign --force --sign - --entitlements "$ROOT/Reachable.entitlements" "$APP" >/dev/null
echo "$APP"
