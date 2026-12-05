# Reachable SPECS development foundation

This folder contains the native SPECS source, portable core and robot assets. The local Lens ran in Preview; **the public bundle is not a standalone Lens project or a completed CLAD build**. Use the root README to run the existing Mac, iOS/iPadOS and visionOS applications.

Reachable keeps a human operator in the loop: acknowledge a visitor, then direct their attention to a target. A single explicit hold-to-drive intent maps through separate Reachy Mini and Autonomous Lamp adapters. Releasing, losing tracking, switching device/target/action, or stale input requires a fresh release and pinch before movement can resume. All movement is simulated.

## Included

- `lens/`: seven authored native Lens scripts, IK event-order regression and recorded-evidence validators.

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

## Native Lens status

The [native Lens source bundle](lens/README.md) ran in actual Lens Studio Preview with synthetic InteractionKit hands. The December 5 targeted pass fixed clipping and passed **28 checks** for control behavior, all nine pinch controls, text fit and fixed-panel geometry. Release, held switches, fresh clutch, stale delivery, STOP, unsupported acknowledgement and bounded unreachable Lamp aim all passed.

[The December 5 evidence report](../docs/evidence/2026-12-05/lens-preview/README.md) preserves the fresh traces and before/after screenshots. The earlier [December 4 report](../docs/evidence/2026-12-04/lens-preview/README.md) remains as failure history. Physical tracking, native pending-packet injection and long-duration performance are still unverified. The bundle requires scene assembly and is not a standalone `.esproj` or published Lens.

Physical SPECS, Apple-device sensors and MacBook webcam trials remain separate. Lamp optical aim is uncalibrated; acknowledgement and beam are unsupported. Motors, locomotion, hoverboard and remote networking remain off. No raw camera/audio collection was added.
