"""Shop web app."""

import json
import shutil
import subprocess
from http.server import BaseHTTPRequestHandler, HTTPServer

PORT = 8080
IDENTITY_SERVER = "https://id.dev.example.com"
ROUTES = {"/": "catalog", "/cart": "cart", "/checkout": "checkout"}
BUILD = subprocess.run(  # noqa: S603  # fixed git rev-parse over fixture checkout
    [shutil.which("git") or "git", "rev-parse", "--short", "HEAD"],
    capture_output=True,
    text=True,
).stdout.strip()


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/signin":
            self.send_response(302)
            self.send_header("Location", IDENTITY_SERVER + "/login")
            self.end_headers()
            return
        if self.path == "/healthz":
            body = json.dumps({"status": "ok", "build": BUILD, "db": "local"}).encode()
        elif self.path in ROUTES:
            body = ROUTES[self.path].encode()
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
