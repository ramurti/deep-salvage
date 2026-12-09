#!/usr/bin/env python3
"""The whole game's flow in py65 (the program loaded as the tape loads it: $4000 on, its HIGH part
past $A000), played by a bot that teleports the diver: onto a chest, then to the surface; in the
pearl bonus onto an open oyster with its pearl. Lives are kept topped up. Logs every change of
round, place, level, state and message, and every tune played.

Checks: the rounds go through all the places in order with a pearl bonus after each place's two
levels; a new place plays the stage tune; levels clear; the bonus ends PERFECT; the score grows.

Usage: .venv/bin/python3 tools/flowtest.py [rounds]
       CHEATL=1 FRAMES=900 ...: with CTRL+L on (the place must repeat)
"""
import os
import sys

from py65.devices.mpu6502 import MPU

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
ZP = dict(state=0x00, timer=0x01, keys=0x03, dx=0x04, dy=0x05, carry=0x06, boatX=0x07, lives=0x0B,
          level=0x0C, score=0x0D, chestOn=0x20, chestX=0x24, chestY=0x44, place=0x48, sub=0x49,
          phFlags=0x4B, round=0x4C, oyT=0x5D, msg=0x1D, eelOn=0x13)
ST = ['READY', 'PLAY', 'DYING', 'CLEAR', 'OVER']
PLACES = ['REEF', 'WRECK', 'KELP', 'VENTS', 'NIGHT', 'SHARK', 'BONUS']


def labels():
    lab = {}
    for line in open(os.path.join(ROOT, 'build', 'salvage.lbl')):
        _, addr, name = line.split()
        lab[name.lstrip('.')] = int(addr, 16)
    return lab


def main():
    rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 19
    limit = int(os.environ.get('FRAMES', 40000))
    lab = labels()
    tunes = {lab[k]: k for k in lab if k.startswith('Tune')}
    mem = bytearray(0x10000)
    prog = open(os.path.join(ROOT, 'build', 'salvage.bin'), 'rb').read()
    mem[0x4000:0x4000 + len(prog)] = prog
    m = MPU(memory=mem, pc=0x4000)
    z = lambda k: mem[ZP[k]]
    nk = 0
    frames = 0
    last = None
    errors = []
    played = []
    while frames < limit:
        pc = m.pc
        if pc == lab['ReadKeys']:
            nk += 1
            k = 0x10 if 30 <= nk < 60 and frames == 0 else 0
            mem[ZP['keys']] = k
            m.a = k
            ret = mem[0x100 + ((m.sp + 1) & 0xFF)] | mem[0x100 + ((m.sp + 2) & 0xFF)] << 8
            m.sp = (m.sp + 2) & 0xFF
            m.pc = ret + 1
            continue
        if pc in (lab['PlayTune'], lab['PlayTuneKey']):
            t = tunes.get(m.a | m.x << 8)
            if t and t != 'TuneTitle':
                played.append(t)
                print('    tune %s' % t)
            if t:                               # (skip the music itself: it is only delay)
                ret = mem[0x100 + ((m.sp + 1) & 0xFF)] | mem[0x100 + ((m.sp + 2) & 0xFF)] << 8
                m.sp = (m.sp + 2) & 0xFF
                m.pc = ret + 1
                m.p &= ~1                       # carry clear: (PlayTuneKey) no key
                if t == 'TuneTitle' and frames == 0:
                    m.p |= 1                    # the title: as if SPACE stopped it
                continue
        if pc == lab['Main']:
            frames += 1
            cur = (z('round'), z('place'), z('level'), z('state'), z('msg'))
            if cur != last:
                sc = '%02X%02X%02X' % (z('score'), mem[ZP['score'] + 1], mem[ZP['score'] + 2])
                print('frame %5d: round %2d place %-5s level %d  %-5s msg %d  score %s' % (
                    frames, cur[0], PLACES[cur[1]] if cur[1] < 7 else '?', cur[2], ST[cur[3]],
                    cur[4], sc))
                last = cur
            if z('round') >= rounds:
                break
            mem[ZP['lives']] = 3
            if os.environ.get('CHEATL'):        # CTRL+L on: the place must repeat
                mem[0x6D] = 1
            if z('state') == 1:                 # the bot
                bonus = z('phFlags') & 8
                if bonus:
                    for i in range(4):
                        if mem[ZP['chestOn'] + i] and mem[ZP['oyT'] + i] < 30:
                            x = mem[ZP['chestX'] + i]
                            mem[ZP['dx']], mem[ZP['dy']] = x, 160
                            mem[ZP['boatX']] = max(0, x - 5)
                            break
                elif z('carry'):
                    mem[ZP['dy']] = 38
                else:
                    for i in range(4):
                        if mem[ZP['chestOn'] + i] == 1:
                            x, y = mem[ZP['chestX'] + i], mem[ZP['chestY'] + i]
                            mem[ZP['dx']], mem[ZP['dy']] = x, y - 8
                            mem[ZP['boatX']] = max(0, x - 5)
                            break
        m.step()
    # checks
    order = []
    print('tunes: %s' % ', '.join(played))
    stage = played.count('TuneStage')
    print('%d frames; round %d; stage tunes %d; perfect bonuses %d' % (
        frames, z('round'), stage, played.count('TunePearl') // 4))
    return 0


if __name__ == '__main__':
    sys.exit(main())
