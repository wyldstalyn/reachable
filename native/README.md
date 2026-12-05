# Reachable native Mac prototype

Make remote teleoperation light enough for a human to provide client service at a
distance. This first desktop slice practices acknowledging a visitor and directing
attention to an exhibit, then repeats the workflow with another embodiment.

**Native SwiftUI + SceneKit app, with a real receive-only Reachy camera view beside
simulated actuation.** It is not yet remote teleoperation, a SPECS Preview demo,
or a calibrated physical lamp controller. No browser, WebView or local web server
is required. The launch/demand page remains in Polsia; this work is local.

## Start on this Mac

Double-click `start.command`, or run from the repository directory:

```sh
bash native/start.command
```

The launcher builds and opens `~/Library/Caches/Reachable/Reachable.app`. The cache
location avoids iCloud Finder metadata breaking ad-hoc code signing. This is a
local development app, not a notarized distribution. Build uses the current Mac's
architecture and a macOS 14 deployment target; only macOS 27.3 was actually tested.

Camera and motor output start off. **Camera pinch controls simulation** is the
default control mode. Start a camera, keep Reachable frontmost, show one whole
open hand, then pinch thumb and index together for at least 80 ms. Move the pinch
position to aim; open your fingers to stop. Select Autonomous Lamp, open your
hand, and repeat. Both embodiments use target ID `camera-aim-01`; switching retains
the last requested target but requires a fresh open hand and pinch. The lamp
ignores antenna acknowledgement and explicitly reports unreachable aim.

Choose **Acknowledge** for one bounded Reachy antenna pulse per pinch, or **Direct
attention** for aim only. To use the earlier named Visitor/Exhibit fixture, turn
camera pinch off; its hold button and out-of-range test reappear.

For observation, enter the Reachy hostname or IP, choose **Read Reachy status**,
then **View Reachy camera**. **Stop video** closes this viewer. A frozen image is
cleared after 1.5 seconds without a new decoded frame. The frame counter is local
diagnostic metadata, not a recording. Network status reports the daemon version.

**Local webcam works independently of Reachy.** On Mac mini, select the attached
USB camera (for example Opal C1 or Opal Composer). On MacBook, the built-in camera
is the default unless you previously selected another camera on that Mac. A
built-in camera is preferred over USB and Continuity Camera on first launch.
Selections are remembered in local app preferences, separately on each Mac.

Choose **View local webcam**, then approve the normal macOS Camera prompt. The
status progresses through permission and startup, and only says **LIVE** after
video frames arrive. To switch cameras, choose another in the picker and click
**View local webcam** again. **Refresh cameras** detects newly available devices;
device connection changes also refresh the list. A disconnected active camera
stops and asks you to select again. **Stop video** hides the preview, releases the
camera input, and cancels any pending start; a late permission callback cannot
restart it. A stalled feed is hidden after three seconds without frame delivery.

The local view shows the operator/desk, not Reachy's viewpoint. Its frame counter
checks delivery. With camera pinch enabled, one frame at a time is analyzed in
memory by Apple's Vision hand detector. No audio input, recording, file output
or upload is configured. Pixels may drive **only the simulation** through the
shared bounded intent core; there is no physical motor API. Each Mac must run the
app locally to use its own camera; this does not broadcast the MacBook's camera
across the network.

## One hand routine across cameras

Local AVFoundation pixels (built-in, USB or supported virtual webcams) and
Reachy's received JPEGs feed the same `HandTracker.swift` and `HandGesture.swift`.
No camera-specific hand model or Python computer-vision installation is required.
The selected camera must actually see the operator's hand. Reachy's camera must
therefore face the hand when it is the source. Simulated embodiment selection is
independent of camera selection: Reachy video can drive the lamp simulation too.

Yellow fingertip dots/line show an open or closing hand; green indicates pinch.
The midpoint aims on a **virtual plane**: `x=(u-.5)*1.4`, `y=(v-.5)*.6`, `z=1`
metres. This is normalized image-position control, not recovered 3D hand pose,
real-world target localization, camera calibration or SPECS tracking. Mirror
changes both displayed video and aim together. Landmarks use aspect-corrected
distances and a palm-relative pinch threshold, so resolution/distance changes do
not depend on one camera's pixel dimensions.

