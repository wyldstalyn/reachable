# Artificial hand fixtures

These are AI-generated images, not recordings of a person or camera. Created with
Codex's built-in image-generation tool on December 2, 2026 (no external image API).
`FixtureFrames.swift` composes them into artificial camera frames; the actual
Apple Vision hand detector supplies landmarks. No ground-truth landmarks are
injected into the image-based tests or instructional video.

## Open hand prompt

Create a photorealistic synthetic test image for computer-vision hand-pose testing.
Exactly ONE adult human right hand and forearm, palm facing the camera straight
on, all five fingers fully visible and gently spread, thumb clearly separated
from index finger. Entire wrist, all knuckles, fingertips and fingers inside
image with generous empty margin. Hand centered, occupies about 65% of image
height. Natural medium skin tone and realistic anatomical proportions, exactly
five fingers. Neutral matte dark blue-gray background. Even bright studio
lighting, sharp focus, no sleeve covering wrist, no jewelry, no other body parts,
no face, no text, no labels, no logo. Landscape 4:3 image. This is an artificial
fixture, not a real person's hand.

Output: `synthetic-open-hand.png` (1448×1086).

## Pinch edit prompt

Make a paired synthetic computer-vision fixture from this image. Preserve the
same right hand, skin, camera view, background, lighting, wrist position and image
size. Change only the gesture: thumb tip and index fingertip touch gently in a
precise PINCH, with their contact clearly visible from the camera; middle, ring
and little fingers remain extended and gently separated. Palm still faces the
camera, wrist and all five fingers in frame. Exactly five anatomically correct
fingers. No text, labels, jewelry, faces or other body parts. The gesture should
look like touching thumb and index for an OK sign, but specifically tips touching
without hiding either tip, photographed frontally.

Input: open-hand image above. Output: `synthetic-pinch-hand.png` (1448×1086).

## Limits

These two fixtures verify the software path with recognizable images. They do
not establish human accuracy across skin tones, handedness, lighting, occlusion,
camera optics, compression, multiple people or real-world motion. Separate
landmark/controller tests exercise safety conditions; a human trial is still
needed on each intended camera. No claim of SPECS tracking or hardware movement.
