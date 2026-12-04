# Reachable offline geometry draft

The included GLBs and centimetre descriptors can be consumed directly without running the exporter or installing Node/Three. This folder is self-contained and can be copied into `specs/geometry` in the Reachable repository.

To regenerate from this folder using an existing resolvable `three` package:

```sh
node export-geometry.mjs
```

The package manifest pins Three 0.187.0, the version used for the distributed outputs. Standard `three` and `three/addons` imports are the default. To use an existing Three package elsewhere without installing anything, set `REACHABLE_THREE_ROOT` to its package directory (the directory containing its `package.json`, `build` and `examples`). For example, after setting `THREE_PACKAGE_DIR` to an existing package:

```sh
REACHABLE_THREE_ROOT="$THREE_PACKAGE_DIR" node export-geometry.mjs
REACHABLE_THREE_ROOT="$THREE_PACKAGE_DIR" node test-clean-copy.mjs
```

No installation, network, editor connection, motor transport or animation loop occurs. The exporter writes only this directory. The clean-copy test creates and removes an owned OS temporary directory, regenerates outputs there, checks byte-identical hashes and writes `clean-copy-evidence.json` here. These files are **not yet imported or rendered in Lens Studio** and do not satisfy native Preview verification.

Inputs are vendored in `fixtures`: only the exact relevant Reachy constructor/helpers, Lamp kinematics and three frozen target envelopes. No unrelated private application assets, Duck assets or private source tree are needed. `source-provenance.json` records original repository-relative references and SHA-256 values. The envelope fixture is planning input, **not scene-ready evidence**. The native visual reference is `../../native/Sources/Simulation.swift` when distributed in `specs/geometry`; that file is not required to run the exporter. To deliberately use the repository's current Lamp data, override the bundled snapshot:

```sh
REACHABLE_LAMP_KINEMATICS=../../public/assets/lamp-kinematics.json node export-geometry.mjs
```

The validation report records the override's content hash without exposing the local absolute path. Changing kinematics can change bounds; inspect the resulting report. `test-clean-copy.mjs` always uses the bundled snapshot for reproducibility.

## Assets and measured proportions

| Name | Measured x/y/z cm | Frozen plan envelope cm | Geometry |
| --- | --- | --- | --- |
| ReachableReachyMini | 19.80 / 29.61 / 16.20 | 18 / 30 / 16 | 40 mesh nodes, 7,088 triangles |
| ReachableAutonomousLamp | 22.39 / 28.66 / 18.00 | 22 / 36 / 18 | 12 mesh nodes, 5,680 triangles |
| ReachableTargetMarker | 3.60 / 3.60 / 3.60 | 3.6 / 3.6 / 3.6 | 1 mesh node, 1,472 triangles |

Original proportions are retained. Reachy exceeds the nominal x/z envelope; Lamp exceeds x slightly. No axis scaling or uniform resizing was applied to force agreement. Lamp bounds use controller home `[0,0.2,0,0,0]`; all five static URDF origins remain intact. Reachy exports semantic zero after clearing the existing constructor's initial decorative antenna animation.

For each asset:

- `.glb`: standard glTF metre units, local translations/mesh vertices unchanged from the source units. Materials and articulated scene hierarchy included; no clips or cameras.
- `.lens-cm.json`: explicit scene descriptor with mesh positions and node translations multiplied by 100 **once**, quaternions and dimensionless scales unchanged. The root remains scale 1. It includes vertex/index/normal arrays, materials, parent indices, joints and attachment nodes.
- `geometry-validation.json`: source hashes, exact bounds, named joints/pivots, source axes, limits, per-asset counts and executable validation results.

Choose **one** import route. If importing GLB, measure the resulting Lens hierarchy and apply a single unit conversion only if the importer has not already converted metres to centimetres. Never multiply a cm descriptor by 100 again. Check the rest-pose bounds above before binding control. Keep the authored stage offset and target presentation scale separate from robot unit conversion.

## Articulation and attachments

Reachy reuses the exact `createReachyMiniPreview` constructor from `private-teleop/public/party-companions.js`, vendored with its two helpers in `fixtures/reachy-mini-constructor.mjs`. The original constructor body is unchanged; only its export keyword is removed to scope it inside a factory with injected Three and metadata. No unrelated Duck source/assets or Reachy geometry reconstruction is included. Original `reachy_` joint prefixes are removed so the exported names match the plan:

```
ReachableReachyMini
  body_yaw                 position (0,9.5,0) cm; dynamic +Y
    head_pitch             position (0,7.8,0) cm; dynamic +X
      left_antenna         position (-6.2,3.5,-0.6) cm; semantic angle around -Z
      right_antenna        position (+6.2,3.5,-0.6) cm; semantic angle around -Z
      ReachyEyeReference   position (0,0,5.6) cm; forward +Z
      ReachyFPVMount       position (0,0,6.4) cm; rotation Y=180 degrees
```

Positive head_pitch tilts the +Z eye direction downward. The controller therefore uses negative head_pitch for positive semantic tilt. `ReachyFPVMount` is a transform, not an exported camera: attach a Lens camera looking local -Z and avoid applying the Y rotation twice. Its local -Z correctly becomes robot +Z; the validation also checks combined nonzero body/head pose. Base meshes stay outside body_yaw.

Lamp ports the existing `Simulation.swift` primitive fixture using the original `lamp-kinematics.json` origins, original axes and ±1.570796-rad vendor joint limits. These are source joint limits, **not permission to exceed the tighter semantic adapter limits**. The node chain is:

```
ReachableAutonomousLamp
  LampURDFFrame            static X=-90 degrees, converting URDF Z-up to scene Y-up
    base_yaw_origin        static xyz, Rz(rpy.z)*Ry(rpy.y)*Rx(rpy.x)
      base_yaw             dynamic normalized original axis
        base_pitch_origin
          base_pitch
            elbow_pitch_origin
              elbow_pitch
                wrist_pitch_origin
                  wrist_pitch
                    wrist_roll_origin
                      wrist_roll
```

Static origins must never be overwritten when setting dynamic joint quaternions. Child-link proxy cylinders run from each parent to its next joint origin, matching the native simulation. The native platform's adaptive orange is represented here by sRGB `#ff9500`; primitive tessellation uses Three geometry with the same dimensions. These rendering choices do not change joint transforms. Lamp optical extrinsics are unknown; **no optical-forward calibration, beam or physical camera mount is claimed or exported**. The parent app must provide the separately labeled virtual semantic aim view.

## Truth labels and tests

Use “Reachy Mini · Playground proxy” and “Autonomous Lamp · optical aim uncalibrated”. Neither is validated hardware CAD or physics. Target identity remains separate from the reusable marker mesh, with controller-assigned mint/orange/charcoal material state.

The repeatable export verifies nonempty geometry, unique named joints, actual GLB decoding and bounds, cm descriptor reconstruction, original Lamp origins/axes, exact URDF rotation ordering, and rest-target front-facing dot products. The three planned scene points are 40 cm forward of the rest eye reference, along robot +Z. This is offline numeric geometry evidence only; it does not verify Lens import materials, native Preview input, rendering, hardware sensing, or a closed-loop controller.
