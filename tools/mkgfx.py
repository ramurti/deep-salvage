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
    'S': '.#####....#.....###.....#....#####.', 'T': '#####..#....#....#....#....#....#..',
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


# a cleaner 5x7 font for the title screen's text (this file's own), drawn with tall dots (1 pair x
# 2 rows) so the letters read well on a TV; accents above (and the cedilla below) for Portuguese
READ_FONT = {
    'A': ['.###.', '#...#', '#...#', '#####', '#...#', '#...#', '#...#'],
    'B': ['####.', '#...#', '#...#', '####.', '#...#', '#...#', '####.'],
    'C': ['.###.', '#...#', '#....', '#....', '#....', '#...#', '.###.'],
    'D': ['####.', '#...#', '#...#', '#...#', '#...#', '#...#', '####.'],
    'E': ['#####', '#....', '#....', '####.', '#....', '#....', '#####'],
    'F': ['#####', '#....', '#....', '####.', '#....', '#....', '#....'],
    'G': ['.###.', '#...#', '#....', '#.###', '#...#', '#...#', '.####'],
    'H': ['#...#', '#...#', '#...#', '#####', '#...#', '#...#', '#...#'],
    'I': ['.###.', '..#..', '..#..', '..#..', '..#..', '..#..', '.###.'],
    'J': ['..###', '...#.', '...#.', '...#.', '...#.', '#..#.', '.##..'],
    'K': ['#...#', '#..#.', '#.#..', '##...', '#.#..', '#..#.', '#...#'],
    'L': ['#....', '#....', '#....', '#....', '#....', '#....', '#####'],
    'M': ['#...#', '##.##', '#.#.#', '#.#.#', '#...#', '#...#', '#...#'],
    'N': ['#...#', '##..#', '#.#.#', '#..##', '#...#', '#...#', '#...#'],
    'O': ['.###.', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.'],
    'P': ['####.', '#...#', '#...#', '####.', '#....', '#....', '#....'],
    'Q': ['.###.', '#...#', '#...#', '#...#', '#.#.#', '#..#.', '.##.#'],
    'R': ['####.', '#...#', '#...#', '####.', '#.#..', '#..#.', '#...#'],
    'S': ['.####', '#....', '#....', '.###.', '....#', '....#', '####.'],
    'T': ['#####', '..#..', '..#..', '..#..', '..#..', '..#..', '..#..'],
    'U': ['#...#', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.'],
    'V': ['#...#', '#...#', '#...#', '#...#', '#...#', '.#.#.', '..#..'],
    'W': ['#...#', '#...#', '#...#', '#.#.#', '#.#.#', '#.#.#', '.#.#.'],
    'X': ['#...#', '#...#', '.#.#.', '..#..', '.#.#.', '#...#', '#...#'],
    'Y': ['#...#', '#...#', '.#.#.', '..#..', '..#..', '..#..', '..#..'],
    'Z': ['#####', '....#', '...#.', '..#..', '.#...', '#....', '#####'],
    ' ': ['.....'] * 7,
    ':': ['.....', '..#..', '..#..', '.....', '..#..', '..#..', '.....'],
    '.': ['.....'] * 5 + ['..#..', '..#..'],
    ',': ['.....'] * 5 + ['..#..', '.#...'],
    '!': ['..#..'] * 5 + ['.....', '..#..'],
    '-': ['.....'] * 3 + ['.###.'] + ['.....'] * 3,
}
ACCENTS = {'Á': ('A', 'acute'), 'É': ('E', 'acute'), 'Í': ('I', 'acute'), 'Ó': ('O', 'acute'),
           'Ú': ('U', 'acute'), 'Ã': ('A', 'tilde'), 'Õ': ('O', 'tilde'), 'Â': ('A', 'circ'),
           'Ê': ('E', 'circ'), 'Ô': ('O', 'circ'), 'Ç': ('C', 'cedilla')}
MARKS = {'acute': ['...#.', '..#..'], 'tilde': ['.#.#.', '#.#..'], 'circ': ['..#..', '.#.#.'],
         'cedilla': ['..#..', '.#...']}


def text_read(page, xp, y, s, color=W, cell=6):
    """Readable text at pair xp, row y: 7 tall dots (2 rows each: 14 rows), accents in the 3 rows
    above, the cedilla in the 2 rows below."""
    for i, ch in enumerate(s):
        base, mark = ACCENTS.get(ch, (ch, None))
        x0 = xp + i * cell
        for r, row in enumerate(READ_FONT[base]):
            for k, c in enumerate(row):
                if c == '#':
                    page.pair(x0 + k, y + 2 * r, color)
                    page.pair(x0 + k, y + 2 * r + 1, color)
        if mark:
            dots = MARKS[mark]
            ys = (y + 14, y + 15) if mark == 'cedilla' else (y - 3, y - 2)
            for r, row in enumerate(dots):
                for k, c in enumerate(row):
                    if c == '#':
                        page.pair(x0 + k, ys[r], color)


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
SPRITES.update({
    'SHARKR1': [
        '..........B...........',
        '.........BB...........',
        'B.......BBBBBBBBB.....',
        'BB...BBBBBBBBBBBBBBB..',
        '.BBBBBBBBBBBBBBBBBWBB.',
        'BB..WWWWWWWWWWWWWWWWWB',
        'B.....WWWW.WWWWWWWWW..',
        '........W......W......',
    ],
    'SHARKR2': [
        '..........B...........',
        '.........BB...........',
        '........BBBBBBBBB.....',
        'B....BBBBBBBBBBBBBBB..',
        'BBBBBBBBBBBBBBBBBBWBB.',
        '.B..WWWWWWWWWWWWWWWWWB',
        'BB....WWWW.WWWWWWWWW..',
        '........W......W......',
    ],
    'OYSTERC': [
        '........',
        '........',
        '.WWWWWW.',
        'WBBBBBBW',
        'BWBWBWBW',
        '.WWWWWW.',
    ],
    'OYSTERO': [
        '.WWWWWW.',
        'WBBBBBBW',
        'W......W',
        'W..WW..W',
        'BWBWWBWB',
        '.WWWWWW.',
    ],
    'OYSTERE': [
        '.WWWWWW.',
        'WBBBBBBW',
        'W......W',
        'W......W',
        'BWBWBWBW',
        '.WWWWWW.',
    ],
    'BUBBLE': [
        '.W.',
        'W.W',
        '.W.',
    ],
})
SPRITES['SHARKL1'] = [r[::-1] for r in SPRITES['SHARKR1']]
SPRITES['SHARKL2'] = [r[::-1] for r in SPRITES['SHARKR2']]
SPRITES['EELL1'] = [r[::-1] for r in SPRITES['EELR1']]
SPRITES['EELL2'] = [r[::-1] for r in SPRITES['EELR2']]
ORDER = ['DIVER', 'CARRY', 'BOAT', 'JELLY1', 'JELLY2', 'EELR1', 'EELR2', 'EELL1', 'EELL2', 'CHEST',
         'SHARKR1', 'SHARKR2', 'SHARKL1', 'SHARKL2', 'OYSTERC', 'OYSTERO', 'OYSTERE', 'BUBBLE']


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

# --- the places (phases): this game's own seascapes and their geometry ---------------------------
# Each place: a scene (sky, waves, black sea, floor, decor) and its rules' geometry, in pairs/rows:
#   chests  4 x (x, y, jitter mask: x + (random & mask))
#   solids  rectangles the diver can't enter and the hose can't touch (the wreck)
#   zones   slow rectangles (kelp: the diver swims at half speed, jellyfish turn away)
#   vents   x of the vents' centers (updraft above, hot just above the floor)
#   flags   1 eel, 2 night (chests seen only near), 4 shark, 8 bonus (oysters, no enemies)
#   jelly   jellyfish at the place's first level
PLACES = [
    dict(name='CORAL REEF', sky='sunset', floor='green', flags=1, jelly=2,
         chests=[(8, 170, 15), (40, 170, 15), (74, 170, 15), (106, 170, 15)]),
    dict(name='THE SHIPWRECK', sky='dusk', floor='sand', flags=1, jelly=2,
         chests=[(8, 170, 7), (50, 170, 0), (86, 170, 0), (120, 170, 3)],
         solids=[(40, 124, 5, 52), (96, 124, 5, 52), (40, 118, 22, 6), (79, 118, 22, 6)]),
    dict(name='KELP FOREST', sky='day', floor='green', flags=1, jelly=3,
         chests=[(17, 170, 0), (34, 170, 7), (68, 170, 7), (89, 170, 0)],
         zones=[(14, 64, 12, 112), (50, 72, 12, 104), (86, 60, 12, 116), (118, 76, 12, 100)]),
    dict(name='VOLCANIC VENTS', sky='fire', floor='dark', flags=1, jelly=2,
         chests=[(6, 170, 7), (44, 170, 7), (86, 170, 7), (122, 170, 1)],
         vents=[28, 70, 112]),
    dict(name='NIGHT DIVE', sky='night', floor='dark', flags=1 | 2, jelly=3,
         chests=[(8, 170, 15), (40, 170, 15), (74, 170, 15), (106, 170, 15)]),
    dict(name='SHARK WATERS', sky='storm', floor='rock', flags=4, jelly=1,
         chests=[(8, 170, 15), (40, 170, 15), (74, 170, 15), (106, 170, 15)]),
    dict(name='PEARL BONUS', sky='bright', floor='sand', flags=8, jelly=0,
         chests=[(14, 169, 0), (46, 169, 0), (78, 169, 0), (110, 169, 0)]),
]


def sky(p, style):
    for y in range(SKY0, SKY_END):
        for xp in range(140):
            top = y < 28                    # rows 28-35 (the boat's) stay plain
            if style == 'sunset':
                c = (B if y % 2 == 0 else K) if y < 28 else B
            elif style == 'dusk':
                c = (R if y % 2 == 0 else K) if top else B
            elif style == 'day':
                c = B
            elif style == 'fire':
                c = (R if (xp + y) % 2 == 0 else K) if top else B
            elif style == 'night':
                c = K
            elif style == 'storm':
                c = (B if (xp + y) % 2 == 0 else K) if top else B
            else:                           # bright
                c = (W if (xp + y) % 2 == 0 else B) if top else B
            p.pair(xp, y, c)
    if style == 'sunset':                   # the sun, low: gold from green and red rows (on the
        for y in range(20, 28):             # sky's blue rows green, on its black rows red: one
            half = [3, 4, 5, 5, 5, 5, 4, 3][y - 20]     # palette per byte, no clash); a TV blends
            for xp in range(116 - half, 116 + half):     # them into yellow-orange
                p.pair(xp, y, G if y % 2 == 0 else R)
    if style == 'day':                      # clouds
        for cx, cy in ((20, 22), (70, 21), (112, 23)):
            for dy, half in enumerate([3, 6, 7, 5]):
                for xp in range(cx - half, cx + half):
                    p.pair(xp, cy + dy, W)
    if style == 'night':                    # stars and a crescent moon
        import random
        r = random.Random(7)
        for _ in range(40):
            p.pair(r.randrange(140), r.randrange(20, 36), W)
        for y in range(20, 28):
            for xp in range(26, 34):
                d1 = (xp - 30) ** 2 + ((y - 24) * 0.9) ** 2
                d2 = (xp - 32) ** 2 + ((y - 23) * 0.9) ** 2
                if d1 < 14 and d2 >= 12:
                    p.pair(xp, y, W)
    # the waves
    for xp in range(140):
        if style == 'night':
            p.pair(xp, SURF0, B if xp % 4 < 2 else K)
            p.pair(xp, SURF0 + 1, K)
        else:
            p.pair(xp, SURF0, W if xp % 4 < 2 else B)
            p.pair(xp, SURF0 + 1, B)


def floor(p, style):
    for y in range(FLOOR0, 192):
        for xp in range(140):
            ch = (xp + y) % 2 == 0
            if style == 'green':
                c = G if y < 178 else (G if ch else K) if y < 186 else (B if ch else K)
            elif style == 'sand':
                c = W if y < 178 else (W if ch else G) if y < 184 else (G if ch else K)
            elif style == 'dark':
                c = B if y < 178 else (B if ch else K)
            else:                           # rock
                c = W if y < 177 else (W if ch else B) if y < 182 else (B if ch else K)
            p.pair(xp, y, c)
    if style in ('green', 'rock'):          # rocks: humps in the floor
        for base in (9, 37, 71, 96, 127):
            for y in range(FLOOR0, FLOOR0 + 4):
                for xp in range(base - 4 + (y - FLOOR0), base + 4 - (y - FLOOR0)):
                    p.pair(xp, y, W if (xp + y) % 3 else (G if style == 'green' else B))


def decor(p, i, pl):
    if i == 0:                              # the reef: red coral fans between the chests
        for cx in (2, 30, 63, 96, 130):
            for y in range(164, 176):
                k = 176 - y
                for xp in (cx, cx + (k // 3) % 2 * 2 - 1 + (k > 6), cx + 2 - (k > 8)):
                    if 0 <= xp < 140 and (xp + y) % 2 == 0:
                        p.pair(xp, y, R)
    if i == 1:                              # the wreck: hull walls and deck (blue, white rim), mast
        for (x, y, w, h) in pl['solids']:
            for yy in range(y, y + h):
                for xp in range(x, x + w):
                    edge = yy == y or xp in (x, x + w - 1)
                    p.pair(xp, yy, W if edge else B)
        for (px, py) in ((42, 140), (42, 156), (98, 140), (98, 156)):   # portholes
            for dy in range(3):
                p.pair(px, py + dy, K)
        for yy in range(84, 118):           # the broken mast, leaning
            xp = 54 + (118 - yy) // 6
            p.pair(xp, yy, W)
            p.pair(xp + 1, yy, B)
        for xp in range(50, 62):            # a torn sail rag
            for yy in range(88, 88 + (xp - 50) // 3):
                p.pair(xp + 3, yy, W if (xp + yy) % 3 else K)
    if i == 2:                              # kelp: wavy stalks with leaves, in the zones
        for (x, y, w, h) in pl['zones']:
            for stalk in range(3):
                sx = x + 2 + stalk * 4
                for yy in range(y + stalk * 3, y + h):
                    k = (yy // 6 + stalk) % 4
                    xp = sx + (0, 1, 1, 0)[k]
                    p.pair(xp, yy, G)
                    if yy % 9 == stalk * 2:
                        p.pair(xp + 1, yy, G)
                        p.pair(xp - 1, yy + 1, B)
    if i == 3:                              # vents: cones with red cracks
        for vx in pl['vents']:
            for y in range(168, 176):
                half = (y - 166) // 2 + 1
                for xp in range(vx - half, vx + half + 1):
                    p.pair(xp, y, R if xp == vx or (xp + y) % 4 == 0 else C)
            for y in range(176, 192):
                for k in range(-2, 3):
                    if (y + k) % 3 == 0:
                        p.pair(vx + k + (y % 2), y, R)
    if i == 5:                              # shark waters: bones of old wrecks on the rock
        for bx in (20, 88):
            for xp in range(bx, bx + 16):
                p.pair(xp, 174, W)
            for k in range(0, 16, 3):
                p.pair(bx + k, 172, W)
                p.pair(bx + k, 173, W)


def make_scene(i, title=False):
    pl = PLACES[i]
    p = Page()
    sky(p, pl['sky'])
    floor(p, pl['floor'])
    if not title:                           # (the title: no coral under the text)
        decor(p, i, pl)
    if title:
        text(p, (140 - 48) // 2, 42, 'DEEP', W, 2, 6)          # the title: the stylish letters
        text(p, (140 - 84) // 2, 59, 'SALVAGE', W, 2, 6)
        lines = [('MERGULHE, PEGUE OS BAÚS', W), ('E LEVE-OS AO BARCO.', W),
                 ('CUIDADO COM A MANGUEIRA', W), ('SETAS: NADAR', G), ('ESPAÇO: COMEÇAR', G)]
        for k, (line, col) in enumerate(lines):
            assert len(line) * 6 - 1 <= 140, line
            text_read(p, (140 - (6 * len(line) - 1)) // 2, 80 + 19 * k, line, col)
    return p


def bg_patterns(p):
    pats = []
    for y in range(192):
        a = row_addr(y)
        pats.append(bytes(p.b[a:a + 4]))
    return pats


def write_places(scenes):
    """src/places.inc: the places' tables (RODATA) and their packed scenes: as many as fit in the
    HIGH segment (run at $C200-$DFFF), the rest in RODATA."""
    L = ['; generated by tools/mkgfx.py: the places']
    w = L.append

    def table(name, vals):
        w('%s:' % name)
        for i in range(0, len(vals), 16):
            w('        .byte   ' + ', '.join('$%02X' % (v & 0xFF) for v in vals[i:i + 16]))
    n = len(PLACES)
    w('NUM_PLACES = %d' % n)
    w('PL_BONUS = %d' % (n - 1))
    table('PhFlags', [pl['flags'] for pl in PLACES])
    table('PhJelly', [pl['jelly'] for pl in PLACES])
    table('PhChestX', [c[0] for pl in PLACES for c in pl['chests']])
    table('PhChestY', [c[1] for pl in PLACES for c in pl['chests']])
    table('PhChestJ', [c[2] for pl in PLACES for c in pl['chests']])
    for key, names in (('solids', 'Sol'), ('zones', 'Zone')):
        start, cnt, rx, ry, rw, rh = [], [], [], [], [], []
        for pl in PLACES:
            rects = pl.get(key, [])
            start.append(len(rx))
            cnt.append(len(rects))
            for (x, y, wd, h) in rects:
                rx.append(x)
                ry.append(y)
                rw.append(wd)
                rh.append(h)
        table('Ph%sS' % names, start)
        table('Ph%sN' % names, cnt)
        for nm, vals in (('X', rx), ('Y', ry), ('W', rw), ('H', rh)):
            table('%s%s' % (names, nm), vals or [0])
    vs, vn, vx = [], [], []
    for pl in PLACES:
        vs.append(len(vx))
        vn.append(len(pl.get('vents', [])))
        vx += pl.get('vents', [])
    table('PhVentS', vs)
    table('PhVentN', vn)
    table('VentX', vx or [0])
    w('PhNameLo:')
    for i in range(n):
        w('        .byte   <PhName%d' % i)
    w('PhNameHi:')
    for i in range(n):
        w('        .byte   >PhName%d' % i)
    table('PhNameCol', [20 - len(pl['name']) for pl in PLACES])
    for i, pl in enumerate(PLACES):
        w('PhName%d: .asciiz "%s"' % (i, pl['name']))
    # the scenes: HIGH while they fit (7.5K), then RODATA
    room = 0x1E00 - 0x100
    lo, hi = [], []
    for i, z in enumerate(scenes):
        if len(z) <= room:
            hi.append(i)
            room -= len(z)
        else:
            lo.append(i)
    w('        .segment "HIGH"')
    for i in hi:
        w('Scene%d: .incbin "build/scene%d.lz"' % (i, i))
    w('        .segment "RODATA"')
    for i in lo:
        w('Scene%d: .incbin "build/scene%d.lz"' % (i, i))
    w('PhSceneLo:')
    for i in range(n):
        w('        .byte   <Scene%d' % i)
    w('PhSceneHi:')
    for i in range(n):
        w('        .byte   >Scene%d' % i)
    open(os.path.join(ROOT, 'src', 'places.inc'), 'w').write('\n'.join(L) + '\n')
    print('places: scenes %s bytes; in HIGH: %s' % ([len(z) for z in scenes], hi))


def main():
    os.makedirs(os.path.join(ROOT, 'build'), exist_ok=True)
    scenes = []
    for i, pl in enumerate(PLACES):
        sc = make_scene(i)
        z = lz.compress(bytes(sc.b))
        scenes.append(z)
        open(os.path.join(ROOT, 'build', 'scene%d.lz' % i), 'wb').write(z)
        sc.render().save(os.path.join(ROOT, 'build', 'scene%d.png' % i))
    ti = make_scene(0, title=True)
    open(os.path.join(ROOT, 'build', 'title.lz'), 'wb').write(lz.compress(bytes(ti.b)))
    ti.render().save(os.path.join(ROOT, 'build', 'title.png'))
    pats = bg_patterns(make_scene(0))
    write_places(scenes)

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
    for alias, name in (('JELLY', 'JELLY1'), ('EEL', 'EELR1'), ('SHARK', 'SHARKR1'),
                        ('OYSTER', 'OYSTERC')):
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
