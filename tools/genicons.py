#!/usr/bin/env python3
"""Generate the small colored metric icons for the data field (RGBA PNGs).
Pure stdlib, no Pillow. Shapes are drawn procedurally on a 20x20 canvas so they
stay crisp and are easy to tweak. Colors are baked in and chosen to read on both
the black and white watch themes (saturated mid-tones).

Output: resources/drawables/icon_*.png
Re-run from the repo root:  python3 tools/genicons.py
"""
import os, zlib, struct, math

SZ = 20  # canvas is SZ x SZ

RED   = (224, 48, 48)
BLUE  = (48, 150, 240)
GREEN = (56, 196, 96)

ICON_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..",
                                        "resources", "drawables"))


class Canvas:
    def __init__(self):
        self.px = [[(0, 0, 0, 0) for _ in range(SZ)] for _ in range(SZ)]

    def _put(self, x, y, c):
        xi, yi = int(round(x)), int(round(y))
        if 0 <= xi < SZ and 0 <= yi < SZ:
            self.px[yi][xi] = (c[0], c[1], c[2], 255)

    def disc(self, cx, cy, r, c):
        for y in range(SZ):
            for x in range(SZ):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    self.px[y][x] = (c[0], c[1], c[2], 255)

    def ring(self, cx, cy, r, t, c):
        r2, ri2 = r * r, (r - t) * (r - t)
        for y in range(SZ):
            for x in range(SZ):
                d2 = (x - cx) ** 2 + (y - cy) ** 2
                if ri2 <= d2 <= r2:
                    self.px[y][x] = (c[0], c[1], c[2], 255)

    def arc(self, cx, cy, r, t, a0, a1, c):
        r2, ri2 = r * r, (r - t) * (r - t)
        for y in range(SZ):
            for x in range(SZ):
                d2 = (x - cx) ** 2 + (y - cy) ** 2
                if not (ri2 <= d2 <= r2):
                    continue
                ang = math.degrees(math.atan2(-(y - cy), x - cx)) % 360
                inseg = (a0 <= ang <= a1) if a0 <= a1 else (ang >= a0 or ang <= a1)
                if inseg:
                    self.px[y][x] = (c[0], c[1], c[2], 255)

    def line(self, x0, y0, x1, y1, c, t=1.0):
        n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            y = y0 + (y1 - y0) * i / n
            self.disc(x, y, t, c)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(int(y0), int(y1) + 1):
            for x in range(int(x0), int(x1) + 1):
                self._put(x, y, c)

    def tri(self, p0, p1, p2, c):
        xs = [p0[0], p1[0], p2[0]]
        ys = [p0[1], p1[1], p2[1]]
        for y in range(int(min(ys)), int(max(ys)) + 1):
            for x in range(int(min(xs)), int(max(xs)) + 1):
                if _in_tri(x, y, p0, p1, p2):
                    self._put(x, y, c)


def _sign(ax, ay, bx, by, cx, cy):
    return (ax - cx) * (by - cy) - (bx - cx) * (ay - cy)


def _in_tri(x, y, a, b, c):
    d1 = _sign(x, y, a[0], a[1], b[0], b[1])
    d2 = _sign(x, y, b[0], b[1], c[0], c[1])
    d3 = _sign(x, y, c[0], c[1], a[0], a[1])
    neg = (d1 < 0) or (d2 < 0) or (d3 < 0)
    pos = (d1 > 0) or (d2 > 0) or (d3 > 0)
    return not (neg and pos)


# --- individual icons -------------------------------------------------------

def heart():
    c = Canvas()
    c.disc(6.5, 7, 4.2, RED)
    c.disc(13, 7, 4.2, RED)
    c.tri((2.5, 8.5), (17, 8.5), (9.7, 18), RED)
    return c


def stopwatch():          # GEM. PACE (average)
    c = Canvas()
    c.ring(10, 12, 6.5, 2, BLUE)
    c.rect(8, 1, 12, 3, BLUE)          # top button
    c.rect(9, 3, 11, 5, BLUE)          # stem
    c.line(10, 12, 13.5, 8.5, BLUE, 1) # hand
    c.disc(10, 12, 1.3, BLUE)          # hub
    return c