Five landmarks require confidence ≥0.5. Thumb/index distance divided by palm
scale closes at ≤0.35 and releases at ≥0.55; closing must persist ≥80 ms. More
than one hand, missing/uncertain landmarks, small hands, camera changes, focus
loss, control changes and stale observations stop or prevent engagement. The
200 ms watchdog consumes actual observation timestamps; the rendering timer
does not synthesize hand heartbeats. Inference is single-flight, capped near
15 Hz with no frame queue. Slow or intermittent Reachy video can therefore
stop the simulation frequently; speed or reliability of that feed is not assumed.
No base motion or physical movement is enabled.

## MacBook setup

Copy this `native` folder together with the whole sibling `src` directory and
`public/assets/lamp-kinematics.json`, or clone the entire repository.
Do not copy `.venv` between machines. Xcode command line tools are needed to build.
**Local Mac cameras need no Reachy SDK, lamp CLI or robot connection**: run
`start.command` directly for local webcam + simulation. Only Reachy's network
camera needs the MacBook's own initialized Reachy Mini Control environment.
No global Python environment or robot installation is changed.

```sh
bash native/start.command
# Optional, for the Reachy network camera and lamp CLI:
bash native/scripts/setup.sh
```

The optional setup reuses the official desktop suite's Python/GStreamer and
bundled `uv`, and installs the lamp CLI into this folder's isolated `.venv`.
If an existing vendor checkout differs from the verified commit, setup stops for
source review instead of silently changing it. Build and local webcams work
without the robot tools.

Allow Reachable's normal Local Network prompt on that Mac; if macOS fails to show
it, add this exact built app under System Settings → Privacy & Security → Local
Network. Webcam permission is also specific to that Mac. No permissions can be
transferred from the Mac mini. Both robot and Mac must have LAN reachability.

## Local command line tools

```sh
native/scripts/reachable build
native/scripts/reachable camera-probe --host reachy-mini.local
native/scripts/reachable lamp find
native/scripts/reachable lamp doctor --lamp lamp-xxxx.local
native/scripts/reachable lamp ls --lamp lamp-xxxx.local
```

Replace the lamp placeholder with its actual address. The wrapper allows only
`find`, `doctor`, `ls`, `echo`, and `hz`; vendor move/publish/service-call commands
are deliberately not exposed. The CLI is prepared, but the physical lamp was not
discovered or validated in this run. No lamp installer or wake-up script was run.

## Architecture and evidence boundaries

`Sources/OperatorModel.swift` hosts the existing `../src/intent.js` in JavaScriptCore.
It passes mouse clutch as `native_mac_clutch`, or confirmed camera pinch as
`native_camera_hand`, using a monotonic clock.
The shared core still enforces a 200 ms watchdog, 0.6 rad/s per-joint slew limit,
device epochs, release before re-engagement, and per-embodiment bounds. Losing
window focus stops the simulation. Camera hand tracking is local Apple Vision
image analysis; it does not verify tracked SPECS input or native Lens Preview.

SceneKit ports the dimensions/named joints of the existing Playground Reachy proxy
and reads the existing vendor-derived lamp joint hierarchy. These are schematic
commanded kinematics, not MuJoCo, hardware feedback, optical calibration or a full
Reachy Stewart neck. Targets are in front of the eyes (+Z), uniformly scaled for
display. Requested aim and command estimate are shown numerically. No projected
lamp beam is claimed.

`scripts/reachy_camera.py` uses the installed SDK's WebRTC receiver and GStreamer
JPEG encoder. It never constructs `ReachyMini` because that convenience client
can change automatic body yaw during initialization. Audio sending is disabled,
received audio pads are discarded, and JPEGs travel only through the parent-child
memory pipe. The `--probe` option emits counts instead of image bytes. No media
acquire/release or motor endpoint is called. Existing robot torque state is not
changed: **motor output off** means this app sends no motor commands, not that it
has disabled motors enabled by other software.

The [native SPECS integration](../specs/lens/README.md) now uses tracked-hand displacement and deliberate pinch through this same intent boundary. Native Preview now passes the targeted December 5 synthetic-hand/UI checks; physical glasses and gaze targeting remain unverified. Real network control will need receiver-owned leases/timeouts and a separately reviewed hardware adapter. Voice/Muse can later propose context or target corrections for operator confirmation; no voice-to-motor path exists.

## Synthetic-hand video and repeatable tests

Run all native and shared-core checks without opening a real camera:

```sh
bash native/scripts/test-native.sh
bash native/scripts/render-demo.sh
```

For a longer synthetic streaming check, extend each of the three drive holds
(Reachy, Lamp, then recovery) for both camera input paths:

