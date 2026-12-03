"""Exercise unchanged-build reuse and signature failure recovery without opening an app."""
import hashlib
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="reachable-build-cache-") as folder:
    app = Path(folder) / "Reachable.app"
    env = {**os.environ, "REACHABLE_BUILD_DIR": folder}

    def build():
        return subprocess.run(["bash", str(root / "scripts/build.sh")], env=env,
                              capture_output=True, text=True, check=True).stdout

    build()
    executable = app / "Contents/MacOS/Reachable"
    before = hashlib.sha256(executable.read_bytes()).hexdigest()
    assert "Reusing verified build:" in build()
    assert hashlib.sha256(executable.read_bytes()).hexdigest() == before
    print("PASS: unchanged source preserves the signed executable")

    info_file = app / "Contents/Info.plist"
    info = plistlib.loads(info_file.read_bytes())
    info["CFBundleDisplayName"] = "TEST INVALID SIGNATURE"
    info_file.write_bytes(plistlib.dumps(info))
    assert subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)],
                          capture_output=True).returncode != 0
    assert "Reusing verified build:" not in build()
    subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
    assert plistlib.loads(info_file.read_bytes())["CFBundleDisplayName"] == "Reachable"
    print("PASS: modified signed bundle is rebuilt from source")
