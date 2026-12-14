#!/usr/bin/env python3
"""Dino models redo (docs/169 s8.1): receive the meshes and textures a scratch Studio posts while dumping a generated model with
EditableMesh / EditableImage, and write them to build/dino-dump/<dir>/. Keeps running until Studio posts /done or --timeout seconds pass.

Studio posts (HttpService:PostAsync from the plugin context, localhost):
  /save?dir=raptor&name=Head.obj                   OBJ text (Roblox mesh space, 1 unit = 1 stud)
  /save?dir=raptor&name=Head_1024x1024.rgba        raw RGBA bytes (buffer), turned into Head.png here (Pillow)
  /save?dir=raptor&name=parts.json                 part centres, sizes and names
  /done

    python tools/blender/mesh_receiver.py [--port 8767] [--timeout 600]
"""
import argparse
import pathlib
import re
import sys
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, HTTPServer

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "build/dino-dump"


def safe(text):
    return re.sub(r"[^A-Za-z0-9_.-]", "_", text)


class Handler(BaseHTTPRequestHandler):
    done = False

    def reply(self, code, body=b"ok"):
        self.send_response(code)
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        """GET /src?path=src/shared/LowPolyClips.luau: hand a repo source file (src/ only) to the scratch Studio, so a regenerated clip module
        reaches the test place without rebuilding it."""
        url = urllib.parse.urlparse(self.path)
        rel = (urllib.parse.parse_qs(url.query).get("path") or [""])[0]
        target = (ROOT / rel).resolve()
        if url.path != "/src" or not str(target).startswith(str((ROOT / "src").resolve())) or not target.is_file():
            self.reply(404, b"no")
            return
        self.reply(200, target.read_bytes())
        print("served", rel, flush=True)

    def do_POST(self):
        url = urllib.parse.urlparse(self.path)
        if url.path == "/done":
            Handler.done = True
            self.reply(200)
            print("done", flush=True)
            return
        query = urllib.parse.parse_qs(url.query)
        folder = OUT / safe((query.get("dir") or ["dump"])[0])
        name = safe((query.get("name") or ["file.bin"])[0])
        data = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        folder.mkdir(parents=True, exist_ok=True)
        m = re.match(r"(.+)_(\d+)x(\d+)\.rgba(?:\.(\d+))?$", name)  # Studio posts at most 1 MB, so a texture comes in numbered chunks
        if m:
            key = folder / (m.group(1) + ".rgba")
            if not m.group(4) or m.group(4) == "0":
                key.write_bytes(b"")
            with open(key, "ab") as fh:
                fh.write(data)
            w, h = int(m.group(2)), int(m.group(3))
            raw = key.read_bytes()
            if len(raw) >= w * h * 4:
                from PIL import Image
                Image.frombytes("RGBA", (w, h), raw[:w * h * 4]).save(folder / (m.group(1) + ".png"))
                key.unlink()
                print("saved", folder.name, m.group(1) + ".png", w, h, flush=True)
        else:
            (folder / name).write_bytes(data)
            print("saved", folder.name, name, len(data), "bytes", flush=True)
        self.reply(200)

    def log_message(self, *args):
        pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8767)
    ap.add_argument("--timeout", type=int, default=600)
    a = ap.parse_args()
    server = HTTPServer(("127.0.0.1", a.port), Handler)
    server.timeout = 2
    end = time.time() + a.timeout
    while not Handler.done and time.time() < end:
        server.handle_request()
    sys.exit(0 if Handler.done else 1)


if __name__ == "__main__":
    main()
