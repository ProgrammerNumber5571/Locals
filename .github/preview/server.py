"""Сервер с выдуманной музыкой: нужен только для скриншотов в Preview."""
import json, math, re, struct, subprocess, wave, zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote, urlsplit

ALBUMS = [("Night Drive", "The Demos", "2026", (230, 90, 40)), ("Blue Hour", "Sample Band", "2024", (40, 90, 210))]
SONGS, COLORS = [], {}
for album, artist, year, color in ALBUMS:
    for n in range(1, 6):
        file = f"{album}/{n}. Song {n}.m4a"
        COLORS[file] = color
        SONGS.append(dict(title=f"{album} {n}", artist=artist, album=album, album_artist=artist, disk=1, track=n,
                          file=file, duration=40000, genre="Electronic", date=year, label=None,
                          bitrate=320, sample_rate=44100))

with wave.open("demo.wav", "wb") as out:
    out.setparams((1, 2, 22050, 0, "NONE", ""))
    out.writeframes(b"".join(struct.pack("<h", int(3000 * math.sin(i / 16))) for i in range(22050 * 40)))
subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "demo.wav", "demo.m4a"], check=True)
MUSIC = open("demo.m4a", "rb").read()
LYRICS = "[ti:Demo]\n" + "\n".join(f"[00:{i * 3:02d}.00]<00:{i * 3:02d}.00>Line {i} <00:{i * 3 + 1:02d}.50>of the song" for i in range(13))


def png(color, size=300):
    rows = b"".join(b"\0" + b"".join(bytes(int(c * (0.4 + 0.6 * (x + y) / (2 * size))) for c in color)
                                     for x in range(size)) for y in range(size))
    part = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
            + part(b"IDAT", zlib.compress(rows)) + part(b"IEND", b""))


COVERS = {color: png(color) for color in set(COLORS.values())}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        path = unquote(urlsplit(self.path).path)
        file = path.split("/", 2)[2] if path.count("/") > 1 else ""
        if path == "/songs":
            return self.reply(json.dumps(SONGS).encode(), "application/json")
        if path.startswith("/cover/") and file in COLORS:
            return self.reply(COVERS[COLORS[file]], "image/png")
        if path.startswith("/music/") and file in COLORS:
            return self.reply(MUSIC, "audio/mp4")
        if path.startswith("/lyrics/") and file.endswith("1.m4a"):
            return self.reply(LYRICS.encode(), "text/plain")
        self.send_response(404)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def reply(self, data, kind):
        part = re.match(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        size = len(data)
        if part:
            start, end = int(part[1]), min(int(part[2] or size - 1), size - 1)
            data = data[start:end + 1]
        self.send_response(206 if part else 200)
        if part:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


ThreadingHTTPServer(("127.0.0.1", 8080), Handler).serve_forever()
