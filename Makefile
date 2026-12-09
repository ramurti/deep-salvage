# Deep Salvage for the TK2000 (an original game)
#   make        build/salvage.ct2: the tape (LOADT), starts by itself
#   make wav    build/salvage.wav: the tape as sound, for a real TK2000
#   make disk   build/salvage.dsk: a disk that boots by itself (CALL 49408)
#   make dist   all of them and INSTRUCTIONS.txt in build/ (the files kept in git)

PYTHON ?= .venv/bin/python3

all: build/salvage.ct2

src/gfx.inc src/places.inc build/title.lz: tools/mkgfx.py tools/lz.py
	$(PYTHON) tools/mkgfx.py

src/snd.inc: tools/mksnd.py
	$(PYTHON) tools/mksnd.py $@

src/story.inc: tools/mkstory.py tools/mkgfx.py
	$(PYTHON) tools/mkstory.py $@

build/salvage.bin: src/main.s src/gfx.inc src/snd.inc src/story.inc build/title.lz cfg/game.cfg
	ca65 -g -I src -I . -o build/main.o -l build/main.lst src/main.s
	ld65 -C cfg/game.cfg -m build/salvage.map -Ln build/salvage.lbl -o $@ build/main.o

build/salvage.ct2: build/salvage.bin tools/mkct2.py
	python3 tools/mkct2.py build/salvage.bin 0x4000 0x4000 SALVAG $@

wav: build/salvage.ct2
	python3 tools/ct2wav.py build/salvage.ct2 build/salvage.wav

disk: build/salvage.dsk

build/salvage.dsk: build/salvage.bin src/boot.s cfg/raw.cfg tools/mkdsk.py
	python3 tools/mkdsk.py $@ build/salvage.bin@4000 4000

build/INSTRUCTIONS.txt: INSTRUCTIONS.txt
	cp $< $@

dist: build/salvage.ct2 wav build/salvage.dsk build/INSTRUCTIONS.txt

.PHONY: all wav disk dist
