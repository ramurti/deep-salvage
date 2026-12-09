#!/usr/bin/env python3
"""The longplay's editor: from the recording of tools/lpbot.py (build/lp: video.rgb, sound.wav, sound.idx,
steps.txt) picks the scenes, puts the screen in the monitor of the TK2000 photo
(../emulador-tk2000/res/tk2000-frame.png) with the keys the player holds lit up on its keyboard, and makes
the MP4.

The scenes: LOADT; the title with its music; the start and the end of the story; for each place the
arrival and the first ~40 s of play, every lost diver, and the end of each level (WELL DONE! and its
music); the start of level 2; each pearl bonus (the first one whole); the arrival back at the reef.
Between two scenes that don't follow each other, a short fade through black.

Sound and picture in sync, frame by frame: sound.idx says how many sound samples the emulator had made
after each video frame, so each frame takes exactly the sound made during it (stretched by a sample or
two to 1411.2 samples: 44,100 a second at 31.25 frames a second).

Usage: .venv/bin/python3 tools/lpedit.py [OUT.mp4]     (default: build/lp/deep-salvage-longplay.mp4)
"""
import array
import os
import struct
import subprocess
import sys
import wave

from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
LP = os.path.join(ROOT, 'build', 'lp')
FPS = 31.25
SPF = 44100 / FPS                          # sound samples per frame: 1411.2
FADE = 8                                   # frames of fade out / in at a cut
W, H = 1280, 956                           # the photo (1600x1195) at 0.8
S = 0.8
FRAME_PHOTO = os.path.join(ROOT, '..', 'emulador-tk2000', 'res', 'tk2000-frame.png')
GLASS = (511, 121, 586, 453)               # the photo's transparent glass (1600 scale)
PICTURE = (546, 152, 515, 389)             # where the TK2000 picture goes
KEYS = {1: (1041, 801, 1087, 829), 2: (1100, 801, 1147, 829),        # up, down
        4: (1065, 837, 1114, 866), 8: (1126, 837, 1175, 866),        # left, right
        16: (498, 922, 1095, 985)}                                   # space


