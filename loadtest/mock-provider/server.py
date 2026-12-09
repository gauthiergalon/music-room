"""Stand-in for the Jamendo API, for load tests.

Serves /tracks/, the only endpoint the backend calls: by id when a track is
queued (its metadata and stream URL), and by free-text search.
"""

import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse


def track(track_id, audio_format):
    return {
        "id": str(track_id),
        "name": f"Load test track {track_id}",
        "duration": 180,
        "artist_name": "Load test",
        "album_name": "Load test",
        "image": "",
        "audio": f"https://audio.invalid/{track_id}.{audio_format}",
    }


def envelope(results):
    return {
        "headers": {
            "status": "success",
            "code": 0,
            "error_message": "",
            "warnings": "",
            "results_count": len(results),
        },
        "results": results,
    }


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        if url.path.rstrip("/") != "/tracks":
            return self.reply(404, {"detail": "not found"})

        query = parse_qs(url.query)
        audio_format = query.get("audioformat", ["mp32"])[0]
        if "search" in query:
            return self.reply(200, envelope([track(n, audio_format) for n in range(1, 11)]))

        try:
            track_id = int(query.get("id", ["0"])[0])
        except ValueError:
            track_id = 0
        results = [track(track_id, audio_format)] if track_id > 0 else []
        return self.reply(200, envelope(results))

    def reply(self, status, body):
        payload = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
