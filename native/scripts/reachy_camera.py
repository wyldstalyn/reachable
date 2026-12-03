"""Media-only Reachy viewer. JPEG frames stay in a pipe; no files or motor client.

Uses the desktop suite's installed GStreamer receiver. Audio pads are discarded;
send transceivers and the SDK audio-send chain are explicitly disabled.
"""
import argparse
import base64
import json
import signal
import sys
import time

def emit(value):
    print(json.dumps(value), flush=True)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--host', default='reachy-mini.local')
    ap.add_argument('--seconds', type=float, default=0)
    ap.add_argument('--probe', action='store_true', help='Count frames; emit no image bytes')
    args = ap.parse_args()
    from reachy_mini.media.webrtc_client_gstreamer import GstWebRTCClient
    from websockets.sync.client import connect
    from reachy_mini.media.camera_constants import get_camera_specs_by_name
    from reachy_mini.media.gstreamer_utils import get_sample
    from gi.repository import Gst

    class VideoOnly(GstWebRTCClient):
        def read_jpeg(self):
            # The stock helper pauses its encoder after each occasional still.
            # Reuse that encoder but keep it running for this local video viewer.
            frame = self.read()
            if frame is None:
                return None
            height, width = frame.shape[:2]
            if self._jpeg_pipeline is None or self._jpeg_resolution != (width, height):
                self._release_jpeg_encoder()
                self._build_jpeg_encoder(width, height)
                self._jpeg_pipeline.set_state(Gst.State.PLAYING)
            self._jpeg_appsrc.push_buffer(Gst.Buffer.new_wrapped(frame.tobytes()))
            return get_sample(self._jpeg_appsink, self.logger, timeout_ns=Gst.SECOND)

        def _on_new_transceiver(self, _bin, transceiver):
            transceiver.set_property('direction', 3)  # RECVONLY

        def _setup_audio_send_chain(self):
            pass

        def _webrtcsrc_pad_added_cb(self, source, pad):
            if pad.get_name().startswith('audio'):
                sink = Gst.ElementFactory.make('fakesink')
                sink.set_property('sync', False)
                self._pipeline_record.add(sink)
                pad.link(sink.get_static_pad('sink'))
                sink.sync_state_with_parent()
            else:
                super()._webrtcsrc_pad_added_cb(source, pad)

    Gst.init(None)
    # This does not construct ReachyMini, change torque/yaw, or acquire/release media.
    # Same producer-list protocol as the SDK helper, with bounded local networking.
    with connect(f'ws://{args.host}:8443', proxy=None, open_timeout=5) as ws:
        ws.recv(timeout=5)
        ws.send(json.dumps({'type':'list'}))
        producers = json.loads(ws.recv(timeout=5)).get('producers', [])
    peer = next(p['id'] for p in producers if p.get('meta', {}).get('name') == 'reachymini')
    camera = VideoOnly(peer_id=peer, signaling_host=args.host,
                       camera_specs=get_camera_specs_by_name('wireless'))
    running = True
    def stop(*_):
        nonlocal running
        running = False
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    started = time.monotonic()
    count = 0
    try:
        camera.open()
        emit({'event':'connecting', 'source':'reachy-camera', 'audio':False, 'motors':False})
        while running and (not args.seconds or time.monotonic()-started < args.seconds):
            frame = camera.read_jpeg()
            if frame:
                count += 1
                if not args.probe:
                    emit({'event':'frame', 'jpeg':base64.b64encode(frame).decode(), 'sequence':count})
            time.sleep(.1)
    finally:
        camera.close()
        emit({'event':'stopped', 'frames':count, 'elapsed':round(time.monotonic()-started,2),
              'recorded':False, 'audio':False, 'motors':False})
    return 0 if count else 2

if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception as exc:
        emit({'event':'error', 'message':str(exc)})
        sys.exit(1)
