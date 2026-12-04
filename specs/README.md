# Reachable SPECS development foundation

This folder contains tested, portable implementation inputs for the native SPECS Lens. **It is not yet a runnable Lens project or a completed CLAD build.** Use the root README to run the existing Mac, iOS/iPadOS and visionOS applications.

Reachable keeps a human operator in the loop: acknowledge a visitor, then direct their attention to a target. A single explicit hold-to-drive intent maps through separate Reachy Mini and Autonomous Lamp adapters. Releasing, losing tracking, switching device/target/action, or stale input requires a fresh release and pinch before movement can resume. All movement is simulated.

## Included

- `core/`: typed port of the canonical controller and hand-session state machine; shared target identities, rate/position limits, freshness, switch epochs and unsupported-capability reporting.
- `geometry/`: articulated GLBs and explicit centimetre descriptors exported from the existing Reachy proxy and Autonomous Lamp fixture, with provenance, joint axes and measured bounds.
- [Fresh native regression evidence](../docs/evidence/2026-12-04/README.md): real production model/Vision code exercised using synthetic inputs, including head FPV before/after and Lamp at its aim limit.

## Run the offline control checks

From the repository root, with a recent Node version supporting `node:module.stripTypeScriptTypes`:

```sh
node specs/core/test-differential.mjs
```

For strict type checking as well, set `REACHABLE_TSC` to an existing TypeScript compiler entry point, or make `tsc` available on PATH. The report distinguishes an actual type-check pass from a skip. Tests do not install dependencies, open cameras or contact robots.

Geometry can be imported from the checked-in GLBs without Node or Three. To regenerate it, follow [geometry instructions](geometry/README.md). Choose either standard metre GLBs or the explicit centimetre descriptors, measure the imported bounds, and apply the unit conversion exactly once.

## Remaining native Lens work

The editor responded to the CLAD liveness gate before the existing project was loaded. That project did not yield a responsive Reachable Preview in this pass; the shared editor later reopened a different project. No Reachable scene writes were made.

1. Open an isolated Reachable scene through the installed CLAD router and pass project-init on that exact project. Preserve the existing SPECS/Asimov content.
2. Import and measure the articulated assets; bind the typed core to actual InteractionKit tracking and pinch events. UI interaction must suppress free-space driving.
3. Show requested aim separately from actual rendered joint readback. Keep scene targets forward of the eyes and simulated Reachy FPV attached to its head. Lamp view must remain labeled virtual and uncalibrated.
4. Drive real native Preview hand interactions: two targets, held switch plus pending old command, fresh clutch, release, tracking loss, a 200 ms input cut, and Lamp's unreachable target. Save metadata traces and synthetic scene evidence.
5. Run compile/startup, static/runtime audits, numeric bounds and interaction verification. A controller unit test or synthetic packet setter alone does not establish this closed loop.

SPECS hardware, physical Apple-device sensors and MacBook webcam operation remain separate tests. Lamp acknowledgement and beam are unsupported; locomotion and hoverboard capability are absent. Voice/Muse remains optional context only. No motor transport, raw camera/audio collection or working internet teleoperation is added here.
