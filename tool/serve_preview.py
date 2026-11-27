import argparse
from hashlib import sha256
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
from ipaddress import IPv4Address
import json
from pathlib import Path
import socket
from urllib.parse import urlsplit
import webbrowser


PREVIEW_ADDRESS = ("127.0.0.1", 8767)
PREVIEW_BUILD = Path(__file__).resolve().parents[1] / "build" / "web"
PREVIEW_WORKER = Path(__file__).with_name("preview_worker.js")
BOOT_FILES = (
    "index.html", "flutter_bootstrap.js", "flutter.js", "main.dart.js",
    "drift_worker.dart.js", "sqlite3.wasm", "version.json",
)


def preview_worker():
    files = [PREVIEW_BUILD / name for name in BOOT_FILES]
    for directory in ("assets", "canvaskit"):
        files.extend(
            path for path in (PREVIEW_BUILD / directory).rglob("*")
            if path.is_file() and path.suffix not in {".map", ".symbols"}
        )
    template = PREVIEW_WORKER.read_text(encoding="utf-8")
    build_hash = sha256(template.encode("utf-8"))
    names = []
    for file in sorted(files):
        name = file.relative_to(PREVIEW_BUILD).as_posix()
        names.append(name)
        build_hash.update(name.encode("utf-8"))
        build_hash.update(sha256(file.read_bytes()).digest())
    return (
        f"const buildVersion = {json.dumps(build_hash.hexdigest())};\n"
        f"const buildFiles = {json.dumps(names)};\n"
        + template
    ).encode("utf-8")


class PreviewHandler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(PREVIEW_BUILD), **kwargs)

    def send_head(self):
        if urlsplit(self.path).path == "/remember_you_worker.js":
            try:
                script = preview_worker()
            except OSError:
                self.send_error(503, "The preview build is not ready")
                return None
            self.send_response(200)
            self.send_header("Content-Type", "application/javascript; charset=utf-8")
            self.send_header("Content-Length", str(len(script)))
            self.end_headers()
            return BytesIO(script)
        # A build replaces files at the same URLs. Send the current file even
        # to a browser that cached an earlier build using the old server.
        if "If-Modified-Since" in self.headers:
            del self.headers["If-Modified-Since"]
        return super().send_head()

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def local_network_address():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as route:
        # UDP connect selects the interface without sending a packet.
        route.connect(("192.0.2.1", 9))
        address = IPv4Address(route.getsockname()[0])
    if not address.is_private or address.is_loopback or address.is_link_local:
        raise ValueError("Could not find a private network IPv4 address.")
    return str(address)


def main():
    parser = argparse.ArgumentParser(description="Serve the local Flutter preview.")
    parser.add_argument("--open", action="store_true", help="Open the preview after binding.")
    target = parser.add_mutually_exclusive_group()
    target.add_argument("--bind", help="Computer address to listen on.")
    target.add_argument("--lan", action="store_true", help="Listen on the active private network address.")
    args = parser.parse_args()

    if not (PREVIEW_BUILD / "flutter_bootstrap.js").is_file():
        parser.exit(1, "The Flutter preview build is missing. See README.md.\n")

    try:
        host = local_network_address() if args.lan else args.bind or PREVIEW_ADDRESS[0]
    except (OSError, ValueError) as error:
        parser.exit(1, f"Could not open the Wi-Fi preview: {error}\n")
    address = (host, PREVIEW_ADDRESS[1])
    try:
        server = ThreadingHTTPServer(address, PreviewHandler)
    except OSError as error:
        parser.exit(1, f"Could not start the preview server: {error}\n")

    with server:
        url = f"http://{address[0]}:{address[1]}/"
        print(f"Remember You preview at {url}", flush=True)
        if args.lan:
            print("Open this address on a phone connected to the same network.", flush=True)
            print("Keep this window open while testing. Press Ctrl+C to stop.", flush=True)
        if args.open:
            webbrowser.open(url)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
