# Validation matrix — December 5, 2026

This is a development prototype, not a completed physical-device validation.
The source contains the iPhone/iPad and Vision Pro clients and the native Mac app.
All commanded motion remains simulated; there is no physical motor transport.

## December 5 sustained native streaming follow-up

Both asynchronous native Mac camera paths passed three 30-second synthetic-hand
drive holds each, with zero unintended held interruptions. Held switching,
release, stale input, fresh recovery and hand loss passed with the production
watchdog unchanged. [Reports and repeatable command](evidence/2026-12-05/README.md)
separate this generated-input result from human webcam and physical-device tests.
The editor connection was subsequently recovered from the actual Lens project
folder. The clipped UI is fixed and 28 fresh native Preview checks pass, including
text visibility and fixed-panel geometry. [Native Lens evidence](evidence/2026-12-05/lens-preview/README.md)
records the exact scope; physical devices remain deferred.

## December 4 offline regression and SPECS preparation

A fresh isolated Mac build passes the shared core, native model, FPV, generated-image hand detector and both asynchronous generated-hand streaming paths. [Commands, timing and rendered evidence](evidence/2026-12-04/README.md) preserve the distinction from human camera and physical-device testing.

The `specs/` folder now includes the native Lens source and a real Preview closed-loop pass with synthetic IK hands: 13 control assertions passed. Verification remains partial: UI clipping, later timing interruptions and four incomplete Frame geometry checks remain. The public source bundle requires scene assembly. [Native Lens evidence](evidence/2026-12-04/lens-preview/README.md) supersedes the earlier editor-startup blocker.

## Fresh Apple simulator pass — December 4

The final source passes all **41 tests** across iPhone (14), iPad (14), and Vision Pro (13), with zero skipped checks. A reproduced iPhone connection-form overlap is fixed: editing hides the clutch, stops simulation and suspends tracked input. Tests verify Next/Done navigation and unchanged pose while typing. Depth math now covers four display rotations and nonidentity camera pose.

[Full evidence and screenshots](evidence/2026-12-04/apple-followup.md) retain the initial failure and the iPad animation-wait caveat. The iPad functionally passed but its video workflow took 317 seconds due to repeated XCTest animation-complete waits; no latency/smoothness pass is claimed. Physical iPhone remains locked with Developer Mode disabled; iPad/headset are unavailable, and MacBook execution remains unverified; native SPECS Preview has separate partial evidence linked above.

## Build 4 camera follow-up — December 3

The Mac permission stall was investigated beyond the initial UI check. System
Settings showed camera access enabled, but macOS TCC logs rejected the rebuilt
app against the stored ad-hoc code hash and delayed a new prompt. A standard
`tccutil reset Camera ai.obliqueresearch.reachable.local` cleared only Reachable's
stale grant. The new prompt was initially delayed and capture was stopped.
On the resumed 06:25 PST check, the same installed build successfully started
Opal C1 and its live counter advanced through 66, 270, 472 and 1,127 frames.
The permission blocker is therefore cleared for this installed app. No hand was
detected; this proves fresh camera receipt, not a human pinch/aim test. No camera
grant was written directly to a system database or bypassed.

