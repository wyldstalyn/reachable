# Sustained synthetic hand control — December 5, 2026

Both native Mac asynchronous camera input paths passed three 30-second drive
holds: Reachy, Lamp after a fresh clutch, and recovery after stale input.
All six holds completed with zero unintended interruptions. This is generated
image input through the production Apple Vision tracker and simulation model,
using real monotonic time. No physical camera, robot motor or sensor was opened.

| Path | Observations | Median / maximum accepted delivery | Unintended held interruptions |
| --- | ---: | ---: | ---: |
| Pixel buffer | 1,357 | 8.11 / 15.35 ms | 0 |
| JPEG | 1,372 | 11.57 / 31.09 ms | 0 |

Each path also passed held-switch rejection, fresh-clutch Lamp movement, release,
stale-input stop, fresh recovery, and hand-loss stop. Each recorded one required
held-switch stop; those are correctly excluded from unintended interruptions.
The watchdog remains 200 ms. These delivery measurements are observed inference
latencies, not end-to-end rendering or network latency guarantees.

The standalone StreamingTests executable was compiled from the source hashes
retained here and run with `REACHABLE_STREAM_HOLD_SECONDS=30`, the existing signed
Mac app's resources, and `native/fixtures`. Resource bytes were checked against
the current shared core and lamp JSON first. It exited 0. Invalid durations 0,
301, `nan`, and nonnumeric text were also verified to exit 1 before reading
resources. No app source or camera-permission identity changed.

To reproduce through the complete native test entry point:

```sh
REACHABLE_STREAM_HOLD_SECONDS=30 bash native/scripts/test-native.sh
```

Only the streaming executable was run in this follow-up; the broader suite's
December 4 results remain separately dated. See [report.json](report.json), the
[pixel-buffer trace](report.json.pixel-buffer.trace.json), the
[JPEG trace](report.json.jpeg.trace.json), and [source hashes](source-hashes.json).
Traces contain only generated gesture metadata, not captured camera media.

## Remaining validation

Later on December 5, the editor connection was recovered, the clipped UI was
fixed, and 28 targeted native Lens Preview checks passed. See the separate
[Lens UI recovery evidence](lens-preview/README.md). The following paragraph
preserves the state at the time of this earlier Mac streaming run.

This run does not prove sustained human webcam tracking, network camera quality,
physical LiDAR, headset tracking, or native Lens Preview control. Physical device
testing is deferred until Steven connects the devices. Lens Studio was reopened
and its saved Reachable project visibly compiled and rendered, but this coding
session lacked Lens MCP tools. Clipped Lens UI and fresh Preview interaction
tests remain unfinished; the official CLAD route requires a coding-session
restart from the actual project directory. No Lens source was changed here.

All actuation remains simulated. This follow-up does not replace the earlier
timing failures or the limitations recorded in the main validation matrix.
