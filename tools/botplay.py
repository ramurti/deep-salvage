#!/usr/bin/env python3
"""A bot that plays Deep Salvage with the keys only (no teleporting), to check that every place can
be cleared: the game's own logic in py65 (the drawing, the pacing and the sounds skipped: they don't
change the game), the bot choosing each tick the arrows that bring the diver toward its goal
without stepping next to a jellyfish, the eel or the shark, and going up for air in time.

Its goals: the nearest chest (in the wreck: through the gap in the deck), the surface when
carrying or short of air; in the pearl bonus the oyster that opens next. At night it knows where
the chests are (a player searches with the lamp).

Reports per round: ticks, deaths and why (stung / air), pinched ticks, cleared or stuck.

Usage: .venv/bin/python3 tools/botplay.py [rounds] [max ticks per round]
"""
import os
import sys
from collections import Counter

from py65.devices.mpu6502 import MPU

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
PLACES = ['REEF', 'WRECK', 'KELP', 'VENTS', 'NIGHT', 'SHARK', 'BONUS']
UP, DOWN, LEFT, RIGHT = 1, 2, 4, 8
SEA_TOP, YMAX = 38, 162
GAP_X = 66                                  # the wreck's deck gap (pairs 62-78): the diver's x


def labels():
    lab = {}
    for line in open(os.path.join(ROOT, 'build', 'salvage.lbl')):
        _, addr, name = line.split()
        lab[name.lstrip('.')] = int(addr, 16)
    return lab


def inc(v):
    return v if v < 128 else v - 256


class Bot:
    def __init__(self, mem):
        self.m = mem
        self.refill = False                 # going up for air: until the bar is nearly full

    def enemies(self):
        m = self.m
        out = []
        for i in range(m[0x12]):                        # jellyfish: box and next move
            out.append((m[0x28 + i] + 1, m[0x2E + i], 5, 7, inc(m[0x3A + i]), inc(m[0x34 + i])))
        if m[0x13]:                                      # the eel
            sp = m[0x18] * (-1 if m[0x16] else 1)
            out.append((m[0x14] + 1, m[0x15], 15, 4, sp, 0))
        if m[0x4B] & 4:                                  # the shark
            out.append((m[0x4E] + 2, m[0x4F] + 2, 18, 5, 0, 0))
        return out

    def danger(self, x, y, vx=0, vy=0):
        """How close the diver (at x, y, moving vx, vy a tick) comes to the enemies' next places (0: clear)."""
        d = 0
        for (ex, ey, ew, eh, evx, evy) in self.enemies():
            for t in (1, 3, 6, 10):                      # where they will be, and the diver
                nx, ny = ex + evx * t // 2, ey + evy * t
                px = max(0, min(129, x + vx * (t - 1)))
                py = max(SEA_TOP, min(YMAX, y + vy * (t - 1)))
                mx, my = 2 + t // 3, 2 + t // 2
                if (px + 1 < nx + ew + mx and nx - mx < px + 7 and
                        py + 1 < ny + eh + my and ny - my < py + 13):
                    d += 12 - t
        return d

    def hot(self, x, y):
        """Hot water: over a vent, near the floor (the air goes fast)."""
        m = self.m
        n, s = m[0x57], m[0x58]
        for k in range(n):
            vx = VENTS[s + k]
            if y + 13 >= 160 and x < vx + 4 and vx - 3 < x + 8:
                return 1
        return 0

    def target(self):
        m = self.m
        dx, dy, carry, air = m[0x04], m[0x05], m[0x06], m[0x08]
        place, flags = m[0x48], m[0x4B]
        inside = place == 1 and dy > 118 and 38 < dx < 98
        if flags & 8:                                    # the bonus: the next oyster to open
            best = None
            for i in range(4):
                if m[0x20 + i]:
                    t = m[0x5D + i]
                    wait = 0 if t < 34 else 90 - t
                    dist = abs(m[0x24 + i] - dx) + wait
                    if best is None or dist < best[0]:
                        best = (dist, m[0x24 + i])
            return (best[1], YMAX) if best else (dx, SEA_TOP)
        need = (dy - SEA_TOP) // 8 + 14                  # air units to come up, and some to spare
        if air < need:
            self.refill = True
        if self.refill and air >= 50:
            self.refill = False
        if carry or self.refill:
            if inside:
                return (GAP_X, SEA_TOP) if abs(dx - GAP_X) <= 1 else (GAP_X, dy)
            return (self.column(dx, dy), SEA_TOP)
        best = None
        for i in range(4):
            if m[0x20 + i] == 1:
                cx = m[0x24 + i]
                d = abs(cx - dx) + abs(YMAX - dy) // 2
                if best is None or d < best[0]:
                    best = (d, cx)
        if not best:
            return (dx, SEA_TOP)
        cx = best[1]
        if place == 1 and 44 <= cx <= 94:                # a chest inside the wreck
            if not inside:
                if abs(dx - GAP_X) > 1:
                    return (GAP_X, min(dy, 108))         # over the gap first (above the deck)
                return (GAP_X, YMAX)
        return (cx, YMAX)

    def column(self, dx, dy):
        """The x to go up by: the nearest column clear of the enemies between the diver and the surface."""
        en = self.enemies()
        best = None
        for x in range(max(0, dx - 24), min(129, dx + 24) + 1, 3):
            block = 0
            for (ex, ey, ew, eh, evx, evy) in en:
                if ey < dy + 13 and x - 3 < ex + ew and ex < x + 10:
                    block += 1
            c = abs(x - dx) + 40 * block
            if best is None or c < best[0]:
                best = (c, x)
        return best[1]

    def keys(self):
        m = self.m
        dx, dy = m[0x04], m[0x05]
        tx, ty = self.target()
        best = None
        for vx, kx in ((-1, LEFT), (0, 0), (1, RIGHT)):
            for vy, ky in ((-2, UP), (0, 0), (2, DOWN)):
                x = max(0, min(129, dx + vx))
                y = max(SEA_TOP, min(YMAX, dy + vy))
                cost = abs(x - tx) * 2 + abs(y - ty) + 60 * self.danger(x, y, vx, vy)
                if not (m[0x4B] & 8) and not m[0x06]:
                    cost += 40 * self.hot(x, y)
                if best is None or cost < best[0]:
                    best = (cost, kx | ky)
        return best[1]


