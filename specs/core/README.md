# Reachable offline control-core drafts

These files are drafts for the approved `hello-world/.clad/steps/plan.json` script contract. They have not been copied into a Lens project. They are **not** a completed CLAD scripts step, a Lens compilation, a Preview test, or a closed-loop scene demonstration.

- `ReachableIntentCore.ts` ports `Reachable/src/intent.js`. It exports `IntentController`, `DEVICES`, `TARGETS`, `WATCHDOG_MS`, `RATE_RAD_S`, `mapIntent`, `commandedAim`, `physicalActuation`, and the shared TypeScript interfaces.
- `ReachableHandSession.ts` ports `private-teleop/src/hand-intent-session.js`. It imports the core by relative extensionless path for later Lens integration. No scene, browser, camera, network, or motor APIs are imported.
- `port-evidence.json` records exact original-source and draft SHA-256 hashes, compiler/runtime versions, comparison counts, and scope limitations.
- `synthetic-command-trace.json` contains synthetic state snapshots with requested versus commanded aim, target identity, epoch, sequence, unsupported capabilities, and unreachable status. The field `aim.observed` preserves the canonical API name; it is only the inverse-mapped command estimate, never a renderer or hardware measurement.

## API for the scripts agent

`new HandIntentSession(source)` accepts `lens_preview_synthetic_hand` or `specs_hand_tracking` and starts with the visitor target on Reachy. One owner should call:

```ts
session.step(nowMs, {tracked: true, pinching: false}); // fresh open-hand observation
session.beginPinch(nowMs, true);                     // actual native pinch-down event
session.step(nowMs, {tracked: true, pinching: true, offset: [dx, dy, dz]});
session.step(nowMs, {tracked: true, pinching: false}); // freeze immediately on release
```

Time is receiver-local monotonic milliseconds. Offsets are semantic metres from the frozen pinch anchor; the hand adapter must perform the specified camera-frame conversion and suppress UI pinches. A polled held hand cannot start a drive. `beginPinch` returns a boolean, so capture the camera frame only when accepted. Duplicate pinch events cannot reset the anchor.

- `selectDevice('reachy' | 'lamp')`, `selectTarget('visitor' | 'exhibit' | 'edge')`, `stop(reason?)`, `step(...)`, and `snapshot()` return `IntentSnapshot`.
- `selectAction('acknowledge' | 'direct')` is the one additive helper: it composes the original `stop` plus `control.selectTarget` while preserving the existing target ID and point. It is tested against that exact canonical composition. It invalidates the clutch, like target/device selection.
- `engaged`, `anchor`, `lastFrame`, `sequence`, `source`, and `control` preserve the existing adapter API. Do not write them from UI components.
- `control.tick(nowMs)` remains available to the owner when heartbeat delivery is intentionally cut. The main update loop must keep ticking while input is cut so the 200 ms watchdog can stop active motion. Restoring input must not fabricate a new pinch event.
- `IntentController` keeps `stop`, `selectTarget`, `select`, `receive`, `tick`, and `snapshot` unchanged. `receive` rejects wrong epochs, non-increasing sequence numbers, stale/future packets, invalid sources, tracking loss, and bad targets. `physicalActuation()` always throws.

Snapshot pose order is `DEVICES[device].joints`. Snapshot copies protect the controller's target/pose arrays. The devices' homes, bounds, metadata, and target registry are recursively frozen. All joint angles are radians. Forward is semantic +Z; Lens rendering conversion belongs outside this core.

The exact 200 ms watchdog boundary and 0.6 rad/s joint slew limit are preserved. Target/device/action changes require release and a subsequent clutch. Switching saves/restores each embodiment's pose and increments the epoch. Reachy acknowledges with its existing bounded antenna pulse only while clutched; Lamp reports that capability unsupported and maps aim through its own five joints. Lamp prototype bounds are narrower than vendor URDF travel; optical calibration is unverified. `edge` is the outside-Lamp-range fixture: the requested target stays unchanged and status stays `unreachable` even when the bounded pose settles. Beam and optional base motion remain disabled.

## Portable layout and reproduction

The distributable location is `<Reachable>/specs/core`. Its default canonical control source is `../../src/intent.js`, relative to this folder. The original hand-session reference is vendored byte-for-byte under `fixtures/canonical/hand-intent-session.js`; the test runner redirects only its generated import to the selected canonical core. `fixtures/canonical/provenance.json` preserves both original source hashes and repository-relative origins. The vendored control fixture is used to assemble a self-contained portability test; normal repository tests use the repository's live `src/intent.js`.

From `<Reachable>/specs/core`:

```sh
node test-differential.mjs
node test-portability.mjs
```

No npm dependencies or installation are required when Node provides `node:module.stripTypeScriptTypes`. The verified runtime is Node 26.8.1. Built-in type stripping runs behavioral tests; it does **not** validate types. If no compiler is present, evidence explicitly records that the typecheck was skipped.

To also perform strict ES2021 typing with an existing TypeScript compiler script:

```sh
REACHABLE_TSC=../../node_modules/typescript/bin/tsc node test-differential.mjs
REACHABLE_TSC=../../node_modules/typescript/bin/tsc node test-portability.mjs
```

`REACHABLE_TSC` is a caller-supplied path; the example assumes the repository already has TypeScript installed. Without that override, the differential runner also checks for an existing `tsc` on PATH. No command installs it. For Node without built-in stripping, an existing compiler is required and supplies emitted runtime files as well as strict checking.

For an unintegrated draft folder, select a source explicitly (paths are relative to the caller's current directory):

```sh
REACHABLE_CORE_SOURCE=fixtures/canonical/intent.js node test-differential.mjs
```

`REACHABLE_HAND_SOURCE` can similarly select another local hand reference; it must retain the original `./intent.js` import. Source hashes in every report identify exactly which inputs were tested, without embedding machine-specific paths.

`test-portability.mjs` creates an unrelated temporary `<repo>/src/intent.js` and `<repo>/specs/core` layout containing only distributable files. It runs there with an empty PATH and no original-workspace imports. A second strict run occurs only if `REACHABLE_TSC` is explicitly supplied. `portability-evidence.json` reports both outcomes separately. Generated files under `.test-build` are ignored and should not be distributed.

The runner compares exact returns, errors, internal state, and snapshots against canonical modules over named safety scenarios and deterministic generated operations. It also asserts bounds, slew, freeze, fresh-clutch, target identity, unsupported motion, and unreachable behavior independently of equality checks. Prior successful results and traces are retained under `evidence/pre-portability`; only their source-path labels were normalized to repository-relative identifiers.

The successful offline run verifies portable behavior only. Later integration must still verify Lens TypeScript compatibility, actual InteractionKit inputs, UI-pinch suppression, the articulated node readback, forward target geometry, simulated FPV, and native Preview closed-loop evidence. No camera images/audio are collected by either runner.
