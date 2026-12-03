#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${REACHABLE_BUILD_DIR:-$HOME/Library/Caches/Reachable}/Reachable.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
python3 - "$ROOT" "$APP" <<'PY'
import pathlib,sys,plistlib
root,app=map(pathlib.Path,sys.argv[1:])
core=(root.parent/'src/intent.js').read_text().replace('export ', '')
bridge=(root.parent/'src/native-bridge.js').read_text()
(app/'Contents/Resources/intent-core.js').write_text(core+bridge)
for src,dst in [(root.parent/'public/assets/lamp-kinematics.json','lamp-kinematics.json'),(root/'scripts/reachy_camera.py','reachy_camera.py')]:
 (app/'Contents/Resources'/dst).write_bytes(src.read_bytes())
info={'CFBundleExecutable':'Reachable','CFBundleIdentifier':'ai.obliqueresearch.reachable.local','CFBundleName':'Reachable','CFBundleDisplayName':'Reachable','CFBundlePackageType':'APPL','CFBundleShortVersionString':'0.2.0','CFBundleVersion':'2','LSMinimumSystemVersion':'14.0','NSHighResolutionCapable':True,'NSCameraUsageDescription':'Show a live local webcam view beside the simulation. Video stays on this Mac and is not recorded.','NSLocalNetworkUsageDescription':'View your Reachy camera and read robot status on your local network. Physical actuation is disabled.','NSAppTransportSecurity':{'NSAllowsLocalNetworking':True,'NSAllowsArbitraryLoads':True}}
with (app/'Contents/Info.plist').open('wb') as f:plistlib.dump(info,f)
PY
xcrun swiftc -target "$(uname -m)-apple-macosx14.0" -swift-version 5 -parse-as-library "$ROOT"/Sources/*.swift -o "$APP/Contents/MacOS/Reachable" -framework SwiftUI -framework SceneKit -framework JavaScriptCore -framework AVFoundation -framework Vision
codesign --force --sign - "$APP" >/dev/null
echo "$APP"
