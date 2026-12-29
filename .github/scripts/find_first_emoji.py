#!/usr/bin/env python3
"""Find the centre of the first coloured emoji cell in the left column of an emoji grid screenshot."""
import struct
import sys
import zlib


def load_rows(path):
    data = open(path, "rb").read()
    pos = 8
    idat = []
    width = height = color_type = 0
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + length]
        if kind == b"IHDR":
            width, height, _bd, color_type, _comp, _filt, _inter = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"IDAT":
            idat.append(chunk)
        pos += 12 + length
    raw = zlib.decompress(b"".join(idat))
    channels = {0: 1, 2: 3, 4: 2, 6: 4}[color_type]
    stride = width * channels
    previous = bytearray(stride)
    p = 0
    rows = []
    for _y in range(height):
        filt = raw[p]
        p += 1
        line = bytearray(raw[p:p + stride])
        p += stride
        if filt == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 255
        elif filt == 2:
            for i in range(stride):
                line[i] = (line[i] + previous[i]) & 255
        elif filt == 3:
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((a + previous[i]) >> 1)) & 255
        elif filt == 4:
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                b = previous[i]
                c = previous[i - channels] if i >= channels else 0
                pp = a + b - c
                pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                pred = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pred) & 255
        rows.append(line)
        previous = line
    return width, height, channels, rows


def main():
    if len(sys.argv) < 2:
        print("usage: find_first_emoji.py <screenshot.png> [top_y] [bottom_y]", file=sys.stderr)
        sys.exit(1)
    width, height, channels, rows = load_rows(sys.argv[1])
    top = int(sys.argv[2]) if len(sys.argv) > 2 else 1900
    bottom = int(sys.argv[3]) if len(sys.argv) > 3 else min(height, 3100)
    x0, x1 = 15, min(width, 220)

    counts = []
    for y in range(max(0, top), min(height, bottom)):
        row = rows[y]
        count = 0
        for x in range(x0, x1):
            r = row[x * channels]
            g = row[x * channels + 1]
            b = row[x * channels + 2] if channels >= 3 else r
            mx = max(r, g, b)
            mn = min(r, g, b)
            if mx > 140 and mx - mn > 50:
                count += 1
        counts.append((y, count))

    bands = []
    band_start = None
    band_end = None
    gap = 0
    for y, count in counts:
        if count >= 6:
            if band_start is None:
                band_start = y
            band_end = y
            gap = 0
        elif band_start is not None:
            gap += 1
            if gap > 4:
                bands.append((band_start, band_end))
                band_start = None
                band_end = None
    if band_start is not None:
        bands.append((band_start, band_end))

    band_start = band_end = None
    for a, b in bands:
        if b - a >= 50:
            band_start, band_end = a, b
            break
    if band_start is None:
        print("no emoji found", file=sys.stderr)
        sys.exit(1)

    min_x, max_x = width, -1
    for y in range(band_start, band_end + 1):
        row = rows[y]
        for x in range(x0, x1):
            r = row[x * channels]
            g = row[x * channels + 1]
            b = row[x * channels + 2] if channels >= 3 else r
            mx = max(r, g, b)
            mn = min(r, g, b)
            if mx > 140 and mx - mn > 50:
                min_x = min(min_x, x)
                max_x = max(max_x, x)
    if max_x < 0:
        print("no emoji x found", file=sys.stderr)
        sys.exit(1)
    print((min_x + max_x) // 2, (band_start + band_end) // 2)


if __name__ == "__main__":
    main()
