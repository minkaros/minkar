#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""How many lines of text a window shows, from a picture of the screen.

  bc-lines.py SCREEN.png X Y WIDTH HEIGHT

The window's frame is in pixels from the top left. Its title bar and its
scroller are left out. The background is the colour most pixels have; a
line is a band of rows with many pixels far from it. Prints
"lines=N background=P%".
"""
import collections, struct, sys, zlib


def read_png(path):
    data = open(path, 'rb').read()
    at, idat, head = 8, b'', None
    while at < len(data):
        size, kind = struct.unpack('>I4s', data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if kind == b'IHDR':
            head = struct.unpack('>IIBBBBB', body)
        elif kind == b'IDAT':
            idat += body
        at += size + 12
    width, height, depth, color, _, _, interlace = head
    if depth != 8 or color not in (2, 6) or interlace:
        sys.exit('bc-lines: a PNG of 8-bit RGB is expected')
    n, raw, rows = (3 if color == 2 else 4), zlib.decompress(idat), []
    stride, last = width * n, bytearray(width * n)
    for y in range(height):
        start = y * (stride + 1)
        kind, row = raw[start], bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride if kind else 0):
            a = row[i - n] if i >= n else 0
            b, c = last[i], (last[i - n] if i >= n else 0)
            if kind == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                add = a if pa <= pb and pa <= pc else b if pb <= pc else c
            else:
                add = (0, a, b, (a + b) // 2)[kind]
            row[i] = (row[i] + add) & 255
        rows.append(row)
        last = row
    return width, height, n, rows


def main():
    width, height, n, rows = read_png(sys.argv[1])
    x, y, w, h = (int(v) for v in sys.argv[2:6])
    left, right = max(0, x + 4), min(width, x + w - 24)
    top, bottom = max(0, y + 26), min(height, y + h - 8)
    lines = [[bytes(r[i * n:i * n + 3]) for i in range(left, right)] for r in rows[top:bottom]]
    count = collections.Counter(p for r in lines for p in r)
    back, most = count.most_common(1)[0]
    bands, inside = 0, False
    for r in lines:
        ink = sum(max(abs(p[k] - back[k]) for k in range(3)) > 90 for p in r) >= 30
        bands += ink and not inside
        inside = ink
    print('lines=%d background=%d%%' % (bands, 100 * most // sum(count.values())))


main()
