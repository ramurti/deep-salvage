#!/usr/bin/env python3
"""Run the game in py65 (flat 64K memory, the program at $4000) with scripted keys and report the
cycles spent in each routine per frame (inclusive), to find what to speed up.

Keys: ReadKeys is replaced: SPACE to leave the title, then the script below (swim down, wander).

Usage: .venv/bin/python3 tools/profile.py [frames]
"""
import os
import sys
from collections import defaultdict

from py65.devices.mpu6502 import MPU

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
ROUTINES = ['Logic', 'Render', 'Pace', 'EraseAll', 'DrawHose', 'DrawSpr', 'Hud', 'Message',
            'Hose', 'MoveJellies', 'Pinch', 'EraseRect', 'PrintChar']


def labels():
    lab = {}
    for line in open(os.path.join(ROOT, 'build', 'salvage.lbl')):
        _, addr, name = line.split()
        lab[name.lstrip('.')] = int(addr, 16)
    return lab


def main():
    frames = int(sys.argv[1]) if len(sys.argv) > 1 else 300
    lab = labels()
    mem = bytearray(0x10000)
    prog = open(os.path.join(ROOT, 'build', 'salvage.bin'), 'rb').read()
    mem[0x4000:0x4000 + len(prog)] = prog
    m = MPU(memory=mem, pc=0x4000)
    entry = {lab[r]: r for r in ROUTINES}
    total = defaultdict(int)
    calls = defaultdict(int)
    stack = []
    f = 0
    rk = lab['ReadKeys']
    main_lab = lab['Main']
    while f < frames:
        if m.pc == rk:                      # the keys: SPACE, then down for a while, then wander
            nk = getattr(main, 'nk', 0)
            main.nk = nk + 1
            if f == 0:
                k = 0x10 if 20 <= nk < 40 else 0       # the title: released, then SPACE
            else:
                k = 0x02 if f < 120 else [0x04, 0x08, 0x01, 0x02][(f // 40) % 4]
            mem[0x03] = k
            m.a = k
            m.pc = mem[0x100 + m.sp + 1] | mem[0x100 + m.sp + 2] << 8
            m.pc = (m.pc + 1) & 0xFFFF
            m.sp = (m.sp + 2) & 0xFF
            continue
        if m.pc == main_lab:
            f += 1
        if m.pc in entry:
            stack.append((entry[m.pc], m.processorCycles, m.sp))
            calls[entry[m.pc]] += 1
        m.step()
        while stack and m.sp > stack[-1][2]:
            name, c0, _ = stack.pop()
            total[name] += m.processorCycles - c0
    print('per frame (inclusive cycles), %d frames, dy at the end %d:' % (frames, mem[0x05]))
    for r in ROUTINES:
        if calls[r]:
            print('  %-12s %7d  (%d calls/frame)' % (r, total[r] // frames, calls[r] // frames))
    t = (total['Logic'] + total['Render'] + total['Pace']) // frames
    print('  frame ~%d cycles: %.1f frames/s' % (t, 1022727 / t))


if __name__ == '__main__':
    main()
