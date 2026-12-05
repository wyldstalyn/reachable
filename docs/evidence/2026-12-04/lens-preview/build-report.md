# Reachable CLAD build report

**Partially verified.** The native Lens was built through CLAD step agents, with parallel independent source/UI and audit work and sequential scene writes. Root drove the actual Preview interactions and collected returned audit payloads. All seven source files compiled; final startup and static audits passed. Thirteen recorded control assertions passed. The runtime audit and exhaustive interaction gate remain partial; do not interpret compilation as completion.

The meshes reuse the existing Reachy Mini procedural proxy, Autonomous Lamp fixture and target marker. They are not scans, official robot dynamics or newly generated production assets. Import units and world bounds were measured. No SFX or icons were requested; controls use text and package UI.

Self-caused limitations: clipped instructions/limitations in multiline UI, four fixed Frame interactables without independent interaction verification, and no portable standalone Lens export in this source bundle. Later held sequences experienced frame gaps and safe stale stops; the cause and smoothness remain unresolved. Tracking-loss and old-packet injection were covered offline but not in native Preview. Physical device availability is a separate external limitation.

### Machine-readable summary (for router/verifier)

```yaml
status: partially-verified
tier: interactive
execution:
  mode: mixed
  wave1_dispatch: parallel
  note: CLAD step agents authored components; root drove native Preview and recorded evidence.
asset_manifest:
  meshes: [ReachableReachyMini.glb, ReachableAutonomousLamp.glb, ReachableTargetMarker.glb]
  sfx: []
  icons: []
  ui_modules: [ReachableOperatorUI.ts]
  scripts: [ReachableMain.ts, ReachableIntentCore.ts, ReachableHandSession.ts, ReachableHandController.ts, ReachableSimulation.ts, ReachableSceneContracts.ts, ReachableOperatorUI.ts]
backend_deviations:
  - {mesh: ReachableReachyMini.glb, backend: existing-library-proxy, reason: User requested reuse of installed robot assets.}
  - {mesh: ReachableAutonomousLamp.glb, backend: existing-library-fixture, reason: User requested the existing Autonomous Lamp embodiment.}
  - {mesh: ReachableTargetMarker.glb, backend: existing-library-fixture, reason: Reused portable scene marker.}
ui_packages:
  UIKit: {installed_version: 4.0.0, contract: references/uikit-4.0.md, imports_verified: true}
  InteractionKit: {installed_version: 4.0.0}
spatial_layout: |
  Robot stage (0,-4,-190) cm; both embodiment wrappers use scale 1.
  Imported GLB child roots use scale 100 exactly once.
  Semantic target origin is stage + (0,17.3,5.6), with 40 cm per target metre.
  Visitor [-.28,.10,1], Exhibit [.45,.12,1], Limit [.70,.05,1] are forward targets.
  Header (0,31,-110); controls (-12,-22,-110); FPV (14,-13,-112); aim (14,-31,-114).
synckit_hygiene: null
physical_actuation: false
remote_networking: false
raw_sensor_collection: false
lens_publication: false
```
