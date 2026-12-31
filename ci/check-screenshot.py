#!/usr/bin/env python3
"""Reject a blank or unrendered game screenshot. Requires only Python stdlib."""
import struct
import sys
import zlib
from pathlib import Path


def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p-a), abs(p-b), abs(p-c)
    return a if pa <= pb and pa <= pc else b if pb <= pc else c


def read_png(path):
    data = Path(path).read_bytes()
    if data[:8] != bytes([137, 80, 78, 71, 13, 10, 26, 10]):
        raise ValueError("Not a PNG screenshot")
    position = 8
    image_data = []
    header = None
    while position + 12 <= len(data):
        size, kind = struct.unpack(">I4s", data[position:position+8])
        chunk = data[position+8:position+8+size]
        if position + 12 + size > len(data):
            raise ValueError("Truncated PNG")
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"IDAT":
            image_data.append(chunk)
        elif kind == b"IEND":
            break
        position += size + 12
    if header is None:
        raise ValueError("Missing PNG header")
    w, h, bits, color, compression, filters, interlace = header
    if not (100 <= w <= 4096 and 100 <= h <= 4096):
        raise ValueError(f"Unexpected screenshot size: {w}x{h}")
    if bits != 8 or color not in (2, 6) or compression or filters or interlace:
        raise ValueError(f"Unsupported PNG screenshot mode: {header}")
    channels = 3 if color == 2 else 4
    stride = w * channels
    raw = zlib.decompress(b"".join(image_data))
    if len(raw) != (stride+1)*h:
        raise ValueError("Invalid PNG scanlines")
    previous = bytearray(stride)
    rows = []
    for y in range(h):
        offset = y*(stride+1)
        mode = raw[offset]
        row = bytearray(raw[offset+1:offset+1+stride])
        if mode:
            for i in range(stride):
                a = row[i-channels] if i >= channels else 0
                b = previous[i]
                c = previous[i-channels] if i >= channels else 0
                if mode == 1:
                    add = a
                elif mode == 2:
                    add = b
                elif mode == 3:
                    add = (a+b)//2
                elif mode == 4:
                    add = paeth(a, b, c)
                else:
                    raise ValueError(f"Invalid PNG filter {mode}")
                row[i] = (row[i] + add) & 255
        rows.append(row)
        previous = row
    return w, h, channels, rows


def colors(w, h, channels, rows, x0, y0, x1, y1):
    for y in range(int(y0*h), int(y1*h), 2):
        row = rows[y]
        for x in range(int(x0*w), int(x1*w), 2):
            i = x*channels
            yield row[i], row[i+1], row[i+2]


def main(path, orientation="landscape"):
    w, h, channels, rows = read_png(path)
    if (w > h) != (orientation == "landscape"):
        raise ValueError(f"Expected {orientation} screenshot, got {w}x{h}")
    # Examine the unobstructed pitch region, excluding the upper scoreboard
    # and lower help/radar panels. Green markup alone cannot fill this region.
    field = list(colors(w, h, channels, rows, .10, .30, .90, .82))
    green = sum(g >= 40 and g-r >= 9 and g-b >= 9 and g >= 1.12*r and g >= 1.12*b
                for r, g, b in field) / len(field)
    # HUD score/time panel is dark with pale, high-contrast lettering.
    hud = list(colors(w, h, channels, rows, .32, .018, .68, .15))
    dark = sum(max(r, g, b) < 105 for r, g, b in hud) / len(hud)
    bright = sum(min(r, g, b) >= 130 for r, g, b in hud) / len(hud)
    print(f"Rendered frame {w}x{h}: pitch-green={green:.1%}, HUD dark={dark:.1%}, HUD bright={bright:.1%}")
    if green < .07:
        raise ValueError("Rendered football pitch is missing/blank (less than 7% grass-colored pixels)")
    if dark < .10 or bright < .003:
        raise ValueError("Expected visible score/time HUD is missing")
    print("PASS: Android screenshot contains rendered pitch and visible HUD.")


if __name__ == "__main__":
    try:
        main(*sys.argv[1:3])
    except (ValueError, OSError, IndexError, struct.error, zlib.error) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
