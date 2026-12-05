# Reachable

**One operator. More ways to be there.**

An Oblique Research prototype for making remote teleoperation light enough for a
human to provide client service at a distance. Practice acknowledging a visitor
with Reachy Mini, then select Autonomous Lamp and repeat the same aim workflow.

This is currently **local simulated actuation**, not a working remote deployment.
No physical motor transport is present. Release, tracking loss, source/device
switches and stale input stop movement. The lamp explicitly ignores unsupported
acknowledgement and reports unreachable targets.

## Run on MacBook or Mac mini

A prebuilt Apple Silicon development app is available in the
[v0.2.0-alpha.3 release](https://github.com/wyldstalyn/reachable/releases/tag/v0.2.0-alpha.3).
It is ad-hoc signed, not notarized or App Store distributed. The source-build
route below is repeatable and avoids relying on a downloaded executable.


Install Apple's Xcode command line tools if needed, then:

```sh
git clone https://github.com/wyldstalyn/reachable.git
cd reachable
bash native/start.command
```

Or download the GitHub source ZIP, extract it, and double-click
`native/start.command`. It builds and opens a native SwiftUI/SceneKit app locally.
No browser, Node server, Python package, robot SDK or robot connection is required
for local webcams. The build requires macOS 14+; testing so far used macOS 27.3.
The launcher reuses an unchanged, signature-verified build so normal launches do
not repeatedly replace the app's camera-consent identity.

1. Choose the built-in, Opal or another camera exposed by macOS.
2. Click **View local webcam** and approve the normal Camera prompt.
3. Show one whole open hand, pinch thumb and index, move to aim, and release.
4. Select the lamp, open the hand again, and repeat.
5. Choose **Outside**, **Robot FPV** or **Both**. FPV follows simulated head pose;
   the lamp view is a labeled virtual aim estimate.

Camera permission belongs to each Mac. Camera video is analyzed in memory, with
no recording or upload. Reachy's real receive-only camera is separate and needs
the official Reachy Mini Control desktop suite on that Mac. See
[native setup](native/README.md).

## iPhone, iPad and Vision Pro

Xcode and XcodeGen are required to generate the project:

```sh
python3 apple/scripts/prepare_resources.py
cd apple
xcodegen generate
open Reachable.xcodeproj
```

Select **ReachablePhone** for iPhone/iPad or **ReachableVision** for Vision Pro.
Choose your signing team for a physical device. The iOS target requires iOS 17+;
the visionOS target requires visionOS 2+. Physical development installs require
an unlocked, trusted device with Developer Mode enabled.

- **Touch clutch:** choose Visitor/Exhibit/Limit test and hold to drive.
- **Camera hand (iOS/iPadOS):** native camera → Apple Vision → shared pinch policy.
- **LiDAR target:** supported rear-camera scene depth → selected surface point →
  explicit touch clutch. This is the operator camera's coordinate frame, not
  registration to a remote robot. Unsupported devices expose that limitation.
- **Vision Pro:** window controls work with system gaze/pinch. Dedicated spatial
  right-hand tracking runs in a mixed immersive space with user authorization;
  hand position maps to a virtual forward plane. No passthrough-camera access.

## Tests and evidence

```sh
node --test test/*.test.mjs
bash native/scripts/test-native.sh
bash native/scripts/render-demo.sh
```

The native script reports functional checks separately from continuous control.
Exit status **2** means real-time timing interrupted held gestures even though
movement and stop assertions passed. Do not interpret the offline instructional
video as proof of smooth live tracking. Physical camera, LiDAR and headset tests
are reported separately from simulator or generated-image tests.

Actual iPhone simulator screenshots, before and after aiming at Exhibit (synthetic scene; no robot footage):

<img src="docs/screenshots/iphone-fpv-before.png" width="240" alt="iPhone simulator before aiming"> <img src="docs/screenshots/iphone-fpv-after.png" width="240" alt="iPhone simulator after aiming and releasing">

An independent **Start robot FPV** panel on Mac lets the webcam remain your hand
input. The Apple clients use an opt-in, token-protected LAN receiver; see the
[robot-video setup](apple/README.md#real-robot-fpv). Real footage stays separate
from the simulated head because physical movement is disabled.

The [48-second generated-hand walkthrough](https://github.com/wyldstalyn/reachable/releases/download/v0.2.0-alpha.2/Reachable-synthetic-hand-walkthrough.mp4) shows open → pinch → aim → release, switching embodiments, and stale-input recovery. It is an offline instructional replay using the real detector, not live webcam or hardware evidence.

The December 4 pass completed all 41 iPhone/iPad/Vision Pro simulator tests with zero skips and fixed connection editing so it cannot engage the clutch. The iPad retained long XCTest animation waits; physical sensors remain unverified. [Screenshots and exact evidence](docs/evidence/2026-12-04/apple-followup.md) and [the test matrix](docs/TEST-MATRIX.md) distinguish those results.

## SPECS development

The [SPECS source](specs/README.md) includes a native Lens integration tested in Lens Studio Preview with synthetic InteractionKit hands. The December 5 pass fixed clipped instructions and passed **28 checks** covering aim, acknowledgement, held switching, release, stale input, bounded Lamp aim, text visibility and interaction geometry. [Before/after screenshots and exact evidence](docs/evidence/2026-12-05/lens-preview/README.md) distinguish this native simulation pass from unverified physical devices and long-duration performance. The GitHub Lens folder is a source bundle requiring scene assembly; the Mac and Apple clients above remain directly runnable.

## Boundaries

The same intent drives separate, limited adapters; this is not universal learned
policy transfer. No locomotion or hoverboard motion is enabled. Voice/Muse is a
future optional context/correction layer, never a voice-to-motor path. This R&D
prototype is separate from any Brussels event submission built on site.

Apache-2.0; third-party provenance is retained in [NOTICE](NOTICE).
