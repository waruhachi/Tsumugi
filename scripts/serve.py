#!/usr/bin/env python3
"""usage: serve.py REPORT [FOLDER]   serves FOLDER (tests/App without one) on 127.0.0.1:8787 and writes what the page reports to REPORT"""
import http.server, json, mimetypes, os, pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
folder = root / (sys.argv[2] if len(sys.argv) > 2 else "tests/App")
report = open(sys.argv[1], "w", buffering=1)
mimetypes.add_type("application/vnd.apple.mpegurl", ".m3u8")
mimetypes.add_type("video/mp2t", ".ts")


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    picture_accept = ""

    def send_headers_back(self):
        if "picture" in self.path:
            Handler.picture_accept = self.headers.get("Accept", "")
        data = json.dumps({**self.headers, "Picture-Accept": Handler.picture_accept}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        name = pathlib.Path(self.path.split("?")[0]).name
        if name == "headers":
            return self.send_headers_back()

        path = folder / name if name else next(folder.glob("*.html"))
        if not path.is_file():
            return self.send_error(404)

        data = path.read_bytes()
        wanted = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        first = int(wanted[1]) if wanted else 0
        last = min(int(wanted[2]), len(data) - 1) if wanted and wanted[2] else len(data) - 1

        self.send_response(206 if wanted else 200)
        self.send_header("Content-Type", mimetypes.guess_type(path)[0] or "application/octet-stream")
        self.send_header("Accept-Ranges", "bytes")
        if wanted:
            self.send_header("Content-Range", f"bytes {first}-{last}/{len(data)}")
        self.send_header("Content-Length", str(last - first + 1))
        self.end_headers()
        self.wfile.write(data[first:last + 1])

    def do_POST(self):
        report.write(self.rfile.read(int(self.headers["Content-Length"])).decode() + "\n")
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *_):
        pass


http.server.ThreadingHTTPServer(("127.0.0.1", int(os.environ.get("PORT", 8787))), Handler).serve_forever()
