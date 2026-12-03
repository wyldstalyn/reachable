# Validation matrix — work in progress

| Surface | Current evidence | Still required |
|---|---|---|
| Shared control core | 25 Node tests pass | Full regression after packaging |
| Native Mac | Fresh exported source builds; 25 Node, 35 model, 11 FPV and 11 generated-image Vision checks pass | Concurrent-load streaming run stopped safely but failed JPEG fresh recovery; smooth human trials still required |
| iPhone simulator | Build, 7 hosted unit tests and 2 UI workflows pass; FPV before/after screenshots | New live-video receiver workflow and final revision recheck |
| iPad simulator | Build shared with iPhone; dedicated tests running | UI workflow/layout pass |
| Vision Pro simulator | visionOS build passes; dedicated tests starting | Runtime and UI workflow pass |
| Physical iPhone/LiDAR | Paired phone probe: locked, Developer Mode disabled | Install, authorize camera, live hand/depth/full workflow |
| Physical iPad | Paired device unavailable | Install and full camera/depth capability test |
| Physical Vision Pro | Paired headset unavailable | Install, hand/world authorization, immersive tracking and interruption tests |
| MacBook webcam | Portable native source prepared | Build and live human gesture test on MacBook |
| Mac mini Opal | Prior live frame receipt; generated images exercise detector | Fresh human hand test with each Opal device |

A passing simulator test cannot establish physical camera, LiDAR, optics or hand
tracking behavior. No physical actuation is enabled on any platform.

Receive-only real Reachy probe: 11 frames in 15.08 seconds on Dec 3, 2026. No recording, audio or motor output. This proves receipt, not smooth FPV or end-to-end mobile receipt.
