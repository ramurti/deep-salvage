# Deep Salvage

An original action game for the Microdigital TK2000 (II Color, 64K): a diver on an air hose salvages
treasure chests from the sea floor, through six places (coral reef, shipwreck, kelp forest,
volcanic vents, night dive, shark waters) with a pearl bonus between them. All the code, rules,
art, font and music are this project's own. How to play: `INSTRUCTIONS.txt`.

## Playing it

- **The files** (kept in git, in `dist/`): `salvage.ct2` (tape), `salvage.wav` (the tape as
  sound), `salvage.dsk` (disk), `INSTRUCTIONS.txt`.
- **Disk**: insert `dist/salvage.dsk` and type `CALL 49408`; the title comes up in a few seconds.
- **Load**: `LOADT` the tape (`dist/salvage.ct2` in the emulator, or `dist/salvage.wav` played into
  a real TK2000); it starts by itself after ~3 min 10 s with the title screen.
- The title is an illustration (`title_picture` in `tools/mkgfx.py`) with the credits; **SPACE**
  rolls up the story (in Portuguese, blue on black: `tools/mkstory.py`, `Story` in `src/main.s`,
  drawn a row at a time in a readable font with accents); **SPACE** again starts the game;
  **arrows** swim.
- Cheats: **CTRL+N** never die; **CTRL+L** infinite divers and the place repeats (`Cheats` in
  `src/main.s`: CTRL is read on bit 0 of `$C010` after a write to `$C05F`).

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
make disk       # build/salvage.dsk (boots with CALL 49408: src/boot.s, tools/mkdsk.py)
make dist       # dist/: the tape, the WAV, the disk and INSTRUCTIONS.txt
```

Needs `ca65`/`ld65` (cc65). The headless emulator (`build/run`, from `tools/harness/run.cpp` and the
emulator's sources in `../emulador-tk2000/src`) was used to test it:

```sh
EMU=../emulador-tk2000/src
c++ -std=c++17 -O2 -w -I$EMU $(sdl2-config --cflags) -include $EMU/pch.h tools/harness/run.cpp \
    $EMU/{Bus,Cpu6502,Rom,Ram,Video,Audio,Keyboard,Tape,Disk}.cpp $(sdl2-config --libs) -o build/run
```

## How it works

- `tools/mkgfx.py`: all the graphics (the sprites as pair art, the 5x7 font, the seven places'
  scenes, the title screen), pre-shifted sprites with masks for the 7 pixel offsets of a byte, and
  the places' geometry (`PLACES`: chest spots, the wreck's walls, the kelp, the vents, flags) as
  tables (`src/places.inc`).
- Memory (64K model): the program at $4000-$9FFF; the file goes on past $A000 with the places'
  packed scenes, copied at the start to the RAM under the ROM ($C200-$DFFF, `cfg/game.cfg`);
  $E000-$FFFF holds the current place's clean background, which erasing copies back from.
- `src/main.s`: the game. Every frame is drawn on the hidden hi-res page and then shown; what that
  page showed is erased first (the sea is black, the sky's rows are written back from their
  4-byte patterns). The hose is a line from the boat to the diver, one pair per row (8.8 fixed
  point). ~27 frames per second, the same at any depth (`Pace` waits for the hose rows not drawn).
- `tools/mksnd.py`: the note table (exact pitches for the delay loop) and the game's own tunes
  (title, get ready, pick-up, bank, level clear, game over). The effects (splash, bubbles, motor,
  refill gurgle, eel warning, alarm, zap) are made in `src/main.s` (Tone, Noise).
- `tools/profile.py`: runs the game in py65 and reports the cycles per routine per frame.
- `tools/flowtest.py`: plays the whole game in py65 with a bot (every place, every bonus, the loop
  back to the reef), logging rounds, messages and tunes.
- `tools/perfplace.py`: frames per second in each place, worst case (18-21; bonus 24).
- `tools/mkct2.py`, `tools/lz.py`, `tools/ct2wav.py`: the tape, the packer, the tape as sound.
- The longplay video: `tools/lpbot.py` runs the headless emulator with a controller (`-C`: two FIFOs,
  the zero page out and the held keys in, every 32 ms step) and the bot of `tools/botplay.py` plays
  the whole game live, recording every frame (`-V`), the sound (`-a`) and how many sound samples each
  frame made (`-I`); `tools/lpedit.py` cuts the scenes (each place's arrival and play, the lost
  divers, the end of each level, the bonuses), puts the screen in the photo of the monitor with the
  held keys lit on the keyboard, and gives each frame exactly its own sound (in sync).

## Tested (in the headless emulator, 08-09/12/2026)

Title, start, swimming, the boat following, the hose, picking up and banking a chest (score),
clearing a level (bonus, level 2 with a current and 3 jellyfish), a sting (the diver blinks, one
diver less), game over and back to the title, the eel crossing and pinching the hose (air drains
faster), the sounds (recorded from the emulator: title tune, fanfare, splash, bubbles, motor,
pick-up, banking, refill). The places (09/12/2026): each one drawn and played in the emulator;
the whole sequence (19 rounds: 6 places x 2 levels, 6 bonuses, back to the reef) played by
`tools/flowtest.py`; the bonus's TIME UP. Not yet played by a person: the difficulty is a first
guess.