def runner():             # HUIDIGE PACE (current)
    c = Canvas()
    c.disc(13.5, 4, 2.2, BLUE)              # head
    c.line(12.5, 6, 8.5, 12, BLUE, 1.4)     # torso (leaning)
    c.line(12.5, 7.5, 16.5, 10.5, BLUE, 1.2)  # front arm
    c.line(12.5, 7.5, 8, 6.5, BLUE, 1.2)      # back arm
    c.line(9, 11.5, 13.5, 17.5, BLUE, 1.3)    # front leg
    c.line(9, 11.5, 4.5, 15.5, BLUE, 1.3)     # back leg
    c.line(13.5, 17.5, 16, 17.5, BLUE, 1.1)   # front foot
    c.line(4.5, 15.5, 3, 17, BLUE, 1.1)       # back foot
    return c


def switch():             # VOLGENDE WISSEL -> two circular arrows
    c = Canvas()
    c.arc(10, 10, 6.5, 2, 25, 155, BLUE)      # top arc
    c.arc(10, 10, 6.5, 2, 205, 335, BLUE)     # bottom arc
    c.tri((14.5, 2), (17.5, 6), (12.5, 6), BLUE)   # top-right arrowhead
    c.tri((5.5, 18), (2.5, 14), (7.5, 14), BLUE)   # bottom-left arrowhead
    return c


def road():               # AFSTAND -> road to the horizon, dashed centre line
    c = Canvas()
    c.line(4, 19, 8.5, 3, GREEN, 1.2)     # left edge
    c.line(16, 19, 11.5, 3, GREEN, 1.2)   # right edge
    c.line(10, 18, 10, 15.5, GREEN, 0.9)  # dash 1
    c.line(10, 12.5, 10, 10.5, GREEN, 0.9)  # dash 2
    c.line(10, 7.5, 10, 6, GREEN, 0.8)      # dash 3
    return c


def clock():              # TIJD
    c = Canvas()
    c.ring(10, 10, 7, 2, GREEN)
    c.line(10, 10, 10, 5, GREEN, 1)     # minute hand
    c.line(10, 10, 13, 11, GREEN, 1)    # hour hand
    c.disc(10, 10, 1.2, GREEN)
    return c


def feet():               # KADANS -> two footprints
    c = Canvas()
    # left foot
    c.disc(6.5, 10.5, 2.6, GREEN)
    c.disc(6.5, 6.5, 1.6, GREEN)
    c.disc(4.7, 8, 0.9, GREEN)
    # right foot (a step ahead)
    c.disc(13.5, 13, 2.6, GREEN)
    c.disc(13.5, 9, 1.6, GREEN)
    c.disc(15.3, 10.5, 0.9, GREEN)
    return c


ICONS = {
    "icon_hr":       heart,
    "icon_avgpace":  stopwatch,
    "icon_curpace":  runner,
    "icon_switch":   switch,
    "icon_dist":     road,
    "icon_time":     clock,
    "icon_cad":      feet,
}


def write_png(path, canvas):
    rows = []
    for y in range(SZ):
        row = bytearray()
        row.append(0)  # filter type 0
        for x in range(SZ):
            r, g, b, a = canvas.px[y][x]
            row += bytes((r, g, b, a))
        rows.append(bytes(row))
    comp = zlib.compress(b"".join(rows), 9)

    def chunk(typ, data):
        c = typ + data
        return struct.pack(">I", len(data)) + c + struct.pack(">I", zlib.crc32(c) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", SZ, SZ, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", comp)
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def main():
    os.makedirs(ICON_DIR, exist_ok=True)
    for name, fn in ICONS.items():
        path = os.path.join(ICON_DIR, name + ".png")
        write_png(path, fn())
        print("wrote", path)


if __name__ == "__main__":
    main()
