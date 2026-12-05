# Native SPECS Lens source

The seven scripts in `Assets/Scripts/` ran in **Lens Studio 5.25.0.26111423, Preview 1**, using InteractionKit 4.0.0 and UIKit 4.0.0. Synthetic hands entered the real InteractionKit path. No controller-command or joint-pose injection was used for the native run.

**Status: targeted UI and synthetic-hand Preview pass verified.** The December 5 pass fixed clipped instructions and passed 28 checks covering native control, text layout, all nine controls and fixed-panel geometry. Physical devices and long-duration performance remain unverified. This directory is an authored-source bundle, **not a standalone `.esproj` or installable Lens**. The existing native Mac and Apple apps remain independently runnable from the repository root.

## Components and assembly

Use an isolated Specs project with the installed packages. Keep its System3 ThemeManager above Reachable. Do not copy an unrelated scene or package cache. Import the three GLBs from `../geometry/`, preserving the imported root's metre-to-centimetre scale of 100 and authored wrapper scale of 1.

| Script | Responsibility / required scene wiring |
|---|---|
| ReachableMain | One session and watchdog; references to UI, simulation and hand controller components |
| ReachableHandController | InteractionKit right-hand events/state; world Camera and operator UI root; mouse fixture disabled |
| ReachableSimulation | Robot stage, Reachy yaw/pitch/antennae, five ordered Lamp joints, four target markers, two cameras and one render texture |
| ReachableOperatorUI | Authored UI root; creates package-owned controls after Frame initialization; nine buttons use Direct + Indirect targeting, excluding Poke |
| ReachableSceneContracts | Joint axes and centimetre/semantic-coordinate conversion |
| ReachableIntentCore / ReachableHandSession | Byte-identical copies of the tested portable core in `../core/` |

The local tested scene used robot stage `(0,-4,-190)` cm. Semantic eye origin is stage + `(0,17.3,5.6)`, with 40 cm per target metre. Visitor `[-.28,.10,1]`, Exhibit `[.45,.12,1]`, and Limit `[.70,.05,1]` are **forward of the eyes**, not behind them. The selected displaced-hand marker replaces its fixed marker. Limit is shown when selected.

Reachy's camera is an identity child of the existing GLB `ReachyFPVMount`, which already has its 180° Y correction. Lamp uses a separately labeled virtual aim camera at the semantic eye origin. Both render target geometry on layer 29 into a 640×480 texture, render order -10. Main camera renders layers 0 and 29. This is renderer feedback, not physical camera or calibrated lamp optical feedback.

The tested UI layout uses a 48×8 cm header at `(0,31,-110)`, 30×40 controls at `(-23,-15,-130)`, 26×25 FPV at `(21,-1,-132)`, and 26×20 aim status at `(21,-27,-134)` cm, all scale 1. [layout.json](layout.json) preserves the scene settings as well as the source defaults. Size-64 body text now fits the sampled states; button/collider height is 4.8 cm. Copying scripts alone does not update existing inspector overrides or host transforms.

## Repeat the operator routine

1. Select Reachy, Visitor and Acknowledge. Open the right hand, pinch thumb/index and hold. Move the hand to adjust the selected target. Release to stop.
2. Select Exhibit and repeat. Inspect requested aim, command estimate, rendered joint readback, and simulated head FPV.
3. While still pinching, select Lamp with the other hand. The same target ID and 3D point persist, but movement stops. A continued pinch cannot restart it. Open and pinch again.
4. Select Limit. Lamp reports unreachable and caps pan at 30°. Unsupported acknowledgement stays explicit; no beam is simulated as a verified capability.
5. While driving, select Cut input. The 200 ms watchdog stops delivery; Restore while held cannot restart. Release and pinch again.
6. Select STOP while driving. Continued hold stays stopped. Leave both hands released when done.

For automation, query current Interactable IDs by name first; IDs in recorded command files belong to the captured session. Use the official CLAD `PreviewInteractTool`, always targeting the same named Preview. Read-only `global.reachableDebug.getSnapshotJson()` and `getTraceJson()` expose a 512-row metadata ring. Capture promptly: it overwrites old rows. No raw audio/video is collected.

## Recheck source and recorded evidence

From the repository root, Node with `stripTypeScriptTypes` and Python 3:

```sh
node specs/lens/tests/hand-event-order.mjs
python3 specs/lens/tests/check-recorded-cases.py
python3 specs/lens/tests/check-ui-recovery.py
python3 specs/lens/tests/check-preview-trace.py docs/evidence/2026-12-04/lens-preview/lamp-cut-restore-release-trace.json
```

The first command tests the real hand wrapper against mocked IK timing (10 cases, 50 rows); it is not native Preview proof. The other commands validate already-recorded native observations; they do not drive a new Preview run. See [the December 5 evidence report](../../docs/evidence/2026-12-05/lens-preview/README.md) for the UI fix and fresh native tests, and the [December 4 report](../../docs/evidence/2026-12-04/lens-preview/README.md) for retained earlier failures.

Next small embodiment step: add the already-library Asimov aim adapter only after inventorying its named joints and limits; reuse these target IDs and clutch checks. Do not claim universal policy transfer. Voice/Muse can supply context or corrections, never motor commands. Hoverboard forward/yaw remains a separate disabled optional base capability and is never transferred to Lamp.
