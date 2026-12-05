# Native Lens UI fix and Preview tests — December 5, 2026

**The targeted UI and synthetic-hand Preview pass is verified: 28/28 checks.**
This is Lens Studio 5.25.0.26111423, visible Preview 1, Sunlit Room / SPECS 27,
with UIKit and InteractionKit 4.0. Physical movement and remote robot networking
remain off. Physical devices, human hands and real camera feedback were not tested.

The coding-session connection was recovered by starting the installed Codex CLI
from the actual project directory and trusting its inspected, Lens-generated
local MCP configuration. Official editor tools then confirmed the correct project.
No raw HTTP fallback, software install or Lens publication was used.

## UI change

Size-64 text measured approximately 1.819 cm per line; prior rows allowed only
1.3–1.7 cm. The selected Lamp label measured 4.234 cm, exceeding its old 4.2 cm
button. Text cells now have enough space, buttons/colliders are 4.8 cm high, and
panels sit beside the robot inside the visible area. Typography and UIKit's
truncation remain enabled. Internal input identifiers were removed from the
operator hint but retained in diagnostic traces. No control policy changed.

All 23 labels fit in 14 sampled state audits, including selected actions, active
and stopped states, unreachable aim, input cut and both embodiments. Before and
final saved Preview captures:

<img src="before-preview.png" width="240" alt="Before: clipped native Lens instructions"> <img src="saved-reachy-preview.png" width="240" alt="After: complete Reachy instructions and feedback"> <img src="saved-lamp-stopped-preview.png" width="240" alt="After: complete Lamp limitations and stopped feedback">

See the [assembly layout](../../../../specs/lens/layout.json). The saved local
scene includes these positions and sizes; the public source bundle still requires
scene assembly and does not include the inherited private project.

## Fresh native tests

- Actual IK synthetic right-hand pinch and displacement drove Reachy aim and
  rendered antenna acknowledgement. Left-hand pinches operated all nine controls.
- A held Reachy-to-Lamp switch preserved the exact target ID and 3D point while
  stopping output. Device, target and action switches required a fresh clutch.
- Visitor and Exhibit were both forward-facing. Lamp's 35-degree requested pan
  was explicitly unreachable and bounded to 30 degrees; acknowledgement and
  optical beam limitations remained visible.
- Release froze pose. The continuous cut sequence stopped 201.829 ms after the
  last observed delivered frame. Restoring input while held did not restart it.
  STOP froze active output. These are frame-sampled observations, not a hard
  real-time certification.
- Joint limits and 0.6 rad/s slew held. Maximum rendered-command discrepancy was
  3.3971e-8 rad. The ten primary traces had no frame gap above 200 ms (maximum
  195.361 ms); this is a short functional pass, not an endurance guarantee.
- Four fixed panels rejected drag/rotation. Independent XYZ geometry checks
  passed, including the disabled near-field volume's 42 cm aggregate depth and
  the actual Frame collider's 1 cm depth. XY panel envelopes are disjoint.
- Saved startup passed without errors or warnings. Final state is Lamp / Exhibit /
  Direct, released and stopped, input restored. The debugger daemon was stopped.

[results.json](results.json) links every assertion to its observations.
[interaction-records.json](interaction-records.json) and
[additional-interaction-records.json](additional-interaction-records.json) retain
the exact tool sequences. Runtime object IDs are session-specific: rediscover
them before repeating a native run through CLAD.

From the repository root, revalidate the saved observations and seven source hashes:

```sh
python3 specs/lens/tests/check-ui-recovery.py
python3 specs/lens/tests/check-preview-trace.py docs/evidence/2026-12-05/lens-preview/final-continuous-cut-trace.json
```

The first command reports 35 checks: 28 recorded assertions plus seven source
hashes. These commands do not run a fresh Preview. An independent generic trace
validator also passed all 13 final traces (3,397 rows), including retained
diagnostic attempts. The screenshot-separated cut attempt had already stopped
and is excluded from watchdog proof; the continuous sequence supplies that proof.

Two-hand scale gestures, native pending-packet injection and physical tracking
remain unverified. Scaling is disabled and unchanged during the tested gestures.
FPV remains simulated; Lamp's view is a virtual aim estimate. Earlier failures
remain in the dated evidence. No raw camera media, audio or credentials are included.
