import json
import os

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class HeartbeatHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/health":
            self.send_error(404)
            return

        body = b'{"status":"ok"}\n'
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        if self.path != "/heartbeat":
            self.send_error(404)
            return

        try:
            length = int(self.headers.get("Content-Length", "0"))
            if not 0 < length <= 4096:
                raise ValueError

            heartbeat = json.loads(self.rfile.read(length))
            if not isinstance(heartbeat, dict):
                raise ValueError

            for field in ("site", "message_id"):
                value = heartbeat.get(field)
                if not isinstance(value, str) or not value.strip():
                    raise ValueError
        except (ValueError, UnicodeDecodeError):
            self.send_error(400, "Expected JSON with a site and message_id")
            return

        event = {
            "event": "heartbeat_received",
            "site": heartbeat["site"],
            "message_id": heartbeat["message_id"],
        }
        print(json.dumps(event), flush=True)
        self.send_response(204)
        self.end_headers()

if __name__ == "__main__":
    host = os.getenv("BIND_ADDRESS", "127.0.0.1")

    with ThreadingHTTPServer((host, 8080), HeartbeatHandler) as server:
        print(f"Listening on http://{host}:8080", flush=True)
        server.serve_forever()