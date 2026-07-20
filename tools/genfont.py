#!/usr/bin/env python3
"""Generate a tiny 5x7 pixel bitmap font for Connect IQ (AngelCode BMFont text
format + PNG atlas). Pure stdlib, no Pillow needed.

Output:
    resources/fonts/labels_0.png   (glyph atlas, white glyphs on transparent)
    resources/fonts/labels.fnt     (BMFont text descriptor)

Uppercase A-Z, digits 0-9, space, '.' and '-' are included (enough for every
metric label and the "DOEL 163-170" cadence target line).
Re-run from the repo root:  python3 tools/genfont.py
"""
import os, zlib, struct

# 5 wide x 7 tall glyphs, one string per row, '1' = pixel on.
# Order here is the atlas order; ids are derived from the character.
GLYPHS = {
    "A": ["01110","10001","10001","11111","10001","10001","10001"],
    "B": ["11110","10001","10001","11110","10001","10001","11110"],
    "C": ["01110","10001","10000","10000","10000","10001","01110"],
    "D": ["11110","10001","10001","10001","10001","10001","11110"],
    "E": ["11111","10000","10000","11110","10000","10000","11111"],
    "F": ["11111","10000","10000","11110","10000","10000","10000"],
    "G": ["01110","10001","10000","10111","10001","10001","01111"],
    "H": ["10001","10001","10001","11111","10001","10001","10001"],
    "I": ["11111","00100","00100","00100","00100","00100","11111"],
    "J": ["00111","00010","00010","00010","00010","10010","01100"],
    "K": ["10001","10010","10100","11000","10100","10010","10001"],
    "L": ["10000","10000","10000","10000","10000","10000","11111"],
    "M": ["10001","11011","10101","10101","10001","10001","10001"],
    "N": ["10001","10001","11001","10101","10011","10001","10001"],
    "O": ["01110","10001","10001","10001","10001","10001","01110"],
    "P": ["11110","10001","10001","11110","10000","10000","10000"],
    "Q": ["01110","10001","10001","10001","10101","10010","01101"],
    "R": ["11110","10001","10001","11110","10100","10010","10001"],
    "S": ["01111","10000","10000","01110","00001","00001","11110"],
    "T": ["11111","00100","00100","00100","00100","00100","00100"],
    "U": ["10001","10001","10001","10001","10001","10001","01110"],
    "V": ["10001","10001","10001","10001","10001","01010","00100"],
    "W": ["10001","10001","10001","10101","10101","11011","10001"],
    "X": ["10001","10001","01010","00100","01010","10001","10001"],
    "Y": ["10001","10001","01010","00100","00100","00100","00100"],
    "Z": ["11111","00001","00010","00100","01000","10000","11111"],
    "0": ["01110","10001","10011","10101","11001","10001","01110"],
    "1": ["00100","01100","00100","00100","00100","00100","01110"],
    "2": ["01110","10001","00001","00010","00100","01000","11111"],
    "3": ["11110","00001","00001","01110","00001","00001","11110"],
    "4": ["00010","00110","01010","10010","11111","00010","00010"],
    "5": ["11111","10000","11110","00001","00001","10001","01110"],
    "6": ["00110","01000","10000","11110","10001","10001","01110"],
    "7": ["11111","00001","00010","00100","01000","01000","01000"],
    "8": ["01110","10001","10001","01110","10001","10001","01110"],
    "9": ["01110","10001","10001","01111","00001","00010","01100"],
    ".": ["00000","00000","00000","00000","00000","00110","00110"],
    "-": ["00000","00000","00000","01110","00000","00000","00000"],
}

GW, GH = 5, 7          # glyph box
CELL = GW + 1          # 1px gutter between glyphs in the atlas
ORDER = list(GLYPHS.keys())
ATLAS_W = CELL * len(ORDER)
ATLAS_H = GH


def build_png(path):
    # RGBA: white opaque where glyph is on, transparent black elsewhere.
    rows = []
    for y in range(ATLAS_H):
        row = bytearray()
        row.append(0)  # PNG filter type 0
        for x in range(ATLAS_W):
            gi, gx = divmod(x, CELL)
            on = gx < GW and GLYPHS[ORDER[gi]][y][gx] == "1"
            row += b"\xff\xff\xff\xff" if on else b"\x00\x00\x00\x00"
        rows.append(bytes(row))
    raw = b"".join(rows)
    comp = zlib.compress(raw, 9)

    def chunk(typ, data):
        c = typ + data
        return struct.pack(">I", len(data)) + c + struct.pack(">I", zlib.crc32(c) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", ATLAS_W, ATLAS_H, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", comp)
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def build_fnt(path, png_name):
    lines = []
    lines.append('info face="LabelPixel" size=7 bold=0 italic=0 charset="" unicode=0 '
                 'stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0 outline=0')
    lines.append('common lineHeight=8 base=7 scaleW=%d scaleH=%d pages=1 packed=0 '
                 'alphaChnl=1 redChnl=0 greenChnl=0 blueChnl=0' % (ATLAS_W, ATLAS_H))
    lines.append('page id=0 file="%s"' % png_name)

    chars = []
    # space
    chars.append("char id=32 x=0 y=0 width=0 height=0 xoffset=0 yoffset=0 "
                 "xadvance=3 page=0 chnl=15")
    for gi, ch in enumerate(ORDER):
        chars.append("char id=%d x=%d y=0 width=%d height=%d xoffset=0 yoffset=0 "
                     "xadvance=%d page=0 chnl=15"
                     % (ord(ch), gi * CELL, GW, GH, GW + 1))

    lines.append("chars count=%d" % len(chars))
    lines.extend(chars)
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")


def main():
    # sanity: every glyph is exactly GW x GH
    for ch, g in GLYPHS.items():
        assert len(g) == GH, "glyph %r has %d rows" % (ch, len(g))
        for r in g:
            assert len(r) == GW, "glyph %r row %r wrong width" % (ch, r)

    out = os.path.join(os.path.dirname(__file__), "..", "resources", "fonts")
    out = os.path.abspath(out)
    os.makedirs(out, exist_ok=True)
    build_png(os.path.join(out, "labels_0.png"))
    build_fnt(os.path.join(out, "labels.fnt"), "labels_0.png")
    print("wrote", os.path.join(out, "labels_0.png"))
    print("wrote", os.path.join(out, "labels.fnt"))


if __name__ == "__main__":
    main()