def sc(b):
    return tuple(int(round(v * S)) for v in b)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(LP, 'deep-salvage-longplay.mp4')
    steps = []
    for line in open(os.path.join(LP, 'steps.txt')):
        if line.startswith('#'):
            continue
        steps.append(tuple(int(v) for v in line.split()))
    n = len(steps)
    idx = array.array('I')
    idx.frombytes(open(os.path.join(LP, 'sound.idx'), 'rb').read())
    wv = wave.open(os.path.join(LP, 'sound.wav'))
    snd = array.array('h')
    snd.frombytes(wv.readframes(wv.getnframes()))
    vid = open(os.path.join(LP, 'video.rgb'), 'rb')
    nvid = os.path.getsize(os.path.join(LP, 'video.rgb')) // (280 * 192 * 3)
    n = min(n, nvid, len(idx))

    # --- the scenes (frame k of the video = step k of steps.txt) ---
    st = [s[1] for s in steps]
    rnd = [s[2] for s in steps]
    tape = next(k for k in range(n) if steps[k][8])
    game = next(k for k in range(tape, n) if st[k] == 0 and rnd[k] == 0 and steps[k][3] == 0
                and steps[k][6] == 5)
    f = lambda s: int(round(s * FPS))
    seg = [(0, f(3)),                                   # LOADT and the tape starting
           (tape, tape + f(14) + f(22)),                # the title, its music, the story's start
           (game - f(7), game)]                         # the story's end
    starts = {}
    for k in range(game, n):
        if rnd[k] not in starts:
            starts[rnd[k]] = k
    rounds = sorted(starts)
    bonus_seen = False
    for r in rounds:
        a = starts[r]
        b = starts.get(r + 1, n)
        sub = r % 3
        if r == rounds[-1]:                             # back at the reef: its arrival, then the end
            seg.append((a, min(b, a + f(9))))
            continue
        if sub == 0:
            seg.append((a, min(b, a + f(42))))
        elif sub == 1:
            seg.append((a, min(b, a + f(14))))
        else:
            seg.append((a, b if not bonus_seen else min(b, a + f(11))))
            bonus_seen = True
        clr = next((k for k in range(a, b) if st[k] == 3), None)   # the level's end and its music
        if clr is not None:
            seg.append((max(a, clr - f(4)), b))
        for k in range(a + 1, b):                        # every lost diver
            if st[k] == 2 and st[k - 1] != 2:
                seg.append((k - f(5), k + f(3)))
    seg.sort()
    merged = []
    for a, b in seg:
        if merged and a <= merged[-1][1]:
            merged[-1] = (merged[-1][0], max(merged[-1][1], b))
        else:
            merged.append((a, b))
    total = sum(b - a for a, b in merged)
    print('%d scenes, %d frames (%.0f s) of %d recorded' % (len(merged), total, total / FPS, n))
    for a, b in merged:
        print('  %6d-%6d  %5.1f s  round %d' % (a, b, (b - a) / FPS, rnd[a]))

    # --- the picture: the photo, the glass, the keys ---
    photo = Image.open(FRAME_PHOTO).convert('RGBA').resize((W, H), Image.LANCZOS)
    base = Image.new('RGBA', (W, H), (0, 0, 0, 255))
    gx, gy, gw, gh = sc(GLASS)
    base.paste((16, 20, 18, 255), (gx, gy, gx + gw, gy + gh))
    base.alpha_composite(photo)
    px, py, pw, ph = sc(PICTURE)
    region = (gx, gy, gx + gw, gy + gh)
    glass = Image.new('RGBA', (gw, gh), (16, 20, 18, 255))
    photo_crop = photo.crop(region)
    tint = Image.new('RGB', (pw, ph), (16, 20, 18))
    lit = {}
    for bit, box in KEYS.items():
        b = sc(box)
        c = base.crop(b).convert('RGB')
        glow = Image.blend(c, Image.new('RGB', c.size, (120, 200, 255)), 0.5)
        lit[bit] = (glow, b[:2])
    base_rgb = base.convert('RGB')

    from PIL import ImageChops

    def picture(k):
        vid.seek(k * 280 * 192 * 3)
        fr = Image.frombytes('RGB', (280, 192), vid.read(280 * 192 * 3))
        fr = ImageChops.add(fr.resize((pw, ph), Image.BILINEAR), tint)
        g = glass.copy()
        g.paste(fr, (px - gx, py - gy))
        g.alpha_composite(photo_crop)
        img = base_rgb.copy()
        img.paste(g.convert('RGB'), (gx, gy))
        keys = steps[k - 1][7] if k > 0 else 0
        for bit, (glow, pos) in lit.items():
            if keys & bit:
                img.paste(glow, pos)
        return img

    if os.environ.get('PREVIEW'):                        # PREVIEW=frame,frame...: pictures only
        for k in os.environ['PREVIEW'].split(','):
            picture(int(k)).save(os.path.join(LP, 'preview-%s.png' % k))
        return

    # --- the sound first (the encoder reads it as a file) ---
    outs = array.array('h')
    j = 0
    for si, (a, b) in enumerate(merged):
        for k in range(a, b):
            lo = idx[k - 1] if k > 0 else 0
            hi = idx[k]
            want = int(round((j + 1) * SPF)) - int(round(j * SPF))
            sl = snd[lo:hi]
            if len(sl) == 0:
                sl = array.array('h', [0]) * want
            elif len(sl) < want:
                sl = sl + array.array('h', [sl[-1]]) * (want - len(sl))
            else:
                sl = sl[:want]
            fade = fade_of(si, len(merged), k - a, b - 1 - k)
            if fade < 1:
                sl = array.array('h', (int(v * fade) for v in sl))
            outs.extend(sl)
            j += 1
    cw = wave.open(os.path.join(LP, 'cut.wav'), 'wb')
    cw.setnchannels(1)
    cw.setsampwidth(2)
    cw.setframerate(44100)
    cw.writeframes(outs.tobytes())
    cw.close()
    print('sound: %d samples for %d frames (%.3f s; picture %.3f s)' % (len(outs), j, len(outs) / 44100, j / FPS))

    enc = subprocess.Popen(['ffmpeg', '-loglevel', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24',
                            '-s', '%dx%d' % (W, H), '-framerate', '125/4', '-i', '-',
                            '-i', os.path.join(LP, 'cut.wav'),
                            '-c:v', 'libx264', '-crf', '18', '-preset', 'medium', '-pix_fmt', 'yuv420p',
                            '-c:a', 'aac', '-b:a', '160k', '-movflags', '+faststart', out],
                           stdin=subprocess.PIPE)
    done = 0
    for si, (a, b) in enumerate(merged):
        for k in range(a, b):
            img = picture(k)
            fade = fade_of(si, len(merged), k - a, b - 1 - k)
            if fade < 1:
                img = img.point(lambda v, fd=fade: int(v * fd))
            enc.stdin.write(img.tobytes())
            done += 1
            if done % 1000 == 0:
                print('  %d/%d frames' % (done, total), flush=True)
    enc.stdin.close()
    enc.wait()
    print(out)


def fade_of(si, ns, into, left):
    """The fade at a cut: the first scene fades in, the last fades out, every scene both."""
    v = 1.0
    if into < FADE:
        v = min(v, (into + 1) / (FADE + 1))
    if left < FADE:
        v = min(v, (left + 1) / (FADE + 1))
    return v


if __name__ == '__main__':
    main()
