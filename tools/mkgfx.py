#!/usr/bin/env python3
"""Deep Salvage: all the graphics, made here (an original game; the art below is this file's own).

The TK2000 hi-res screen: 280 x 192 pixels, 7 per byte (bit 0 leftmost), bit 7 the byte's palette.
Colors come from pixel pairs at even x: left pixel only = green (palette 0) or cyan (1), right only
= blue (0) or red (1), both = white, none = black. All art here is drawn in pairs ("pair x" 0-139,
2 pixels each), so colors never smear.

Outputs:
  build/scene.lz     the playfield's static scene (8K page, tools/lz.py format)
  build/title.lz     the title screen
  src/gfx.inc        tables for src/main.s: row addresses, background patterns, pair positions,
                     pre-shifted sprites (7 shifts, with masks), the font
  build/scene.png, build/title.png, build/sprites.png   previews (as the emulator shows them, 3x)
"""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, '..')
sys.path.insert(0, HERE)
import lz  # noqa: E402

K, W, G, B, C, R = 'K', 'W', 'G', 'B', 'C', 'R'
GROUP = {G: 0, B: 0, C: 1, R: 1, W: None, K: None}
RGB = {K: (0, 0, 0), W: (255, 255, 255), G: (32, 192, 0), B: (0, 128, 255), C: (32, 176, 176),
       R: (250, 16, 0)}

# --- screen geometry (src/main.s uses the same numbers) -----------------------------------------
HUD_END = 20        # rows 0-19: the score line and the air line
SKY0, SKY_END = 20, 36
SURF0 = 36          # rows 36-37: the waves
SEA0, SEA_END = 38, 176
FLOOR0 = 176


def row_addr(y):
    return (y & 7) << 10 | (y >> 3 & 7) << 7 | (y >> 6) * 40


