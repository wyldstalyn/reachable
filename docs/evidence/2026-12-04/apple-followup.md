# Apple simulator follow-up — December 4

All three final simulator suites passed: **41 tests, zero failures and zero skips**. These are simulator checks, not physical sensor validation.

## Fixed connection editing

The first fresh iPhone run reproduced a failure: the fixed clutch sat above the keyboard and hid the relay-token field. The retained failure capture also showed a nonzero command pose after attempted scrolling. The app now removes the clutch and stops simulation when connection fields gain focus. Camera/depth/spatial input is ignored while editing; returning to operation still uses the existing fresh-clutch policy.

The UI test follows Next from address to token, types the synthetic token, and uses Done. It asserts that the clutch is absent during editing and the pose remains unchanged, then checks video receipt and stop.

A hosted test also verifies four display rotations, cancellation of a translated/rotated camera's world pose, and rejection of behind-camera targets. This validates coordinate math only.

Product/test source commit: `5ffaf2d`. Unsigned generic iOS/iPadOS and visionOS device-SDK builds also passed on the same source; no physical installation or device run is implied.

| Run | Result | Scope |
|---|---|---|
| iPhone first full run | Failed | Relay-token field could not be made fully visible; failure retained |
| iPhone initial layout fix | Passed 13/13 | Before the added depth-rotation check and other-input editing guards |
| iPhone final | Passed 14/14, zero skipped | 10 hosted checks plus four complete UI workflows |
| iPad final | Passed 14/14, zero skipped | Video flow passed in 317.159 seconds, including repeated 60-second animation-complete waits |
| Vision Pro final | Passed 13/13, zero skipped | 10 hosted checks plus video receipt/stop, explicit unavailable spatial input, and aim/switch/limits/release |

The iPad's independent screen capture during the wait showed a dismissed keyboard, visible connection controls and stopped pose. XCTest nevertheless reported missing animation-complete notifications. The functional result must not be described as a smoothness or latency pass.

Physical status on December 4: paired iPhone locked with Developer Mode disabled; iPad and Vision Pro unavailable. No MacBook SSH service was advertised during discovery and no configured SSH host was found. This does not establish that remote access can never be configured; no MacBook execution was verified. Lens testing was separate from this Apple run; the later [December 5 native Lens pass](../2026-12-05/lens-preview/README.md) verifies the targeted UI and synthetic-hand workflow.

The synthetic loopback server opens no camera. Test simulators run sequentially, without restarting shared CoreSimulator services or altering another task's simulator.

## Actual simulator captures

The room below is the Vision Pro simulator environment, not a camera image of a home. Spatial tracking correctly reports unavailable.

![Reachable in Vision Pro simulator](vision-simulator-live.png)

| iPhone connection editing | iPad at Lamp limit |
|---|---|
| <img src="iphone-connection-editing.png" width="250" alt="iPhone connection editing with no clutch"> | <img src="ipad-lamp-limit.png" width="350" alt="iPad Lamp limit test"> |

## Reproduce

Generate the Xcode project using the root README, and run the loopback-only fixture in a separate terminal:

```sh
python3 native/scripts/fpv_test_server.py
```

Use an installed simulator ID from `xcrun simctl list devices available`:

```sh
xcodebuild -project apple/Reachable.xcodeproj -scheme ReachablePhone \
  -destination "platform=iOS Simulator,id=$REACHABLE_IOS_SIM_ID" \
  CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO \
  -collect-test-diagnostics never test
xcodebuild -project apple/Reachable.xcodeproj -scheme ReachableVision \
  -destination "platform=visionOS Simulator,id=$REACHABLE_VISION_SIM_ID" \
  CODE_SIGNING_ALLOWED=NO -parallel-testing-enabled NO \
  -collect-test-diagnostics never test
```

Run the iOS scheme separately on iPhone and iPad. A missing video fixture is a skip, not a pass; the recorded final runs had zero skipped tests. Stop the fixture with Ctrl-C afterward.

The final `.xcresult` bundles are retained locally under the original validation
checkout, `SPECS/work/Reachable-clad-publish/apple/evidence/`, not the release
checkout's `apple/evidence/`. They are not included in the GitHub source download.
On December 5, `xcrun xcresulttool get test-results summary --path <bundle>`
revalidated each original bundle: 14/14 iPhone, 14/14 iPad and 13/13 Vision Pro,
zero failed/skipped. This was a result inspection, not a new simulator run.
The Apple and native application sources are unchanged from tested commit
`5ffaf2d`. The portable [summary](apple-simulator-summary.json) records the relative
bundle names, local base, counts and source identity.
