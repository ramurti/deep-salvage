#!/usr/bin/env python3
"""Frames per second in each place (py65 cycles; 1.0227 MHz; every frame, playing or not, except
the tunes, which are skipped), the diver held at the bottom (the
longest hose), the place's second level, second loop (the most jellyfish). Also the pearl bonus
left alone until TIME UP.

Usage: .venv/bin/python3 tools/perfplace.py
"""
import os
import sys

from py65.devices.mpu6502 import MPU

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')


def labels():
    lab = {}
    for line in open(os.path.join(ROOT, 'build', 'salvage.lbl')):
        _, addr, name = line.split()
        lab[name.lstrip('.')] = int(addr, 16)
    return lab


def run(round_, frames=200):
    lab = labels()
    tunes = {lab[k] for k in lab if k.startswith('Tune')}
    mem = bytearray(0x10000)
    prog = open(os.path.join(ROOT, 'build', 'salvage.bin'), 'rb').read()
    mem[0x4000:0x4000 + len(prog)] = prog
    m = MPU(memory=mem, pc=0x4000)
    f = 0
    started = False
    c0 = None
    msgs = []
    states = {}
    while f < frames:
        pc = m.pc
        if pc == lab['ReadKeys']:
            k = 0x02 if started else 0
            mem[0x03] = k
            m.a = k
            ret = mem[0x100 + ((m.sp + 1) & 0xFF)] | mem[0x100 + ((m.sp + 2) & 0xFF)] << 8
            m.sp = (m.sp + 2) & 0xFF
            m.pc = ret + 1
            continue
        if pc in (lab['PlayTune'], lab['PlayTuneKey']) and (m.a | m.x << 8) in tunes:
            ret = mem[0x100 + ((m.sp + 1) & 0xFF)] | mem[0x100 + ((m.sp + 2) & 0xFF)] << 8
            m.sp = (m.sp + 2) & 0xFF
            m.pc = ret + 1
            m.p = (m.p | 1) if not started else (m.p & ~1)
            continue
        if pc == lab['Main']:
            if not started:
                started = True
                mem[0x4C] = round_ - 1          # the round before; CLEAR ends: NewRound
                mem[0x00], mem[0x01] = 3, 1
                mem[0x49] = 2                   # (no level counted)
            else:
                mem[0x0B] = 3
                if c0 is None:                  # every frame counts (READY and DYING draw too)
                    c0, f0 = m.processorCycles, f
                f += 1
                states[mem[0x00]] = states.get(mem[0x00], 0) + 1
                if mem[0x1D] and mem[0x1D] not in msgs:
                    msgs.append(mem[0x1D])
        m.step()
    run.states = states
    return 1022727 * (f - f0) / (m.processorCycles - c0), mem[0x48], msgs, mem[0x0D:0x10].hex()


def main():
    names = ['REEF', 'WRECK', 'KELP', 'VENTS', 'NIGHT', 'SHARK']
    for i, r in enumerate((19, 22, 25, 28, 31, 34)):
        fps, place, _, _ = run(r)
        print('%-6s (place %d): %.1f frames/s  (frames by state: %s)' % (names[i], place, fps, run.states))
    fps, place, msgs, score = run(20, 640)
    print('BONUS alone: %.1f frames/s; messages %s (4 = TIME UP); score %s' % (fps, msgs, score))


if __name__ == '__main__':
    main()
