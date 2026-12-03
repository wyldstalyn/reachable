import json
import threading
import unittest
import urllib.error
import urllib.request
from fpv_relay import Frames, Relay

class RelayTests(unittest.TestCase):
    def test_frames_expire_and_reject_oversized_data(self):
        now = [1.0]; frames = Frames(lambda: now[0])
        self.assertEqual(frames.snapshot()['state'], 'stale')
        self.assertFalse(frames.put(b'not an image'))
        self.assertFalse(frames.put(b'\xff\xd8'+b'a'*2_000_000+b'\xff\xd9'))
        self.assertTrue(frames.put(b'\xff\xd8test\xff\xd9', 'synthetic-fixture'))
        self.assertEqual(frames.snapshot()['state'], 'live')
        now[0] += 1.51
        self.assertIsNone(frames.snapshot()['jpeg'])
        self.assertFalse(frames.snapshot()['motors'])

    def test_http_authentication_and_read_only_endpoint(self):
        frames=Frames(); server=Relay(('127.0.0.1',0),frames,'test-only-token')
        thread=threading.Thread(target=server.serve_forever); thread.start()
        url=f'http://127.0.0.1:{server.server_port}/frame'
        try:
            with self.assertRaises(urllib.error.HTTPError) as error: urllib.request.urlopen(url)
            self.assertEqual(error.exception.code,401)
            req=urllib.request.Request(url,headers={'Authorization':'Bearer test-only-token'})
            with urllib.request.urlopen(req) as reply:
                self.assertEqual(reply.headers['Cache-Control'],'no-store')
                payload=json.load(reply)
                self.assertEqual(payload['state'],'stale');self.assertIsNone(payload['jpeg'])
            req.method='POST'
            with self.assertRaises(urllib.error.HTTPError) as error: urllib.request.urlopen(req)
            self.assertEqual(error.exception.code,501)
        finally:
            server.shutdown();server.server_close();thread.join()

if __name__ == '__main__': unittest.main()
