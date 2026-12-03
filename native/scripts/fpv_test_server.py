"""Loopback-only synthetic video server for Apple UI tests. Never opens a camera."""
from pathlib import Path
import subprocess
import tempfile
import threading
from fpv_relay import Frames, Relay

with tempfile.TemporaryDirectory(prefix='reachable-synthetic-fpv-') as folder:
    jpg=Path(folder)/'fixture.jpg'
    subprocess.run(['sips','-s','format','jpeg',str(Path(__file__).resolve().parent.parent/'fixtures/synthetic-open-hand.png'),'--out',str(jpg)],check=True,stdout=subprocess.DEVNULL)
    data=jpg.read_bytes()
frames=Frames()
assert frames.put(data,'synthetic-fixture')
done=threading.Event()
def feed():
    while not done.wait(.25): frames.put(data,'synthetic-fixture')
threading.Thread(target=feed,daemon=True).start()
server=Relay(('127.0.0.1',18766),frames,'synthetic-test-token')
print('Synthetic-only loopback fixture ready on 127.0.0.1:18766',flush=True)
try: server.serve_forever()
except KeyboardInterrupt: pass
finally: done.set();server.server_close()
