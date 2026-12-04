# December 4 native simulation regression

Fresh checks from an isolated checkout of Reachable e0da2a4 on the Mac mini. The build used a separate temporary app location; it did not replace the installed camera-authorized app, open a webcam, boot a device simulator, or connect a robot.

```sh
REACHABLE_BUILD_DIR=/tmp/reachable-clad-native-20261204 bash native/scripts/test-native.sh
python3 native/scripts/test_fpv_relay.py
```

Both commands exited 0. Results:

- 25 shared Node tests; camera authorization state checks; JavaScriptCore/native hand bridge tests.
- 36 native model checks and 11 head-mounted FPV checks.
- 11 generated-image Vision detector cases.
- Both 30 fps generated-hand streaming paths passed functional and continuous-hold checks, with no unintended interruption while pinched. Each correctly stopped once on a held device switch. Maximum accepted delivery was 15.30 ms for pixel buffers and 11.54 ms for JPEG.
- Two authenticated receive-only video relay tests.

The saved trace and images contain synthetic test data only. These are short asynchronous checks, not an endurance or human-camera trial.

## Rendered simulation evidence

![Reachy before aiming](reachy-before.png)
![Reachy after aiming](reachy-after.png)
![Lamp at its limit](lamp-limit.png)

The target is forward of Reachy's eyes; as the head turns, it approaches the simulated FPV crosshair. The lamp uses a separate virtual aim view, not calibrated lamp optics. An out-of-range target remains off-centre at the bounded pose.

## Not verified in this pass

SPECS Lens Studio Preview integration, physical SPECS, human webcam gestures, MacBook execution, physical iPhone/iPad camera or LiDAR, and physical Vision Pro tracking. Earlier simulator evidence remains in the main test matrix and is not relabeled as a fresh run. Physical movement remains absent.