VENTS = []


def main():
    rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 18
    cap = int(sys.argv[2]) if len(sys.argv) > 2 else 5000
    lab = labels()
    skip = {lab[k] for k in ('Render', 'Pace', 'Tone', 'Noise', 'PlayNote', 'Splash', 'EelWarn',
                             'SndDie', 'CheatBeep')}
    tunes = {lab[k] for k in lab if k.startswith('Tune')}
    mem = bytearray(0x10000)
    prog = open(os.path.join(ROOT, 'build', 'salvage.bin'), 'rb').read()
    mem[0x4000:0x4000 + len(prog)] = prog
    VENTS.extend(mem[lab['VentX']:lab['VentX'] + 8])
    m = MPU(memory=mem, pc=0x4000)
    bot = Bot(mem)
    nk = 0
    started = False
    rnd = None
    ticks = deaths_sting = deaths_air = pinch = 0
    results = []
    last_state = None
    while True:
        pc = m.pc
        if pc in skip or (pc in (lab['PlayTune'], lab['PlayTuneKey']) and (m.a | m.x << 8) in tunes):
            ret = mem[0x100 + ((m.sp + 1) & 0xFF)] | mem[0x100 + ((m.sp + 2) & 0xFF)] << 8
            m.sp = (m.sp + 2) & 0xFF
            m.pc = ret + 1
            if pc in (lab['PlayTune'], lab['PlayTuneKey']):
                m.p = (m.p | 1) if not started else (m.p & ~1)
            continue
        if pc == lab['ReadKeys']:
            nk += 1
            k = 0
            if started and mem[0x00] == 1:
                k = bot.keys()
            mem[0x03] = k
            m.a = k
            ret = mem[0x100 + ((m.sp + 1) & 0xFF)] | mem[0x100 + ((m.sp + 2) & 0xFF)] << 8
            m.sp = (m.sp + 2) & 0xFF
            m.pc = ret + 1
            continue
        if pc == lab['Main']:
            started = True
            mem[0x0B] = 3                                # (divers kept: the deaths are counted)
            st, r = mem[0x00], mem[0x4C]
            if rnd is None:
                rnd = r
            if r != rnd:                                 # a round ended
                results.append((rnd, PLACES[place], ticks, deaths_sting, deaths_air, pinch, 'cleared'))
                print('round %2d %-5s level %2d: %5d ticks, stung %d, drowned %d, pinched %4d ticks'
                      % (rnd, PLACES[place], level, ticks, deaths_sting, deaths_air, pinch))
                rnd, ticks, deaths_sting, deaths_air, pinch = r, 0, 0, 0, 0
                if len(results) >= rounds:
                    break
            place, level = mem[0x48], mem[0x0C]
            if st == 1:
                ticks += 1
                pinch += mem[0x0A]
            if st == 2 and last_state != 2:
                if mem[0x08] == 0:
                    deaths_air += 1
                else:
                    deaths_sting += 1
            last_state = st
            if ticks > cap:
                results.append((rnd, PLACES[place], ticks, deaths_sting, deaths_air, pinch, 'STUCK'))
                print('round %2d %-5s: STUCK after %d ticks (diver %d,%d, chests %s, carry %d)'
                      % (rnd, PLACES[place], ticks, mem[4], mem[5], list(mem[0x20:0x24]), mem[6]))
                break
        m.step()
    print()
    by = Counter()
    for (r, p, t, ds, da, pi, res) in results:
        by[p] += 1
    tot_s = sum(x[3] for x in results)
    tot_a = sum(x[4] for x in results)
    print('%d rounds played; stung %d times, drowned %d times; stuck: %s' % (
        len(results), tot_s, tot_a, [x[1] for x in results if x[6] == 'STUCK'] or 'none'))


if __name__ == '__main__':
    main()