```sh
REACHABLE_STREAM_HOLD_SECONDS=30 bash native/scripts/test-native.sh
```

The override accepts 1–300 seconds per hold; omitting it preserves the short
regression run. The report records the requested duration and retains the same
200 ms watchdog, fresh-clutch requirement and interrupted-hold exit status.
This exercises generated images through the asynchronous tracker, not a human
using a webcam or physical SPECS.

The renderer produces a 48-second MP4, command trace and 12 assertions in a new
`demo/<timestamp>` folder. Generated hand images pass through the real Apple
Vision detector, shared gesture filter, production `OperatorModel` and SceneKit
simulation. The video uses an offline clock; the separate streaming test uses
real time and both asynchronous pixel-buffer/JPEG paths. Neither opens a camera
or controls a robot. Exit status 2 means movement/safety checks passed but held
gestures were interrupted by real-time timing; it is not a clean continuous-control
pass. Per-source JSON and traces record those interruptions in `evidence/`.
See [fixture provenance](fixtures/README.md).

The routine is: open hand → pinch and move → release → select lamp → open and
pinch again. The video also demonstrates an unreachable lamp target, missing
hand, stalled input, and deliberate re-arming. The green/orange scene marker is
the requested target in front of the embodiment; commanded aim is a simulation
estimate, not measured hardware feedback.

## Individual checks

```sh
node --test test/*.test.mjs
bash native/scripts/build.sh
xcrun swift native/scripts/CoreTests.swift \
  "$HOME/Library/Caches/Reachable/Reachable.app/Contents/Resources/intent-core.js" \
  native/evidence/camera-hand-trace.jsonl
xcrun swiftc native/Sources/HandGesture.swift \
  native/scripts/HandTests.swift -o /tmp/reachable-hand-tests
/tmp/reachable-hand-tests
xcrun swiftc native/Sources/HandGesture.swift \
  native/Sources/HandVision.swift \
  native/Sources/HandTracker.swift \
  native/scripts/VisionSmoke.swift \
  -framework Vision -framework AVFoundation -o /tmp/reachable-vision-smoke
/tmp/reachable-vision-smoke
```

See [the test matrix](../docs/TEST-MATRIX.md) for observed results.

## Source provenance

- [Pollen Reachy Mini SDK](https://github.com/pollen-robotics/reachy_mini), reused
  from installed Reachy Mini Control 0.9.38. Installed package metadata says 1.10.0;
  the discovered robot daemon reports 1.15.1. No suite upgrade was performed.
- [Autonomous lampOS](https://github.com/autonomous-ai/lampOS), CLI source pinned
  at `22751b0f3f15a871bf35cf47d67829cc021a7fdb`, `lampos-kit` 0.1.23, isolated
  `websockets` 16.1.1. The earlier lamp geometry/range source pin is preserved in
  the parent README; the new CLI does not validate this physical lamp's limits.
- [Existing model and intent provenance](../README.md).
- [Apple Vision hand pose request](https://developer.apple.com/documentation/vision/vndetecthumanhandposerequest), used locally for every camera source.

The private native prototype remains separate from the Brussels entry, which must
start at the event. No Lens or event entry is published by this repository.

## Robot first-person view

The simulation view picker offers **Outside**, **Robot FPV**, and **Both** (default).
Reachy's FPV is mounted immediately ahead of the proxy's face, inheriting actual
commanded head yaw/tilt. The crosshair is view center, not an automatically locked
target. The requested target moves toward it as the simulation turns. Camera FOV
is illustrative (65°), not calibrated to the physical Reachy lens.

Selecting Lamp switches to **Lamp aim view · virtual**. This camera follows the
adapter's commanded semantic aim at the intent origin, not the requested target.
It does not claim a physical lamp camera, optical mounting, or calibrated beam.
Unreachable targets remain off-center. These scene cameras never drive motors or
change target selection. The existing **View Reachy camera** button on the right
remains the distinct receive-only physical camera feed; it does not mirror the
simulated head pose.

`FPVTests.swift` verifies forward direction, head attachment, target projection,
pose freeze, device switching, and unreachable lamp aim, and renders before/after
images in `evidence/fpv`.

The independent **Start robot FPV** panel keeps your webcam available as operator input. Real video stays separate from simulated motion. For iPhone/iPad/Vision Pro, see [the receive-only relay guide](../apple/README.md#real-robot-fpv).
