#!/usr/bin/env python3
"""Validate recorded native Preview metadata, never generate or inject input."""
import argparse
import json
import math
from pathlib import Path

LIMITS = {
    'reachy': [(-.65, .65), (-.3, .3), (-.6, .6), (-.6, .6)],
    'lamp': [(-.523599, .523599), (.174533, .235), (-.105, .105), (-.035, .035), (0, 0)],
}

def validate(rows):
    errors = []
    maximum_rate = 0.0
    driven = set()
    stopped = 0
    previous = None
    for index, row in enumerate(rows):
        def require(condition, message):
            if not condition:
                errors.append({'row': index, 'detail': message})
        device = row['device']
        pose = row['pose']
        rendered = row['rendererJointAngles']
        require(device in LIMITS, 'unknown embodiment')
        require(row['hardware'] is False and row['remoteNetworking'] is False,
                'physical or remote transport flag present')
        require(row['beamSupported'] is False, 'unsupported lamp beam claimed')
        require(row['source'] == 'lens_preview_synthetic_hand', 'unexpected evidence source')
        require(row['inputKind'] == 'IK_right_tracked_hand', 'input is not IK hand path')
        require(len(pose) == len(LIMITS[device]) == len(rendered), 'joint count mismatch')
        for joint, (value, observed, limit) in enumerate(zip(pose, rendered, LIMITS[device])):
            require(math.isfinite(value) and math.isfinite(observed), 'nonfinite joint')
            require(limit[0] - 1e-6 <= value <= limit[1] + 1e-6, f'joint {joint} outside limit')
            require(abs(value - observed) < 1e-5, f'joint {joint} renderer mismatch')
        require(row['targetPoint'][2] >= .05, 'target behind semantic frame')
        require(row['renderer']['targetForwardDot'] > 0, 'target behind rendered camera')
        if row['active']:
            driven.add(device)
            require(row['inputHeld'] and row['inputTracked'], 'active without tracked held input')
        if not row['active']:
            stopped += 1
        if previous and previous['device'] == device and previous['epoch'] == row['epoch']:
            dt = (row['monotonicTimeMs'] - previous['monotonicTimeMs']) / 1000
            require(dt >= 0, 'nonmonotonic capture')
            delta = max(abs(a-b) for a, b in zip(pose, previous['pose']))
            if dt > 0:
                maximum_rate = max(maximum_rate, delta / dt)
                require(delta <= .6 * dt + 1e-5, 'joint rate exceeds 0.6 rad/s')
            else:
                require(delta < 1e-5, 'pose jumps at same timestamp')
            if not row['active'] and not previous['active']:
                require(delta < 1e-5, 'motion while stopped')
        previous = row
    return {'rows': len(rows), 'driven_devices': sorted(driven), 'stopped_rows': stopped,
            'maximum_joint_rate_rad_s': maximum_rate, 'errors': errors,
            'passed': bool(rows) and not errors,
            'scope': 'Recorded IK Preview samples only; no hardware, optical calibration, dynamics or latency certification'}

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('trace', type=Path)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    result = validate(json.loads(args.trace.read_text()))
    encoded = json.dumps(result, indent=2)
    if args.output:
        args.output.write_text(encoded + '\n')
    print(encoded)
    raise SystemExit(0 if result['passed'] else 1)
