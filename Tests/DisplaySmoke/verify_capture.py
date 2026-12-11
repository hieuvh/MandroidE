"""Compare fixture-only adb screencap PNGs without third-party dependencies."""
import json
from pathlib import Path
import struct
import sys
import zlib


def inspect(path):
    data = Path(path).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    offset, compressed = 8, bytearray()
    while offset < len(data):
        size = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        chunk = data[offset + 8:offset + 8 + size]
        offset += size + 12
        if kind == b"IHDR":
            width, height, depth, color = struct.unpack(">IIBB", chunk[:10])
            assert depth == 8 and color in (2, 6)
        if kind == b"IDAT":
            compressed.extend(chunk)
    bpp = {2: 3, 6: 4}[color]
    stride = width * bpp
    raw = zlib.decompress(compressed)
    previous = bytearray(stride)
    offset = green = black = 0
    for _ in range(height):
        filt = raw[offset]
        row = bytearray(raw[offset + 1:offset + 1 + stride])
        offset += stride + 1
        for x in range(stride):
            a = row[x - bpp] if x >= bpp else 0
            b = previous[x]
            c = previous[x - bpp] if x >= bpp else 0
            if filt == 0:
                prediction = 0
            elif filt == 1:
                prediction = a
            elif filt == 2:
                prediction = b
            elif filt == 3:
                prediction = (a + b) // 2
            elif filt == 4:
                p = a + b - c
                distances = [abs(p - a), abs(p - b), abs(p - c)]
                prediction = [a, b, c][distances.index(min(distances))]
            else:
                raise AssertionError("Unexpected PNG filter")
            row[x] = (row[x] + prediction) & 255
        for x in range(0, stride, bpp):
            rgb = row[x:x + 3]
            green += rgb == bytes([47, 191, 150])
            black += rgb == bytes([0, 0, 0])
        previous = row
    return dict(size=[width, height], green=green, black=black)


if __name__ == "__main__":
    root = Path(sys.argv[1])
    result = {phase: inspect(root / f"secure-{phase}.png") for phase in ("before", "after", "restored")}
    assert result["before"]["green"] == result["restored"]["green"] == 0
    assert result["after"]["green"] > 100_000
    print(json.dumps(result, indent=2))
