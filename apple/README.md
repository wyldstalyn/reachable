# Reachable on iPhone, iPad and Vision Pro

A native Apple client for the shared bounded simulation controller. This is not a
verified SPECS Lens or a physical robot controller. See the root test matrix for
separate simulator, physical-device and camera evidence.

## Build

With Xcode 27.2 and XcodeGen available:

```sh
python3 apple/scripts/prepare_resources.py
cd apple
xcodegen generate
open Reachable.xcodeproj
```

Choose ReachablePhone for iPhone/iPad (iOS 17+) or ReachableVision for Vision Pro
(visionOS 2+). Choose your own signing team for a physical device. Camera, Local
Network, Hand Tracking and World Sensing permissions use normal system prompts.
The simulator has no real camera, LiDAR or spatial hand tracking.

## Operator routine

1. Select Reachy Mini and Robot FPV. Visitor and Exhibit are in front of its eyes.
2. Select Direct attention or Acknowledge, choose a target, then hold the bottom
   drive control. Release stops. The bottom control stays outside the scroll area.
3. Select Autonomous Lamp. The same target identity carries across, but movement
   requires a fresh hold/pinch. Acknowledge becomes aim-only with the unsupported
   capability shown. Limit test reports unreachable rather than claiming success.
4. Use Camera hand for an open hand → pinch → move → release routine on iOS.
5. LiDAR target uses supported rear-camera scene depth and an explicit touch clutch.
   The measured point is in the operator camera's frame, not a remote room map.
6. Vision Pro offers a mixed immersive space for authorized right-hand tracking.
   Window controls also use system gaze/pinch. No passthrough camera is accessed.

The simulated FPV inherits Reachy's commanded head pose. Lamp view is a virtual
semantic aim estimate; neither is calibrated robot optics or hardware feedback.

## Real robot FPV

Keep the local webcam as operator input and use the independent robot-video panel.
The optional relay reuses the installed official Reachy Mini Control receiver on
Mac; it does not instantiate a motor client. Run on the Mac connected to Reachy:

```sh
"$HOME/Library/Application Support/com.pollen-robotics.reachy-mini/apps_venv/bin/python" \
  native/scripts/fpv_relay.py --host reachy-mini.local --listen 0.0.0.0
```

The terminal prints a temporary session token. In the app, enter
`http://YOUR-MAC.local:8766` (or its private LAN IPv4 address), the token, then
**Start robot video**. Both devices need the same reachable trusted LAN and normal
Local Network permission. This opt-in HTTP bridge is not encrypted or suitable
for internet exposure/port forwarding. Stop video in the app and Ctrl-C the relay
when finished. The default relay binds only to loopback unless LAN listening is
explicitly requested.

No audio, files, raw video collection, cloud upload or motor commands. The relay
retains one JPEG in memory, clears stale output, requires a per-session bearer
token, and exposes only GET /frame. The app refuses redirects and non-local
addresses, does not persist the token, and clears the view when unavailable.
Changing embodiment or backgrounding stops the viewer. A simulated head turn
will not turn the real camera because physical actuation is disabled. No physical
lamp camera is verified.

## Tests

```sh
xcodebuild -project apple/Reachable.xcodeproj -scheme ReachablePhone \
  -destination 'platform=iOS Simulator,name=YOUR_IPHONE_SIMULATOR' \
  CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO test
# Repeat for an iPad destination, and ReachableVision on a visionOS destination.
python3 native/scripts/test_fpv_relay.py
```

Unit tests cover shared controller boundaries, projection, spatial pinch and
FPV validation; XCUITest drives the visible app controls and saves screenshots.
Passing those tests does not verify physical LiDAR or headset tracking.