class Page:
    def __init__(self):
        self.b = bytearray(0x2000)

    def pix(self, x, y, on):
        a = row_addr(y) + x // 7
        if on:
            self.b[a] |= 1 << (x % 7)
        else:
            self.b[a] &= ~(1 << (x % 7)) & 0xFF

    def pal(self, x, y, g):
        a = row_addr(y) + x // 7
        if g:
            self.b[a] |= 0x80
        else:
            self.b[a] &= 0x7F

    def pair(self, xp, y, c):
        """Color c at pair xp, row y (the palette of the left pixel's byte set when c needs it)."""
        if not (0 <= xp < 140 and 0 <= y < 192):
            return
        x = 2 * xp
        self.pix(x, y, c in (W, G, C))
        self.pix(x + 1, y, c in (W, B, R))
        if GROUP[c] is not None:
            self.pal(x, y, GROUP[c])

    def render(self):
        img = Image.new('RGB', (280, 192))
        px = img.load()
        for y in range(192):
            row = self.b[row_addr(y):row_addr(y) + 40]
            for x in range(0, 280, 2):
                left = row[x // 7] >> (x % 7) & 1
                right = row[(x + 1) // 7] >> ((x + 1) % 7) & 1
                hb = row[x // 7] >> 7
                c = [[K, R if hb else B], [C if hb else G, W]][left][right]
                px[x, y] = px[x + 1, y] = RGB[c]
        return img.resize((840, 576), Image.NEAREST)


# --- the font: 5 x 7, this file's own -------------------------------------------------------------
FONT_SRC = {
    'A': '.###.#...##...#######...##...##...#', 'B': '####.#...#####.#...##...##...#####.',
    'C': '.####.#...#....#....#....#.....####', 'D': '####.#...##...##...##...##...#####.',
    'E': '######....####.#....#....#....#####', 'F': '######....####.#....#....#....#....',
    'G': '.#####....#....#.####...##...#.###.', 'H': '#...##...#######...##...##...##...#',
    'I': '#####..#....#....#....#....#..#####', 'J': '....#....#....#....#....##...#.###.',
    'K': '#...##..#.###..#.#..#..#.#...##...#', 'L': '#....#....#....#....#....#....#####',
    'M': '#...###.###.#.##...##...##...##...#', 'N': '#...###..##.#.##..###...##...##...#',
    'O': '.###.#...##...##...##...##...#.###.', 'P': '####.#...##...#####.#....#....#....',
    'Q': '.###.#...##...##...##.#.##..#..##.#', 'R': '####.#...##...#####.#.#..#..#.#...#',
    'S': '.#####.....#.....###.....#....#####.', 'T': '#####..#....#....#....#....#....#..',
    'U': '#...##...##...##...##...##...#.###.', 'V': '#...##...##...##...#.#.#..#.#...#..',
    'W': '#...##...##...##.#.##.#.##.#.#.#.#.', 'X': '#...#.#.#..#.#...#...#.#..#.#.#...#',
    'Y': '#...##...#.#.#...#....#....#....#..', 'Z': '#####....#...#...#...#...#....#####',
    '0': '.###.#..###.#.###..##...##...#.###.', '1': '..#...##....#....#....#....#...###.',
    '2': '.###.#...#....#..##..#...#....#####', '3': '####.....#....#.###.....#....#####.',
    '4': '#...##...##...######....#....#....#', '5': '######....####.....#....#....#####.',
    '6': '.###.#....#....####.#...##...#.###.', '7': '#####....#...#...#...#....#....#...',
    '8': '.###.#...##...#.###.#...##...#.###.', '9': '.###.#...##...#.####....#....#.###.',
    ' ': '.' * 35, ':': '.......#....#.........#....#.......', '.': '.' * 30 + '..#..',
    '-': '...............###...............', ',': '.' * 25 + '..#....#..',
    '!': '..#....#....#....#....#.........#..', '?': '.###.#...#...#...#....#.........#..',
}
for k, v in FONT_SRC.items():
    FONT_SRC[k] = (v + '.' * 35)[:35]
CHARS = ' 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ:.-,!?'


def glyph(ch):
    s = FONT_SRC[ch]
    return [s[r * 5:r * 5 + 5] for r in range(7)]


def text(page, xp, y, s, color=W, scale=1, cell=6):
    """Text at pair xp, row y: each font dot scale x scale pairs/rows; cell pairs per char."""
    for i, ch in enumerate(s):
        g = glyph(ch)
        for r in range(7):
            for k in range(5):
                if g[r][k] == '#':
                    for dy in range(scale):
                        for dx in range(scale):
                            page.pair(xp + i * cell * scale // 1 + k * scale + dx, y + r * scale + dy, color)


def glyph_bytes(ch, odd):
    """The 5x7 glyph in a 14-pixel cell at a byte boundary: 7 rows x 2 bytes, white. In a cell
    starting at an odd byte (odd pixel) the glyph starts one pixel in (pairs at even pixels)."""
    out = []
    o = 1 if odd else 0
    for row in glyph(ch):
        v = 0
        for k in range(5):
            if row[k] == '#':
                v |= 3 << (o + 2 * k)
        out += [v & 0x7F, v >> 7 & 0x7F]
    return out


# --- the sprites: pair art, this file's own ('.' transparent) ------------------------------------
SPRITES = {
    'DIVER': [
        '..WWWW..',
        '.WWBBWW.',
        '.WBBBBW.',
        '.WWBBWW.',
        '..WWWW..',
        '...GG...',
        '.GGGGGG.',
        'G.GGGG.G',
        'G.GGGG.G',
        '..GGGG..',
        '..G..G..',
        '..G..G..',
        '.GG..GG.',
        'WW....WW',
    ],
    'CARRY': [
        '..WWWW..',
        '.WWBBWW.',
        '.WBBBBW.',
        '.WWBBWW.',
        '..WWWW..',
        '...GG...',
        '.GGGGGG.',
        'GWWWWWWG',
        'GWWBBWWG',
        '.WWWWWW.',
        '..G..G..',
        '..G..G..',
        '.GG..GG.',
        'WW....WW',
    ],
    'BOAT': [
        '.........W........',
        '.........W........',
        '.......WWWWW......',
        '.......WBWBW......',
        'GGGGGGGGGGGGGGGGGG',
        'WGGGGGGGGGGGGGGGGW',
        '.WGGGGGGGGGGGGGGW.',
        '..WWWWWWWWWWWWWW..',
    ],
    'JELLY1': [
        '..CCC..',
        '.CWWWC.',
        'CWWWWWC',
        'CCCCCCC',
        '.R.R.R.',
        '.R.R.R.',
        'R..R..R',
        'R.R.R.R',
        '.R...R.',
    ],
    'JELLY2': [
        '..CCC..',
        '.CWWWC.',
        'CWWWWWC',
        'CCCCCCC',
        '.R.R.R.',
        'R..R..R',
        '.R.R.R.',
        '.R...R.',
        'R.....R',
    ],
    'EELR1': [
        '..GGG.......GGGG.',
        '.GG.GG.....GG..GW',
        'GG...GGG.GGG...GG',
        '.......GGG.......',
    ],
    'EELR2': [
        '.......GGG.......',
        'GG...GGG.GGG..GGW',
        '.GG.GG.....GGGGG.',
        '..GGG............',
    ],
    'CHEST': [
        '.RRRR.',
        'RWWWWR',
        'RRWWRR',
        'RRRRRR',
        'RWRRWR',
        'RRRRRR',
    ],
}
SPRITES['EELL1'] = [r[::-1] for r in SPRITES['EELR1']]
SPRITES['EELL2'] = [r[::-1] for r in SPRITES['EELR2']]
ORDER = ['DIVER', 'CARRY', 'BOAT', 'JELLY1', 'JELLY2', 'EELR1', 'EELR2', 'EELL1', 'EELL2', 'CHEST']


def shifted(art, s):
    """The art at pixel offset s (0-6, even absolute pixels: offset s of a byte-aligned strip):
    data bytes and AND masks, rows x w (w: the same for all shifts)."""
    wp = len(art[0])
    w = (6 + 2 * wp + 6) // 7
    data, nmask = [], []
    for row in art:
        bits = [0] * (7 * w)
        opaque = [0] * (7 * w)
        grp = [[0, 0] for _ in range(w)]
        for k, c in enumerate(row):
            if c == '.':
                continue
            x = s + 2 * k
            opaque[x] = opaque[x + 1] = 1
            bits[x] = 1 if c in (W, G, C) else 0
            bits[x + 1] = 1 if c in (W, B, R) else 0
            if GROUP[c] is not None:
                grp[x // 7][GROUP[c]] += 1
        for b in range(w):
            v = sum(bits[b * 7 + i] << i for i in range(7))
            m = sum(opaque[b * 7 + i] << i for i in range(7))
            if grp[b][1] > grp[b][0]:
                v |= 0x80
            if m:
                m |= 0x80               # the sprite sets this byte's palette
            data.append(v)
            nmask.append(~m & 0xFF)
    return w, data, nmask


# --- the scene: this game's own seascape ----------------------------------------------------------

def scene(title=False):
    p = Page()
    # sky: darker blue rows at the top (blue and black rows), then blue; a pale moon
    for y in range(SKY0, SKY_END):
        for xp in range(140):
            if y < 26:
                p.pair(xp, y, B if (y % 2 == 0) else K)
            else:
                p.pair(xp, y, B)
    for y in range(20, 26):         # the moon, in the top sky rows (no sprite goes there)
        half = [2, 3, 4, 4, 3, 2][y - 20]
        for xp in range(118 - half, 118 + half):
            p.pair(xp, y, W)
    # waves: white and blue pairs, then blue
    for xp in range(140):
        p.pair(xp, SURF0, W if xp % 4 < 2 else B)
        p.pair(xp, SURF0 + 1, B)
    # the sea is black (rows 38-175)
    # the sea floor: green sand, green and black dither, rocks, seaweed
    for y in range(FLOOR0, 192):
        for xp in range(140):
            if y < 178:
                c = G
            elif y < 186:
                c = G if (xp + y) % 2 == 0 else K
            else:
                c = B if (xp + y) % 2 == 0 else K
            p.pair(xp, y, c)
    for base in (9, 37, 71, 96, 127):       # rocks: white-ish humps in the floor
        for y in range(FLOOR0, FLOOR0 + 4):
            for xp in range(base - 4 + (y - FLOOR0), base + 4 - (y - FLOOR0)):
                p.pair(xp, y, W if (xp + y) % 3 else G)
    if title:
        text(p, (140 - 48) // 2, 42, 'DEEP', W, 2, 6)
        text(p, (140 - 84) // 2, 59, 'SALVAGE', W, 2, 6)
        lines = ['SWIM DOWN TO A CHEST,', 'BRING IT UP TO THE', 'BOAT. JELLYFISH AND',
                 'EELS STING. ANYTHING', 'ON YOUR AIR HOSE', 'PINCHES IT.', '',
                 'ARROWS: SWIM', 'SPACE: START']
        for i, s in enumerate(lines):
            text(p, (140 - 6 * len(s)) // 2, 79 + 10 * i - (4 if i > 6 else 0), s, W if i < 6 else G)
    return p


def bg_patterns(p):
    pats = []
    for y in range(192):
        a = row_addr(y)
        pats.append(bytes(p.b[a:a + 4]))
    for y in list(range(26, SURF0)) + list(range(SEA0, SEA_END)):   # where sprites go
        a = row_addr(y)
        row = p.b[a:a + 40]
        assert all(row[c] == row[c & 3] for c in range(40)), 'row %d does not repeat' % y
    return pats


def main():
    os.makedirs(os.path.join(ROOT, 'build'), exist_ok=True)
    sc = scene()
    ti = scene(title=True)
    open(os.path.join(ROOT, 'build', 'scene.lz'), 'wb').write(lz.compress(bytes(sc.b)))
    open(os.path.join(ROOT, 'build', 'title.lz'), 'wb').write(lz.compress(bytes(ti.b)))
    sc.render().save(os.path.join(ROOT, 'build', 'scene.png'))
    ti.render().save(os.path.join(ROOT, 'build', 'title.png'))
    pats = bg_patterns(sc)

    L = ['; generated by tools/mkgfx.py']
    w = L.append

    def table(name, vals):
        w('%s:' % name)
        for i in range(0, len(vals), 16):
            w('        .byte   ' + ', '.join('$%02X' % (v & 0xFF) for v in vals[i:i + 16]))
    table('LineLo', [(0x2000 + row_addr(y)) & 0xFF for y in range(192)])
    table('LineHi', [(0x2000 + row_addr(y)) >> 8 for y in range(192)])
    for k in range(4):
        table('BgP%d' % k, [p[k] for p in pats])
    table('PCol', [(2 * xp) // 7 for xp in range(140)])
    table('PSh', [(2 * xp) % 7 for xp in range(140)])
    m1, m2 = [], []
    for xp in range(140):
        s = (2 * xp) % 7
        m1.append((3 << s) & 0x7F)
        m2.append(1 if s == 6 else 0)
    table('PM1', m1)
    table('PM2', m2)
    # sprites: per frame f, per shift s: data then AND masks (rows x w)
    w('NUM_SPR = %d' % len(ORDER))
    for i, name in enumerate(ORDER):
        w('SPR_%s = %d' % (name, i))
    widths, heights, pw = [], [], []
    blocks = []
    for name in ORDER:
        art = SPRITES[name]
        assert all(len(r) == len(art[0]) for r in art), name
        for s in range(7):
            ww, data, nmask = shifted(art, s)
            blocks.append(('Spr_%s_%d' % (name, s), data + nmask))
        widths.append(ww)
        heights.append(len(art))
        pw.append(len(art[0]))
    for name, wd, h, wpp in zip(ORDER, widths, heights, pw):
        w('%s_W = %d' % (name, wpp))
        w('%s_H = %d' % (name, h))
        w('%s_XMAX = %d' % (name, min((7 * (40 - wd) + 6) // 2, 140 - wpp)))
    for alias, name in (('JELLY', 'JELLY1'), ('EEL', 'EELR1')):
        for k in ('W', 'H', 'XMAX'):
            w('%s_%s = %s_%s' % (alias, k, name, k))
    table('SprW', widths)
    table('SprH', heights)
    table('SprPairs', pw)
    table('SprSize', [wd * h for wd, h in zip(widths, heights)])
    w('SprLo:')
    for name, _ in blocks:
        w('        .byte   <%s' % name)
    w('SprHi:')
    for name, _ in blocks:
        w('        .byte   >%s' % name)
    for name, data in blocks:
        table(name, data)
    # the font: glyphs for even and odd byte columns, 14 bytes each (7 rows x 2)
    cmap = [0] * 64
    for i, ch in enumerate(CHARS):
        cmap[ord(ch) - 32] = i
    table('CharMap', cmap)
    for par, nm in ((0, 'GlyE'), (1, 'GlyO')):
        w('%sLo:' % nm)
        for i in range(len(CHARS)):
            w('        .byte   <(%s + %d)' % (nm, 14 * i))
        w('%sHi:' % nm)
        for i in range(len(CHARS)):
            w('        .byte   >(%s + %d)' % (nm, 14 * i))
        table(nm, [b for ch in CHARS for b in glyph_bytes(ch, par)])
    open(os.path.join(ROOT, 'src', 'gfx.inc'), 'w').write('\n'.join(L) + '\n')

    # sprite preview sheet
    sh = Page()
    xp, yp = 4, 40
    for name in ORDER:
        art = SPRITES[name]
        if xp + len(art[0]) > 136:
            xp, yp = 4, yp + 24
        for r, row in enumerate(art):
            for k, c in enumerate(row):
                if c != '.':
                    sh.pair(xp + k, yp + r, c)
        xp += len(art[0]) + 4
    sh.render().save(os.path.join(ROOT, 'build', 'sprites.png'))
    print('gfx: %d sprites, %d chars; scene %d bytes packed, title %d'
          % (len(ORDER), len(CHARS), len(lz.compress(bytes(sc.b))), len(lz.compress(bytes(ti.b)))))


if __name__ == '__main__':
    main()
