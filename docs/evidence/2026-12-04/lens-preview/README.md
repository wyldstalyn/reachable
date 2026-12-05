# Native Lens Preview — December 4, 2026

**Partially verified, not a finished Lens.** The build compiled, started, and ran in the actual Lens Studio Preview 1 on the Mac mini. Synthetic hands went through InteractionKit into Reachable's shared intent/session, bounded embodiment adapter, renderer and FPV view. Physical actuation and remote networking remained absent.

## Recorded control results

[Machine-readable assertions and trace checks](closed-loop-summary.json) report **13/13 control assertions passed**. All retained trace files passed finite-joint, position-limit, 0.6 rad/s rate, stopped-pose, renderer-readback, forward-target and motors/network-off checks. Traces overlap the 512-row ring and must not be counted as independent trials.

- Right-hand pinch and displacement moved Exhibit; release froze its rendered pose.
- A held Reachy → Lamp switch preserved Exhibit ID and exact 3D point, stopped movement, and rejected continued hold. Release/re-pinch drove Lamp.
- Cutting delivery while held stopped through the watchdog without UI-hover suppression. The first stopped sample was **226.1 ms after the last pre-cut record** for a configured 200 ms timeout. This is frame-sampled evidence, not a hard real-time latency guarantee.
- Restoring delivery while still held did not restart movement.
- Lamp's 35° requested pan was bounded to 30° and reported unreachable.
- Reachy's acknowledgement produced a rendered antenna pulse of about 0.218 rad. Lamp explicitly reported unsupported acknowledgement and aimed only.
- STOP transitioned from an active sample to stopped; continued hold could not restart it. Final input-cut state was off and hands were released.

## Real screenshots, synthetic scene

These are supplementary orthographic renders of the running Lens, not hardware camera frames:

![Reachy with simulated head FPV](reachy-final-orthographic.png)
![Lamp with virtual aim view](lamp-final-orthographic.png)
![Lamp selected limit target, orange unreachable state; stopped pose is retained](lamp-unreachable-orthographic.png)

The limit screenshot shows the later **stopped retained pose**, not the earlier 30° bounded-drive sample. Use `lamp-unreachable-snapshot.json` and its trace for that command/readback evidence. [Full actual Preview panel screenshot](final-preview-panel.png) preserves the native UI's real appearance and clipping; orthographic captures are not substitutes for that audit.

## Failures and remaining checks

- Final runtime audit reports clipped second lines, including clutch instructions and simulation limitations. Compile/startup and static audit pass, but that does not clear this UI defect.
- Later runs recorded frame gaps and watchdog stops during held gestures. Smooth continuous control is **not** established. The Reachy limit target was classified reachable, but its late-run convergence was interrupted and is not counted as a convergence pass.
- [Interaction gate](interaction-verify.json): nine action controls have numerical transform/bounds and visual checks; four fixed Frame pinches completed with unchanged transforms, but their aggregate size checks remain incomplete. The full checker therefore exits **1**, not a full interaction pass. [Fixed-panel follow-up](fixed-frame-summary.json) records successful pinches and unchanged transforms; package interaction affordances changed their aggregate bounds, so no independent size verdict is claimed. Two control attempts timed out before successful retries; raw records retain those failures.
- Native tracking-loss injection and delivery of an old pending packet were not exercised. Those cases have separate offline controller/wrapper coverage, not native proof.
- FPV is simulated renderer feedback. Lamp aim is virtual and optically uncalibrated; beam and acknowledgement are unsupported. No dynamics, hardware safety certification, internet teleoperation, or physical robot response is claimed.
- Physical iPhone/LiDAR, iPad, Vision Pro, SPECS hardware and MacBook webcam trials remain pending. Steven will connect the Apple devices later. The separate [41-test Apple simulator pass](../apple-followup.md) does not test those sensors.

CLAD's full-build workflow limits this pass to three audit/fix cycles; the remaining UI defect is retained as a self-caused limitation. No further fix was folded into these recorded results.

## Reproduction and source identity

See [native Lens source and routine](../../../../specs/lens/README.md) and its SHA-256 source manifest. `final-commands.json` records a subset of later tool arguments; `interaction-geometry-raw.json` includes each button action and post-action full transform/bounds. Current runtime IDs must be discovered anew before replay. Metadata contains synthetic target/gesture state only.

The canonical typed core and GLBs were reused unchanged. No inherited private scene, package cache, credentials or user camera/audio capture is included. This repository addition is a source/evidence bundle; it is not a standalone Lens project export. Mac/iOS/iPadOS/visionOS source and their run instructions remain at the repository root.

## Subsequent portable-scene export attempt

The official editor export call failed its destination check and Lens Studio exited; zero export files were produced. The saved scene hash still exactly matches the previously tested build. The standard recovery launch reached Reachable startup, but its MCP tool list did not settle within 120 seconds, and the recovery script stopped that instance. [Exact metadata](native-export-attempt.json) preserves the failed attempt. The standalone Lens package remains unavailable; the source bundle and Mac/Apple apps are unchanged. A working editor session and verified export-path contract are required before retrying.
