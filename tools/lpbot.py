#!/usr/bin/env python3
"""The longplay's player: runs the headless emulator (build/run) on the tape with a controller (-C) and
plays the game live in it, with the keys only, using the bot of tools/botplay.py. The emulator records
every frame (-V) and the sound (-a); this script logs, for every 32 ms step, the game's state and the
keys held (build/lp/steps.txt), which tools/lpedit.py uses to pick the scenes and light up the keys.

The script: the tape loads; the title plays its music for TITLE_S seconds; SPACE: the story rolls for
STORY_S seconds; SPACE: the game, played by the bot until the round ROUNDS starts (the reef again).

Usage: .venv/bin/python3 tools/lpbot.py [ROUNDS]
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import botplay  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
OUT = os.environ.get('LPDIR', os.path.join(ROOT, 'build', 'lp'))
STEP = 0.032
TITLE_S, STORY_S = float(os.environ.get('TITLE_S', 14.0)), 75.0
SPACE = 16


def main():
    rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 19
    os.makedirs(OUT, exist_ok=True)
    fo, fi = os.path.join(OUT, 'to-bot'), os.path.join(OUT, 'from-bot')
    for f in (fo, fi):
        if os.path.exists(f):
            os.remove(f)
        os.mkfifo(f)
    lab = botplay.labels()
    prog = open(os.path.join(ROOT, 'build', 'salvage.bin'), 'rb').read()
    vx = lab['VentX'] - 0x4000
    botplay.VENTS.extend(prog[vx:vx + 8])
    log = open(os.path.join(OUT, 'emu.txt'), 'w')
    emu = subprocess.Popen([os.path.join(ROOT, 'build', 'run'), os.path.join(ROOT, 'build', 'salvage.ct2'),
                            '-t', '5000', '-C', fo + ':' + fi] + ([] if os.environ.get('NOREC') else [
                            '-V', os.path.join(OUT, 'video.rgb'), '-I', os.path.join(OUT, 'sound.idx'),
                            '-a', '0:5000:' + os.path.join(OUT, 'sound.wav')]), stdout=log)
    rd = open(fo, 'rb')
    wr = open(fi, 'wb')
    zp = bytearray(256)
    bot = botplay.Bot(zp)
    steps = open(os.path.join(OUT, 'steps.txt'), 'w')
    steps.write('# step state round place level lives msg keys tape\n')
    n = 0
    t_tape = None
    t_game = None
    end_at = None
    deaths = 0
    last_st = None
    while True:
        buf = rd.read(257)
        if len(buf) < 257:
            break
        zp[:] = buf[:256]
        tape = buf[256]
        if tape and t_tape is None:
            t_tape = n
            print('tape ended: step %d (%.1f s)' % (n, n * STEP), flush=True)
        keys = 0
        poke = (0, 0)
        st = zp[0]
        if t_tape is not None:
            s = (n - t_tape) * STEP
            if TITLE_S <= s < TITLE_S + 0.3 or TITLE_S + STORY_S <= s < TITLE_S + STORY_S + 0.3:
                keys = SPACE
            elif s >= TITLE_S + STORY_S + 1:
                if t_game is None:
                    t_game = n
                if st == 1:
                    keys = bot.keys()
                elif st == 4 and end_at is None:    # game over
                    print('GAME OVER at step %d, round %d' % (n, zp[0x4C]), flush=True)
                    end_at = n + 200
                if os.environ.get('TRACE') and st == 1 and n % 4 == 0:
                    e = bot.enemies()
                    print('    %d dx %d dy %d air %d keys %d tgt %s en %s' % (n, zp[4], zp[5], zp[8], keys,
                          bot.target(), [(a, b) for (a, b, *_ ) in e]), flush=True)
                if st == 2 and last_st != 2:
                    deaths += 1
                    print('  death %d: round %d place %d lives %d air %d (step %d) diver %d,%d nJ %d en %s'
                          % (deaths, zp[0x4C], zp[0x48], zp[0x0B], zp[0x08], n, zp[4], zp[5], zp[0x12],
                             bot.enemies()), flush=True)
                if zp[0x4C] >= rounds and end_at is None:
                    print('round %d reached at step %d' % (rounds, n), flush=True)
                    end_at = n + 250
                last_st = st
        steps.write('%d %d %d %d %d %d %d %d %d\n' % (n, st, zp[0x4C], zp[0x48], zp[0x0C], zp[0x0B],
                                                    zp[0x1D], keys, tape))
        if end_at is not None and n >= end_at:
            break
        wr.write(bytes([keys, poke[0], poke[1]]))
        wr.flush()
        n += 1
        if n % 3125 == 0:
            print('step %d (%.0f s): state %d round %d place %d lives %d'
                  % (n, n * STEP, st, zp[0x4C], zp[0x48], zp[0x0B]), flush=True)
    wr.close()
    rd.close()
    emu.wait()
    steps.close()
    print('done: %d steps, %d deaths' % (n, deaths))


if __name__ == '__main__':
    main()
