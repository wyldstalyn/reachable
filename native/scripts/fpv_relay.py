"""Opt-in, receive-only LAN video bridge. One JPEG in memory; no recording/audio/motors.

Run with the Reachy desktop suite's Python. A random session token is printed
only to the operator terminal. HTTP is for a trusted LAN, never port-forward it.
"""
import argparse
import base64
import hmac
import json
import secrets
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

MAX_FRAME = 2_000_000

class Frames:
    def __init__(self, clock=time.monotonic):
        self.clock, self.lock = clock, threading.Lock()
        self.jpeg, self.at, self.sequence, self.source = None, 0, 0, 'reachy-camera'

    def put(self, jpeg, source='reachy-camera'):
        if not isinstance(jpeg, bytes) or not 4 <= len(jpeg) <= MAX_FRAME or not jpeg.startswith(b'\xff\xd8') or not jpeg.endswith(b'\xff\xd9'):
            return False
        with self.lock:
            self.jpeg, self.at, self.source = jpeg, self.clock(), source
            self.sequence += 1
        return True

    def snapshot(self):
        with self.lock:
            age = self.clock() - self.at
            fresh = self.jpeg is not None and 0 <= age <= 1.5
            return dict(source=self.source, sequence=self.sequence, ageMs=round(max(0, age)*1000),
                        state='live' if fresh else 'stale', jpeg=base64.b64encode(self.jpeg).decode() if fresh else None,
                        motors=False, audio=False, recording=False)

class Relay(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    def __init__(self, address, frames, token):
        self.frames, self.token = frames, token
        super().__init__(address, Handler)

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass  # No request/token/frame logging.

    def do_GET(self):
        if not hmac.compare_digest(self.headers.get('Authorization', ''), 'Bearer ' + self.server.token):
            self.send_error(401, 'Session token required'); return
        if self.path != '/frame':
            self.send_error(404); return
        data = json.dumps(self.server.frames.snapshot()).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        try:
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass


def receive(frames, child):
    for line in child.stdout:
        try:
            item = json.loads(line)
            if item.get('event') == 'frame':
                frames.put(base64.b64decode(item['jpeg'], validate=True))
        except (ValueError, KeyError):
            continue
    # Expire immediately when the receiver exits.
    with frames.lock:
        frames.jpeg = None


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--host', default='reachy-mini.local')
    ap.add_argument('--listen', default='127.0.0.1', help='Use 0.0.0.0 explicitly for trusted LAN devices')
    ap.add_argument('--port', type=int, default=8766)
    ap.add_argument('--fixture', type=Path, help='Synthetic JPEG ONLY; labels output synthetic-fixture')
    args = ap.parse_args()
    frames, token, child = Frames(), secrets.token_urlsafe(32), None
    server = Relay((args.listen, args.port), frames, token)
    done = threading.Event()
    if args.fixture:
        jpeg = args.fixture.read_bytes()
        if not frames.put(jpeg, 'synthetic-fixture'):
            raise SystemExit('Fixture must be a JPEG smaller than 2 MB')
        def fixture():
            while not done.wait(.25): frames.put(jpeg, 'synthetic-fixture')
        threading.Thread(target=fixture, daemon=True).start()
    else:
        child = subprocess.Popen([sys.executable, str(Path(__file__).with_name('reachy_camera.py')), '--host', args.host], stdout=subprocess.PIPE, text=True)
        threading.Thread(target=receive, args=(frames, child), daemon=True).start()
    print(f'Receive-only FPV on {args.listen}:{server.server_port}; token: {token}', flush=True)
    print('No motor APIs, audio, recording or uploads. Ctrl-C stops video. Trusted LAN only.', flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        done.set(); server.server_close()
        if child:
            child.terminate()
            try: child.wait(timeout=5)
            except subprocess.TimeoutExpired: child.kill(); child.wait()

if __name__ == '__main__':
    main()