The launcher previously rebuilt the ad-hoc executable on every invocation. It
now reuses the exact executable only when source/toolchain fingerprints match
and code-signature verification passes. Unchanged-build hash preservation and
rejection/rebuild of a deliberately modified test bundle both passed. Camera
authorization now follows [Apple's status-first flow](https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media):
existing grants proceed, denied/restricted access stays blocked, and undecided
access waits for the normal system response. The signed Mac bundle includes its
camera entitlement. The permission helper's four authorization states pass, and
the updated iOS and visionOS device-SDK builds compile. These checks do not
replace the physical-device or human-camera tests still required below.

Run the cache regression check with `python3 native/scripts/test-build-cache.py`.
It only creates temporary build artifacts and never opens a camera or app.

The following table preserves the December 3 camera/device evidence; the complete December 4 simulator pass above supersedes its split simulator runs.

| Surface | Observed evidence | Still required |
|---|---|---|
| Shared control core | 25 Node tests pass; bounded targets, release, stale input, pending switch and unsupported capabilities | No hardware transport exists |
| Native Mac | Fresh GitHub clone builds; public alpha.3 ZIP downloaded, SHA-256 and extracted signature verified; build 4 reopened through `native/start.command` with verified unchanged-build reuse. 36 model checks, 11 FPV and 11 generated-image Vision checks pass | Current human trials on each camera and sustained continuous control |
| Generated-hand streaming | Latest short asynchronous run passes both pixel-buffer and JPEG paths: zero unintended held interruptions, all three held checkpoints active, one required held-switch stop per source. Maximum accepted delivery: 17.15 ms / 24.95 ms | Longer runs and real human camera trials; earlier timing failures remain relevant |
| iPhone simulator | 9 hosted tests pass. Four UI workflows covered: portrait aim/switch/limits/release, landscape drive, unavailable sensors, synthetic robot-video receipt/stop | Physical camera and LiDAR tests; simulator receipt is not real robot footage |
| iPad simulator | 9 hosted tests pass. Four UI workflows covered, including landscape and synthetic video start/stop | Physical camera, USB camera and supported-device LiDAR tests |
| Vision Pro simulator | 9 hosted tests pass. Three UI workflows covered: aim/switch/limits/release, explicit unavailable spatial tracking, synthetic video start/stop | Physical headset authorization, gaze/pinch and immersive hand/world tracking |
| Physical iPhone/LiDAR | Paired phone reached over LAN again at 06:25 PST; Developer Mode still disabled. Final unsigned arm64 device-SDK build passes | Enable Developer Mode on the phone, then install and test camera/depth, permissions, interruptions and rotation |
| Physical iPad | Paired device unavailable again at 06:25 PST | Install and live camera workflow; capability-gate LiDAR on the actual device |
| Physical Vision Pro | Paired headset unavailable again at 06:25 PST. Final unsigned arm64 device-SDK build passes | Install, hand/world authorization, immersive tracking and interruption checks |
| MacBook webcam | Downloadable native source; local webcam uses standard AVFoundation | Build and human gesture test on the MacBook; no executable remote MacBook connection was available in this session |
| Mac mini Opal | Build 4 fresh Opal C1 receipt verified at 06:25 PST, with counter increasing beyond 1,100 frames. No hand detected; simulation stayed stopped. Composer is listed but its fresh start was not completed because the UI changed during testing | Human hand trials on C1 and Composer; fresh Composer receipt |
| Robot FPV | Native Mac UI received actual Reachy video; prior lamp-switch stop passed. Build 4 passive check received 18 then 30 frames, reported two-hand rejection, then no hand and a stale-frame warning; command estimate stayed zero. Earlier receive-only probe: 11 frames in 15.08 seconds; no audio, recording or motor output | Smooth real FPV and end-to-end receipt on physical Apple clients |
| LAN video relay | Python tests pass for authentication/read-only routing, frame-size validation and stale frame removal. Apple image/endpoint checks and synthetic loopback UI receipt pass on all three simulator types | Physical LAN-client receipt; no remote internet deployment claimed |

## What changed after failures

- iOS camera orientation now uses the device rotation coordinator rather than
  forcing external cameras into portrait. Analysis and preview share quarter-turn
  orientation. Rotation requires a fresh open hand; actual camera rotation still
  requires device validation.
- Camera disconnection/interruption stops capture, stale preview is hidden, and
  callbacks from removed camera outputs are rejected on both Mac and iOS.
- A system permission prompt stops movement without cancelling its pending camera
  request. Backgrounding still stops inputs and robot video.
- Noninteractive SceneKit geometry is excluded from accessibility navigation;
  accessible target buttons and pose/status text remain available.
- UI tests now account for the fixed clutch and keyboard, avoid an extra bottom
  inset on iPad, and address the correct scroll surface on visionOS. The iPad
  keyboard-dismissal stall is retained as a failed run; connecting with the
  keyboard open passed. This is not proof that all keyboard behavior is resolved.
- The streaming report now counts the mandatory held-device-switch stop separately
  from unintended held interruptions. No production freshness limit was relaxed.

Earlier JPEG runs failed fresh pinch/recovery during delayed delivery, and earlier
simulator runs failed due to boot timeouts, keyboard animation waits or test scroll
navigation. They were not relabeled as passes. The final hand-streaming run used
all simulators shut down (host load average about 39), the production asynchronous
tracker and real monotonic time. Its generated camera supplied 30 fps; inference
was throttled by the normal tracker. This is a short functional/timing check, not
an endurance result or a human webcam trial. A safe stop during a timing gap is
correct but is not smooth continuous control.

The coordinated simulator pause was released before these checks. Tests ran
sequentially and dedicated simulators were shut down afterward. No shared
CoreSimulator service was restarted.

## Evidence and reproduction

Retained local result bundles under `apple/evidence/`:

- `iPhone-full-04.xcresult`: hosted checks and earlier UI results; receiver setup failed.
- `iPhone-ui-08.xcresult`: receiver, touch/switch/limits and sensor checks passed;
  landscape scrolling failed after a test helper change.
- `iPhone-landscape-09.xcresult`: landscape passed after restoring iOS scrolling.
- `iPad-full-06.xcresult`: hosted, landscape and unavailable-sensor checks passed;
  keyboard wait and an overly strict test inset failed.
- `iPad-recheck-07.xcresult`: receiver and aim/switch/limits/release passed.
- `Vision-full-05.xcresult`: hosted and unsupported-spatial UI checks passed;
  whole-application scroll automation failed.
- `Vision-recheck-06.xcresult`: receiver and aim/switch/limits/release passed.

The latest generated-hand report and per-source traces are in
[`docs/evidence/`](evidence/). They contain synthetic gesture/target metadata only.
Simulator screenshots contain synthetic scene/fixture imagery, not home footage.

iPad before and after a short hold followed by release (the latter correctly
remains NOT ALIGNED because the operator released before reaching the target):

<img src="screenshots/ipad-fpv-before.png" width="280" alt="iPad before aiming at Exhibit"> <img src="screenshots/ipad-fpv-released.png" width="280" alt="iPad stopped at 19.5 degrees toward a requested 24.2 degrees">

```sh
node --test test/*.test.mjs
bash native/scripts/test-native.sh
python3 native/scripts/test_fpv_relay.py
```

The native script exits 1 for a functional failure, 2 for interrupted continuous
control with other checks passed, and 0 for all covered checks passed.

For Apple UI video tests, first run `python3 native/scripts/fpv_test_server.py` in a
separate terminal. It serves an explicitly synthetic JPEG on loopback only, never
opens a camera, and stops with Ctrl-C. Without it, receipt is skipped rather than
passed. Run `xcodebuild test` with the selected simulator destination and
`-parallel-testing-enabled NO -collect-test-diagnostics never`.

Mac build 3 entry point reverified through `native/start.command`: actual UI
drove Exhibit to yaw 0.423 rad, released, switched to Lamp with the same target,
then reported edge yaw 0.611 rad unreachable with commanded yaw bounded at 0.524
rad. Actual robot video appeared independently in the earlier pass; no screenshot of
home footage was saved. Build 3 repeated the visible aim, release, switch and
bounds checks, but its Opal permission request remained pending and was stopped.
Cameras were off afterward.

Camera, LiDAR and headset capability cannot be proven by simulator tests. The
SPECS Lens Studio Preview now has [separate partial evidence](evidence/2026-12-04/lens-preview/README.md); that earlier pass had incomplete UI/bounds gates and a failed export/recovery attempt. The December 5 targeted UI/bounds pass above supersedes those gates; standalone scene export remains incomplete. Reachable sends no motor commands; it does not disable motors owned by other apps.
