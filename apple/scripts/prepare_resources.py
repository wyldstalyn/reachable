from pathlib import Path
root=Path(__file__).resolve().parents[2]
out=root/'apple/Resources';out.mkdir(exist_ok=True)
(out/'intent-core.js').write_text((root/'src/intent.js').read_text().replace('export ','')+(root/'src/native-bridge.js').read_text())
(out/'lamp-kinematics.json').write_bytes((root/'public/assets/lamp-kinematics.json').read_bytes())
