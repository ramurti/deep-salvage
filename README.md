# Deep Salvage

An original action game for the Microdigital TK2000 (II Color): a diver on an air hose salvages
treasure chests from the sea floor. All the code, rules, art, font and sounds are this project's own.

## Playing it

- **Load**: `LOADT` the tape (`build/salvage.ct2` in the emulator, or `build/salvage.wav` played into
  a real TK2000); it starts by itself after ~85 seconds with the title screen.
- **SPACE** starts a game; **arrows** swim (up, down, left, right).

The rules:

1. Your boat sits on the surface; you hang from it on an air hose. The boat follows you, but slowly,
   and the hose only reaches so far.
2. Swim down to a red chest on the sea floor and touch it: you pick it up (you can carry one at a time).
3. Bring it up to the surface: the boat banks it, **100 points x the level**.
4. Bank all four chests to clear the level: a bonus of **10 points for every unit of air left**.
5. Your **air** (the bar at the top) runs down slowly underwater and fills up again at the surface.
   If it runs out, you lose a diver.
6. **Jellyfish** drift up and down, and an **eel** crosses the screen now and then: if either touches
   you, you lose a diver (and a chest you were carrying goes back to the floor).
7. Anything touching your **hose** pinches it (you hear it clicking): your air drains much faster.
   Steer the hose clear of them, too.
8. From level 2 on, a **current** pushes you sideways; each level has more jellyfish (up to 6) and
   from level 4 the eel is faster.

You start with 3 divers. When the air is low the bar blinks and beeps.

## Building

```sh
python3 -m venv .venv && .venv/bin/pip install pillow py65
make            # build/salvage.ct2
make wav        # build/salvage.wav (for a real TK2000)
```

Needs `ca65`/`ld65` (cc65). The headless emulator (`build/run`, from `tools/harness/run.cpp` and the
emulator's sources in `../emulador-tk2000/src`) was used to test it:

```sh
EMU=../emulador-tk2000/src
c++ -std=c++17 -O2 -w -I$EMU $(sdl2-config --cflags) -include $EMU/pch.h tools/harness/run.cpp \
    $EMU/{Bus,Cpu6502,Rom,Ram,Video,Audio,Keyboard,Tape,Disk}.cpp $(sdl2-config --libs) -o build/run
```

## How it works

- `tools/mkgfx.py`: all the graphics (the sprites as pair art, the 5x7 font, the seascape, the title
  screen), pre-shifted sprites with masks for the 7 pixel offsets of a byte, and the tables.
- `src/main.s`: the game. Every frame is drawn on the hidden hi-res page and then shown; what that
  page showed is erased first (the sea is black, the sky's rows are written back from their
  4-byte patterns). The hose is a line from the boat to the diver, one pair per row (8.8 fixed
  point). ~27 frames per second, the same at any depth (`Pace` waits for the hose rows not drawn).
- `tools/mksnd.py`: the note table (exact pitches for the delay loop) and the game's own tunes
  (title, get ready, pick-up, bank, level clear, game over). The effects (splash, bubbles, motor,
  refill gurgle, eel warning, alarm, zap) are made in `src/main.s` (Tone, Noise).
- `tools/profile.py`: runs the game in py65 and reports the cycles per routine per frame.
- `tools/mkct2.py`, `tools/lz.py`, `tools/ct2wav.py`: the tape, the packer, the tape as sound.

## Tested (in the headless emulator, 08/12/2026)

Title, start, swimming, the boat following, the hose, picking up and banking a chest (score),
clearing a level (bonus, level 2 with a current and 3 jellyfish), a sting (the diver blinks, one
diver less), game over and back to the title, the eel crossing and pinching the hose (air drains
faster), the sounds (recorded from the emulator: title tune, fanfare, splash, bubbles, motor,
pick-up, banking, refill). Not yet played by a person: the difficulty is a first guess.
