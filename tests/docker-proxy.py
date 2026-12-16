"""Test-only Unix relay with restrictive permissions and full duplex Docker I/O."""
import os
from pathlib import Path
import selectors
import signal
import socket
import socketserver
import sys


class Relay(socketserver.BaseRequestHandler):
    def handle(self):
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as upstream:
            upstream.connect('/upstream/docker.sock')
            with selectors.DefaultSelector() as selector:
                selector.register(self.request, selectors.EVENT_READ, upstream)
                selector.register(upstream, selectors.EVENT_READ, self.request)
                while selector.get_map():
                    for key, _ in selector.select():
                        try:
                            data = key.fileobj.recv(65536)
                            if data:
                                key.data.sendall(data)
                            else:
                                selector.unregister(key.fileobj)
                                key.data.shutdown(socket.SHUT_WR)
                        except (BrokenPipeError, ConnectionResetError):
                            return


class Server(socketserver.ThreadingUnixStreamServer):
    daemon_threads = True


assert os.geteuid() == 0, 'Only the test relay needs root to own its fixture socket'
signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
with Server('/fixture/docker.sock', Relay) as server:
    os.chown(server.server_address, 0, int(sys.argv[1]))
    os.chmod(server.server_address, 0o660)
    Path('/fixture/ready').touch()
    server.serve_forever(poll_interval=0.1)
