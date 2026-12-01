#!/usr/bin/env python3
"""
zt-app - a tiny internal API used to demonstrate "never trust, always verify".

Even though the network (Security Group + host firewall) only lets the web tier
reach this port, the service STILL authenticates every request with a bearer
token. Network location is never proof of identity.

- Token is read from TOKEN_FILE (provisioned by Ansible from SSM Parameter Store).
- Constant-time comparison (hmac.compare_digest) to avoid timing attacks.
- Runs as an unprivileged dedicated user, under a hardened systemd unit.
Standard library only: nothing to install, nothing to patch.
"""
import hmac
import json
import os
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TOKEN_FILE = os.environ.get("TOKEN_FILE", "/etc/zt-app/token")
PORT = int(os.environ.get("APP_PORT", "8080"))
ENVIRONMENT = os.environ.get("APP_ENV", "unknown")

with open(TOKEN_FILE, encoding="utf-8") as fh:
    TOKEN = fh.read().strip()


class Handler(BaseHTTPRequestHandler):
    server_version = "zt-app"  # do not leak the Python version
    sys_version = ""

    def _reply(self, status: int, body: dict) -> None:
        payload = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self) -> None:  # noqa: N802 (http.server naming)
        supplied = self.headers.get("Authorization", "").removeprefix("Bearer ").strip()
        if not supplied or not hmac.compare_digest(supplied, TOKEN):
            # Same answer for "no token" and "wrong token": give attackers nothing.
            self._reply(401, {"error": "unauthorized"})
            return
        self._reply(200, {
            "service": "zt-app",
            "host": socket.gethostname(),
            "environment": ENVIRONMENT,
            "message": "Hello from the app tier - request authenticated.",
        })

    def log_message(self, fmt: str, *args) -> None:
        # One line per request in the journal: who called, what, result.
        print(f"{self.client_address[0]} {fmt % args}", flush=True)


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
