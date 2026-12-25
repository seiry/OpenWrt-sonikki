"""Stands in for api.github.com and github.com: serves whatever releases/<name> the test points at."""
import http.server
import json
import pathlib
import ssl
import sys

address, directory, cert, key = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3], sys.argv[4]


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/repos/concord-net/concord/releases/latest":
            body = (directory / "latest.json").read_bytes()
        elif self.path.startswith("/asset/"):
            body = (directory / self.path.split("/")[-1]).read_bytes()
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert, key)
server = http.server.ThreadingHTTPServer((address, 443), Handler)
server.socket = context.wrap_socket(server.socket, server_side=True)
print(json.dumps({"serving": str(directory)}), flush=True)
server.serve_forever()
