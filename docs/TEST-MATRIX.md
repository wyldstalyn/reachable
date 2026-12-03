# Validation matrix — December 3, 2026

This is a development prototype, not a completed physical-device validation.

| Surface | Observed evidence | Still required |
|---|---|---|
| Shared control core | 25 Node tests pass; bounded targets, release, stale input, pending switch and unsupported capabilities | No hardware transport exists |
| Native Mac | Fresh exported source builds; 36 model checks (including idle publication), 11 FPV and 11 generated-image Vision checks pass | Public arm64 ZIP downloaded again; checksum and extracted signature verified. Current human trials on each camera and smooth continuous control remain required |
| Generated-hand streaming | Pixel-buffer movement/safety checks pass with one hold interruption; JPEG run failed fresh recovery under concurrent host load | Repeat at settled load; investigate further if reproduced. The 200 ms watchdog is unchanged |
| iPhone simulator | 7 hosted unit tests and 2 UI workflows pass on the earlier UI revision; before/after screenshots show 24.2° commanded aim, release and lamp limits | Final receiver/keyboard revision UI rerun; end-to-end robot-video receipt |
| iPad simulator | 7 hosted unit tests pass | UI run hit prolonged animation waits; subsequent attempt timed out booting. Idle redraws removed. Final UI rerun pending |
| Vision Pro simulator | Earlier 6 hosted unit tests pass; current app + unit/UI test targets compile for arm64 simulator | Final runtime/UI pass, including receive-only video panel |
| Physical iPhone/LiDAR | Current arm64 iOS device build succeeds without signing. Paired phone found; Developer Mode disabled; earlier lock probe was locked | Install, camera permission, live hand/depth projection, interruption and orientation checks |
| Physical iPad | Paired device unavailable | Install, live camera workflow; capability-gate LiDAR on actual device |
| Physical Vision Pro | Current arm64 visionOS device build succeeds without signing; paired headset unavailable | Install, hand/world authorization, immersive tracking and interruption checks |
| MacBook webcam | Downloadable native source; local webcam uses standard AVFoundation | Fresh build and human gesture test on the MacBook |
| Mac mini Opal | Prior live frame receipt on Opal C1/Composer; generated images exercise the real detector | Fresh human hand trial for each camera |
| Robot FPV | Native Mac UI received live video alongside simulated aim; lamp switch stopped the viewer. Receive-only Reachy probe: 11 frames in 15.08 seconds; no audio, recording or motor output | Smooth FPV and end-to-end receipt on physical Apple clients |
| LAN video relay | 2 Python tests pass: authentication/read-only routing, frame-size validation and stale frame removal. Apple image/endpoint unit checks pass on iPad | UI loopback receipt test remains pending; no remote internet deployment claimed |

The host ran concurrent simulator workloads. At the user's coordinated request,
Reachable simulator testing was paused around 00:26 PST on December 3 and its
three dedicated simulators were shut down. No shared CoreSimulator service was
restarted. Runtime checks resume after the coordinated endurance run; compiling
source does not count as running those tests.

Camera, LiDAR and headset capability cannot be proven by simulator tests.
A safe stop during a timing gap is correct, but it is not a smooth-control pass.
No physical motor commands are enabled on any platform. Motor-output-off means
Reachable does not send commands; it does not disable motors owned by other apps.

## Reproduce

```sh
node --test test/*.test.mjs
bash native/scripts/test-native.sh
python3 native/scripts/test_fpv_relay.py
```

The native script exits 1 for a functional failure, 2 for interrupted continuous
control with other checks passed, and 0 for all covered checks passed. Keep the
per-source traces, which contain only synthetic target/gesture metadata.

For Apple UI video testing, run `python3 native/scripts/fpv_test_server.py` in a
separate terminal. It serves an explicitly synthetic JPEG on loopback only, never
opens a camera, and stops with Ctrl-C. Without it the receipt UI test is skipped,
not marked passed. Use `xcodebuild test` with the target simulator destination and
`-parallel-testing-enabled NO -collect-test-diagnostics never`. Avoid concurrent
simulator endurance workloads when measuring live control timing.

Mac entry point verified through `native/start.command`: actual UI drove Exhibit to yaw 0.423 rad, released, switched to Lamp with the same target, then reported edge yaw 0.611 rad unreachable with commanded yaw bounded at 0.524 rad. Real robot video was received in the independent panel; no screenshot of home footage was saved. Cameras were off at the end.
