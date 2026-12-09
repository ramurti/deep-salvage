; DEEP SALVAGE for the TK2000 (an original game).
;
; You are a diver on an air hose from a boat. Swim down to the chests on the sea floor, pick one up
; and bring it to the surface (the boat banks it). Jellyfish and eels sting you; anything touching
; your air hose pinches it and your air runs out fast. Your air also runs down slowly underwater
; and fills up at the surface. Clear the floor of chests to go to the next level: more jellyfish,
; a faster eel, and a current that pushes you sideways.
;
; Screen (tools/mkgfx.py): rows 0-19 the score and the air, 20-35 the sky and the boat, 36-37
; the waves, 38-175 the sea, 176-191 the sea floor. Positions in "pairs" (2 pixels, 0-139).
; Every frame is drawn on the hidden hi-res page and then shown: what that page showed is erased
; (the scene's rows written back from BgP0-BgP3), then the hose and the sprites are drawn.

        .setcpu "6502"

KBOUT       = $C000         ; keyboard: row select
KBIN        = $C010         ; keyboard: columns (bit 0: column 0, 1 = down)
SPK         = $C030         ; speaker: toggles on every access
VCOLOR      = $C050
PAGE1       = $C054         ; + 1: page 2

; --- the game's rules -----------------------------------------------------------------------------
SEA_TOP     = 38            ; the diver's top row at the surface
DIVER_YMAX  = 162           ; its lowest top row (bottom on row 175)
HOSE_TOP    = 38            ; the hose's first row
BOAT_Y      = 28
CHEST_Y     = 170
JELLY_YMIN  = 42
JELLY_YMAX  = 156
EEL_YMIN    = 60
AIR_MAX     = 56            ; pairs of the air bar (16 bytes)
AIR_RATE    = 10            ; ticks per unit of air underwater (~20 s of air)
HOSE_SPAN   = 44            ; pairs the diver may be from the boat's hose point
NUM_CHESTS  = 4
MAX_JELLY   = 6
LIVES       = 3

ST_READY    = 0
ST_PLAY     = 1
ST_DYING    = 2
ST_CLEAR    = 3
ST_OVER     = 4

; --- zero page ---------------------------------------------------------------------------------
state       = $00
timer       = $01
frame       = $02
keys        = $03           ; bit 0 up, 1 down, 2 left, 3 right, 4 SPACE, 5 RETURN
dx          = $04           ; the diver (pairs, row)
dy          = $05
carry       = $06           ; 0, or the chest carried + 1
boatX       = $07
air         = $08
airTick     = $09
pinched     = $0A
lives       = $0B
level       = $0C           ; 1..
score       = $0D           ; 3 bytes BCD, high first
curDir      = $10           ; the current: $FF, 0 or 1
curRate     = $11
nJelly      = $12
eelOn       = $13
eelX        = $14
eelY        = $15
eelDir      = $16           ; 0 right, 1 left
eelTimer    = $17
eelSpeed    = $18
jellyRate   = $19
rnd         = $1A           ; 2 bytes
backPage    = $1C
msg         = $1D           ; the message shown (0 none, MSG_x)
oldKeys     = $1E
chestOn     = $20           ; NUM_CHESTS: 0 banked, 1 on the floor, 2 carried
chestX      = $24
jx          = $28           ; MAX_JELLY each
jy          = $2E
jvy         = $34
jvx         = $3A
hoseEnd     = $40           ; the hose this tick: rows HOSE_TOP .. hoseEnd - 1 (HoseX)
hoseB       = $41           ; its top end (pair) and bottom end
hoseD       = $42
lastSurf    = $43           ; the diver was at the surface (for the splash)

; scratch ($80-$FF)
pageBit     = $80
ptr         = $81
src         = $83
dst         = $85
mptr        = $87
flags       = $89
count       = $8A
row         = $8B
col         = $8C
cnt         = $8D
n           = $8E
t0          = $8F
t1          = $90
pat         = $91           ; 4 bytes
sp          = $95           ; 2 bytes: sprite data
sm          = $97           ; 2 bytes: sprite masks
sw          = $99
sh          = $9A
gp          = $9B           ; 2 bytes: a glyph
gi          = $9D
ax          = $A0           ; Overlap's boxes
ay          = $A1
aw          = $A2
ah          = $A3
bx          = $A4
by          = $A5
bw          = $A6
bh          = $A7
acc         = $A8           ; 2 bytes
step        = $AA           ; 2 bytes
neg         = $AC
strp        = $AD           ; 2 bytes
bper        = $AF
dvd         = $B0           ; 2 bytes: Div16
bar         = $B2           ; 18 bytes: the air bar's row
loopI       = $C4           ; Render's loops (DrawSpr uses t0, t1)
ntog        = $C5           ; sound: half periods per unit of the note
nlen        = $C6           ; units left
tptr        = $C7           ; 2 bytes: the tune
tidx        = $C9
tabort      = $CA           ; 1: SPACE stops the tune
nmask       = $CB           ; Noise's delay mask

; --- RAM ---------------------------------------------------------------------------------------
HoseX       = $0800         ; 192: the hose's pair on each row (this tick)
HoseCol     = $0900         ; 2 x 192 ($0900, $0A00): per page, the byte column drawn on each row
HoseLast    = $0B00         ; 2: per page, the hose's end row drawn
ECnt        = $0B02         ; 2: per page, rectangles to erase
ERow        = $0B10         ; 2 x 16 each: per page (page 1 at + 16)
EH          = $0B30
ECol        = $0B50
EW          = $0B70
HudShadow   = $0B90         ; 2 x 8: per page, the score, level and lives it shows

        .segment "CODE"

Start:
        sei
        cld
        ldx     #$FF
        txs
        sta     VCOLOR
        lda     #$5A
        sta     rnd
        lda     #$C3
        sta     rnd+1

; --- the title screen: on page 1, until SPACE ----------------------------------------------------
Title:
        lda     #<TitleLz
        ldx     #>TitleLz
        ldy     #$20
        jsr     Unpack
        sta     PAGE1
@rel:   jsr     Random              ; (SPACE released first; the wait stirs the random numbers)
        jsr     ReadKeys
        and     #$10
        bne     @rel
@tune:  lda     #<TuneTitle         ; the title tune, again and again, until SPACE
        ldx     #>TuneTitle
        jsr     PlayTuneKey
        bcc     @tune
        jsr     NewGame

Main:
        jsr     ReadKeys
        jsr     Logic
        jsr     Render
        jsr     Pace
        lda     state
        cmp     #ST_OVER
        bne     Main
        lda     timer               ; game over: after the message, SPACE goes to the title
        bne     Main
        lda     keys
        and     #$10
        beq     Main
        jmp     Title

; --- a new game, a new level, a new life --------------------------------------------------------
NewGame:
        lda     #<SceneLz
        ldx     #>SceneLz
        ldy     #$20
        jsr     Unpack
        lda     #<SceneLz
        ldx     #>SceneLz
        ldy     #$A0
        jsr     Unpack
        lda     #$00                ; the labels on both pages
        sta     pageBit
        jsr     Labels
        lda     #$80
        sta     pageBit
        jsr     Labels
        lda     #0
        sta     score
        sta     score+1
        sta     score+2
        sta     ECnt
        sta     ECnt+1
        lda     #$FF                ; (the HUD's digits drawn on both pages)
        ldx     #15
:       sta     HudShadow,x
        dex
        bpl     :-
        lda     #HOSE_TOP
        sta     HoseLast
        sta     HoseLast+1
        lda     #1
        sta     backPage            ; draw on page 2 first (page 1 shown)
        lda     #LIVES
        sta     lives
        lda     #1
        sta     level
        lda     #61
        sta     boatX
        jsr     NewLevel
        rts

Labels:
        ldx     #0
        ldy     #2
        lda     #<StrScore
        sta     strp
        lda     #>StrScore
        sta     strp+1
        jsr     PrintStr
        ldx     #26
        ldy     #2
        lda     #<StrLevel
        sta     strp
        lda     #>StrLevel
        sta     strp+1
        jsr     PrintStr
        ldx     #0
        ldy     #11
        lda     #<StrAir
        sta     strp
        lda     #>StrAir
        sta     strp+1
        jsr     PrintStr
        ldx     #24
        ldy     #11
        lda     #<StrDivers
        sta     strp
        lda     #>StrDivers
        sta     strp+1
        jmp     PrintStr

NewLevel:
        ldx     #NUM_CHESTS - 1     ; chests spread over the floor
:       lda     #1
        sta     chestOn,x
        jsr     Random
        and     #15
        clc
        adc     ChestBase,x
        sta     chestX,x
        dex
        bpl     :-
        lda     level               ; jellyfish: level + 1, at most MAX_JELLY
        clc
        adc     #1
        cmp     #MAX_JELLY + 1
        bcc     :+
        lda     #MAX_JELLY
:       sta     nJelly
        ldx     #MAX_JELLY - 1
@j:     jsr     Random
        and     #127
        cmp     #JELLY_XMAX + 1
        bcc     :+
        sbc     #JELLY_XMAX
:       sta     jx,x
        jsr     Random
        and     #63
        sta     t0
        jsr     Random
        and     #31
        clc
        adc     t0
        adc     #60
        sta     jy,x
        jsr     Random
        and     #1
        bne     :+
        lda     #$FF
:       sta     jvy,x
        jsr     Random
        and     #3
        tay
        lda     DriftTab,y
        sta     jvx,x
        dex
        bpl     @j
        lda     #0                  ; no eel for a while
        sta     eelOn
        lda     #150
        sta     eelTimer
        ldx     level               ; the level's speeds and current
        cpx     #8
        bcc     :+
        ldx     #8
:       lda     EelSpeedTab,x
        sta     eelSpeed
        lda     JellyRateTab,x
        sta     jellyRate
        lda     CurRateTab,x
        sta     curRate
        lda     CurDirTab,x
        sta     curDir
        ; fall into NewLife

NewLife:
        lda     boatX
        clc
        adc     #5
        cmp     #DIVER_XMAX + 1
        bcc     :+
        lda     #DIVER_XMAX
:       sta     dx
        lda     #SEA_TOP
        sta     dy
        lda     #AIR_MAX
        sta     air
        lda     #0
        sta     airTick
        sta     carry
        sta     pinched
        lda     #1
        sta     lastSurf
        ldx     #NUM_CHESTS - 1     ; a chest being carried goes back to the floor
:       lda     chestOn,x
        cmp     #2
        bne     :+
        lda     #1
        sta     chestOn,x
:       dex
        bpl     :--
        lda     #ST_READY
        sta     state
        lda     #60
        sta     timer
        lda     #MSG_READY
        sta     msg
        jsr     Hose
        rts

ChestBase:  .byte   6, 38, 70, 102
DriftTab:   .byte   0, 1, $FF, 0
;                    level: 0    1    2    3    4    5    6    7    8
EelSpeedTab:  .byte        1,   1,   1,   1,   2,   2,   2,   2,   2
JellyRateTab: .byte        1,   1,   1,   0,   0,   0,   0,   0,   0   ; (1: every other tick)
CurRateTab:   .byte        0,   0,   9,   8,   7,   6,   5,   4,   3   ; ticks per pair (0: none)
CurDirTab:    .byte        0,   0,   1, $FF,   1, $FF,   1, $FF,   1

; --- the game, one tick ---------------------------------------------------------------------------
Logic:
        inc     frame
        lda     timer
        beq     :+
        dec     timer
:       lda     state
        cmp     #ST_PLAY
        beq     Play
        cmp     #ST_READY
        bne     :+
        lda     timer
        cmp     #55                 ; (the message is on the screen by now)
        bne     @rdy
        lda     #<TuneReady
        ldx     #>TuneReady
        jsr     PlayTune
@rdy:   lda     timer
        bne     @done
        lda     #ST_PLAY
        sta     state
        lda     #0
        sta     msg
@done:  rts
:       cmp     #ST_DYING
        bne     :+
        lda     timer
        bne     @done
        dec     lives
        bne     @life
        lda     #ST_OVER
        sta     state
        lda     #MSG_OVER
        sta     msg
        lda     #90
        sta     timer
        rts
@life:  jmp     NewLife
:       cmp     #ST_CLEAR
        bne     @over
        lda     timer
        cmp     #85
        bne     :+
        lda     #<TuneClear
        ldx     #>TuneClear
        jmp     PlayTune
:       lda     timer
        bne     @done2
        inc     level
        jmp     NewLevel
@over:  cmp     #ST_OVER
        bne     @done2
        lda     timer
        cmp     #85
        bne     @done2
        lda     #<TuneOver
        ldx     #>TuneOver
        jmp     PlayTune
@done2: rts

Play:
        jsr     MoveDiver
        jsr     MoveBoat
        jsr     Hose
        jsr     MoveJellies
        jsr     MoveEel
        jsr     Pinch
        jsr     Air
        lda     state
        cmp     #ST_PLAY
        bne     :+
        jsr     Chests
        jsr     Stings
:       rts

MoveDiver:
        lda     keys
        lsr                         ; up
        bcc     :+
        dec     dy
        dec     dy
:       lsr                         ; down
        bcc     :+
        inc     dy
        inc     dy
:       lsr                         ; left
        bcc     :+
        dec     dx
:       lsr                         ; right
        bcc     :+
        inc     dx
:       lda     dy                  ; the current, underwater
        cmp     #SEA_TOP + 1
        bcc     @clamp
        lda     curRate
        beq     @clamp
        lda     frame
        ldx     curRate
:       sec                         ; frame mod curRate = 0
        sbc     curRate
        bcs     :-
        adc     curRate
        bne     @clamp
        lda     dx
        clc
        adc     curDir
        sta     dx
@clamp: lda     dy                  ; (rows go past 127: no sign test)
        cmp     #SEA_TOP
        bcs     :+
        lda     #SEA_TOP
:       cmp     #DIVER_YMAX + 1
        bcc     :+
        lda     #DIVER_YMAX
:       sta     dy
        lda     dx                  ; on the screen
        bpl     :+
        lda     #0
:       cmp     #DIVER_XMAX + 1
        bcc     :+
        lda     #DIVER_XMAX
:       sta     dx
        lda     boatX               ; within the hose's reach: dx + 3 - (boatX + 9) in -SPAN..SPAN
        clc
        adc     #<(9 - 3 - HOSE_SPAN)
        bcc     :+                  ; (boatX + 6 - SPAN < 0: no limit on the left)
        cmp     dx
        bcc     :+
        beq     :+
        sta     dx
:       lda     boatX
        clc
        adc     #9 - 3 + HOSE_SPAN
        cmp     dx
        bcs     :+
        sta     dx
:       ldx     #0                  ; a splash when diving in or coming up
        lda     dy
        cmp     #SEA_TOP
        bne     :+
        inx
:       cpx     lastSurf
        beq     :+
        stx     lastSurf
        jsr     Splash
:       rts

MoveBoat:                           ; the boat follows the diver, one pair every other tick
        lda     frame
        and     #1
        bne     @done
        lda     dx
        sec
        sbc     #5                  ; the boat's hose point (boatX + 9) over the diver (dx + 4)
        bcs     :+
        lda     #0
:       cmp     boatX
        beq     @done
        bit     SPK                 ; the motor: a click every move (putt-putt; flags kept)
        bcc     :+
        inc     boatX
        bne     @clamp
:       dec     boatX
@clamp: lda     boatX
        cmp     #BOAT_XMAX + 1
        bcc     @done
        lda     #BOAT_XMAX
        sta     boatX
@done:  rts

; the hose: from the boat (pair boatX + 9, row HOSE_TOP) to the diver's helmet (dx + 3, row dy - 1),
; one pair per row in HoseX (8.8 fixed point steps)
Hose:
        lda     boatX
        clc
        adc     #9
        sta     hoseB
        lda     dx
        clc
        adc     #3
        sta     hoseD
        lda     dy
        sta     hoseEnd
        sec
        sbc     #HOSE_TOP
        beq     @done               ; at the surface: no hose
        sta     n
        lda     #0
        sta     neg
        lda     hoseD
        sec
        sbc     hoseB
        bcs     :+
        eor     #$FF                ; |delta|
        adc     #1
        inc     neg
:       sta     dvd+1               ; |delta| * 256 / rows
        lda     #0
        sta     dvd
        jsr     Div16
        lda     neg
        beq     :+
        lda     #0                  ; negative step
        sec
        sbc     dvd
        sta     dvd
        lda     #0
        sbc     dvd+1
        sta     dvd+1
:       lda     #$80
        sta     acc
        lda     hoseB
        sta     acc+1
        ldx     #HOSE_TOP
@row:   lda     acc+1
        sta     HoseX,x
        lda     acc
        clc
        adc     dvd
        sta     acc
        lda     acc+1
        adc     dvd+1
        sta     acc+1
        inx
        cpx     hoseEnd
        bne     @row
@done:  rts

; dvd = dvd / n (16 by 8 bits, unsigned)
Div16:
        lda     #0
        ldx     #16
@l:     asl     dvd
        rol     dvd+1
        rol
        bcs     @sub
        cmp     n
        bcc     :+
@sub:   sbc     n
        inc     dvd
:       dex
        bne     @l
        rts

MoveJellies:
        lda     jellyRate           ; (slow levels: every other tick)
        beq     :+
        lda     frame
        and     #1
        bne     @anim
:       ldx     nJelly
        dex
@j:     lda     jy,x
        clc
        adc     jvy,x
        sta     jy,x
        cmp     #JELLY_YMIN
        bcs     :+
        lda     #1
        sta     jvy,x
:       lda     jy,x
        cmp     #JELLY_YMAX
        bcc     :+
        lda     #$FF
        sta     jvy,x
:       lda     frame               ; drift every 4 ticks
        and     #3
        bne     @next
        lda     jx,x
        clc
        adc     jvx,x
        beq     @turn               ; at an edge (or past it): turn back
        cmp     #JELLY_XMAX
        bcs     @turn
        sta     jx,x
        bcc     @next
@turn:  lda     #0
        sec
        sbc     jvx,x
        sta     jvx,x
@next:  dex
        bpl     @j
@anim:  rts

MoveEel:
        lda     eelOn
        bne     @swim
        dec     eelTimer
        bne     @done
        lda     #1                  ; a new eel, from a side
        sta     eelOn
        jsr     Random
        and     #1
        sta     eelDir
        beq     :+
        lda     #EEL_XMAX
:       sta     eelX
        jsr     Random
        and     #63
        sta     t0
        jsr     Random
        and     #15
        clc
        adc     t0
        adc     #EEL_YMIN
        sta     eelY
        jmp     EelWarn
@done:  rts
@swim:  lda     eelDir
        bne     @left
        lda     eelX
        clc
        adc     eelSpeed
        sta     eelX
        cmp     #EEL_XMAX + 1
        bcs     @gone
        rts
@left:  lda     eelX
        sec
        sbc     eelSpeed
        sta     eelX
        bcs     :+
@gone:  lda     #0
        sta     eelOn
        jsr     Random
        and     #127
        adc     #60
        sta     eelTimer
:       rts

; pinched: a jellyfish or the eel on the hose (its top, middle or bottom row on the hose's pair)
Pinch:
        lda     #0
        sta     pinched
        ldx     nJelly
        dex
@j:     lda     jx,x
        sta     bx
        lda     jy,x
        sta     by
        lda     #JELLY_W
        sta     bw
        lda     #JELLY_H
        sta     bh
        jsr     OnHose
        bcs     @yes
        dex
        bpl     @j
        lda     eelOn
        beq     @no
        lda     eelX
        sta     bx
        lda     eelY
        sta     by
        lda     #EEL_W
        sta     bw
        lda     #EEL_H
        sta     bh
        jsr     OnHose
        bcc     @no
@yes:   lda     #1
        sta     pinched
        lda     frame               ; a click, every 4 ticks
        and     #3
        bne     @no
        lda     SPK
@no:    rts

; carry set when the box bx, by, bw, bh crosses the hose (rows HOSE_TOP .. hoseEnd - 1)
OnHose:
        stx     t1
        lda     by
        jsr     HoseAt
        bcs     @yes
        lda     bh
        lsr
        clc
        adc     by
        jsr     HoseAt
        bcs     @yes
        lda     by
        clc
        adc     bh
        sec
        sbc     #1
        jsr     HoseAt
@yes:   ldx     t1
        rts
HoseAt:                             ; row A: carry set when the hose is within bx .. bx + bw - 1
        cmp     #HOSE_TOP
        bcc     @no
        cmp     hoseEnd
        bcs     @no
        tax
        lda     HoseX,x
        cmp     bx
        bcc     @no
        sec
        sbc     bx
        cmp     bw
        bcs     @no
        sec
        rts
@no:    clc
        rts

Air:
        lda     dy
        cmp     #SEA_TOP
        bne     @under
        lda     air                 ; at the surface: fill up (a rising gurgle)
        cmp     #AIR_MAX
        bcs     :+
        inc     air
        lda     frame
        and     #1
        bne     :+
        lda     #AIR_MAX + 8
        sec
        sbc     air
        ldy     #6
        jsr     Tone
:       lda     carry               ; and bank the chest
        beq     @done
        tax
        dex
        lda     #0
        sta     chestOn,x
        sta     carry
        jsr     Bank
        lda     #<TuneBank
        ldx     #>TuneBank
        jsr     PlayTune
        ldx     #NUM_CHESTS - 1     ; all banked: the level is clear
:       lda     chestOn,x
        bne     @done
        dex
        bpl     :-
        lda     #ST_CLEAR
        sta     state
        lda     #MSG_CLEAR
        sta     msg
        lda     #90
        sta     timer
        jsr     ClearBonus
@done:  rts
@under: lda     pinched             ; pinched: a unit every other tick
        beq     :+
        lda     frame
        and     #1
        beq     @use
:       inc     airTick
        lda     airTick
        cmp     #AIR_RATE
        bcc     @low
        lda     #0
        sta     airTick
@use:   dec     air
        bne     @low
        jmp     Die
@low:   lda     air                 ; the alarm when low: two tones
        cmp     #16
        bcs     @bub
        lda     frame
        and     #15
        bne     @bub
        lda     #28
        ldy     #24
        jsr     Tone
        lda     #40
        ldy     #18
        jmp     Tone
@bub:   lda     frame               ; bubbles, now and then
        and     #15
        bne     :+
        jsr     Random
        and     #1
        beq     :+
        jsr     Random
        and     #15
        adc     #6
        ldy     #6
        jsr     Tone
        jsr     Random
        and     #7
        adc     #4
        ldy     #4
        jmp     Tone
:       rts

Chests:                             ; pick one up (the hands free)
        lda     carry
        bne     @done
        jsr     DiverBox
        lda     #CHEST_Y
        sta     by
        lda     #CHEST_W
        sta     bw
        lda     #CHEST_H
        sta     bh
        ldx     #NUM_CHESTS - 1
@c:     lda     chestOn,x
        cmp     #1
        bne     @next
        lda     chestX,x
        sta     bx
        jsr     Overlap
        bcc     @next
        lda     #2
        sta     chestOn,x
        inx
        stx     carry
        lda     #<TunePick
        ldx     #>TunePick
        jmp     PlayTune
@next:  dex
        bpl     @c
@done:  rts

Stings:                             ; a jellyfish or the eel on the diver
        jsr     DiverBox
        inc     ax                  ; (a little smaller than the sprite)
        inc     ay
        dec     aw
        dec     aw
        dec     ah
        dec     ah
        ldx     nJelly
        dex
@j:     lda     jx,x
        clc
        adc     #1
        sta     bx
        lda     jy,x
        sta     by
        lda     #JELLY_W - 2
        sta     bw
        lda     #JELLY_H - 2
        sta     bh
        jsr     Overlap
        bcs     Die
        dex
        bpl     @j
        lda     eelOn
        beq     @done
        lda     eelX
        clc
        adc     #1
        sta     bx
        lda     eelY
        sta     by
        lda     #EEL_W - 2
        sta     bw
        lda     #EEL_H
        sta     bh
        jsr     Overlap
        bcs     Die
@done:  rts

Die:
        lda     #ST_DYING
        sta     state
        lda     #60
        sta     timer
        lda     #0
        sta     msg
        jmp     SndDie

DiverBox:
        lda     dx
        sta     ax
        lda     dy
        sta     ay
        lda     #DIVER_W
        sta     aw
        lda     #DIVER_H
        sta     ah
        rts

; carry set when the boxes a and b overlap
Overlap:
        lda     ax
        clc
        adc     aw
        sec
        sbc     #1
        cmp     bx
        bcc     @no
        lda     bx
        clc
        adc     bw
        sec
        sbc     #1
        cmp     ax
        bcc     @no
        lda     ay
        clc
        adc     ah
        sec
        sbc     #1
        cmp     by
        bcc     @no
        lda     by
        clc
        adc     bh
        sec
        sbc     #1
        cmp     ay
        bcc     @no
        sec
        rts
@no:    clc
        rts

Bank:                               ; a chest: 100 points x the level
        sed
        lda     level
        cmp     #10
        bcc     :+
        lda     #9
:       clc
        adc     score+1
        sta     score+1
        lda     score
        adc     #0
        sta     score
        cld
        rts

ClearBonus:                         ; the level cleared: the air left x 10
        ldx     air
        sed
@a:     beq     @done
        lda     score+2
        clc
        adc     #$10
        sta     score+2
        lda     score+1
        adc     #0
        sta     score+1
        lda     score
        adc     #0
        sta     score
        dex
        jmp     @a
@done:  cld
        rts

; --- the picture ---------------------------------------------------------------------------------
Render:
        ldx     backPage
        lda     PageBits,x
        sta     pageBit
        jsr     EraseAll
        jsr     DrawHose
        ldx     #NUM_CHESTS - 1     ; the chests on the floor
@c:     lda     chestOn,x
        cmp     #1
        bne     :+
        stx     loopI
        lda     chestX,x
        tax
        ldy     #CHEST_Y
        lda     #SPR_CHEST
        jsr     DrawSpr
        ldx     loopI
:       dex
        bpl     @c
        ldx     nJelly              ; the jellyfish
        dex
@j:     stx     loopI
        txa                         ; the frame: each jellyfish pulses on its own beat
        asl
        asl
        asl
        clc
        adc     frame
        and     #16
        beq     :+
        lda     #SPR_JELLY2 - SPR_JELLY1
:       clc
        adc     #SPR_JELLY1
        pha
        lda     jy,x
        tay
        lda     jx,x
        tax
        pla
        jsr     DrawSpr
        ldx     loopI
        dex
        bpl     @j
        lda     eelOn               ; the eel
        beq     @boat
        lda     frame
        and     #8
        beq     :+
        lda     #1
:       ldx     eelDir
        beq     :+
        clc
        adc     #SPR_EELL1 - SPR_EELR1
:       clc
        adc     #SPR_EELR1
        ldx     eelX
        ldy     eelY
        jsr     DrawSpr
@boat:  ldx     boatX
        ldy     #BOAT_Y
        lda     #SPR_BOAT
        jsr     DrawSpr
        lda     state               ; the diver (blinking while dying)
        cmp     #ST_DYING
        bne     :+
        lda     frame
        and     #4
        bne     @hud
:       lda     #SPR_DIVER
        ldx     carry
        beq     :+
        lda     #SPR_CARRY
:       ldx     dx
        ldy     dy
        jsr     DrawSpr
@hud:   jsr     Message
        jsr     Hud
        ldx     backPage            ; show it
        lda     PAGE1,x
        txa
        eor     #1
        sta     backPage
        rts

PageBits:   .byte   $00, $80

; erase what this page shows: its rectangles and its hose
EraseAll:
        ldx     backPage
        lda     ECnt,x
        beq     @hose
        sta     cnt
        txa
        asl
        asl
        asl
        asl
        sta     t1                  ; the page's list
@r:     ldx     t1
        lda     ERow,x
        sta     row
        lda     ECol,x
        sta     col
        lda     EW,x
        sta     n
        lda     EH,x
        jsr     EraseRect
        inc     t1
        dec     cnt
        bne     @r
@hose:  ldx     backPage            ; the hose: on the sea, which is black
        lda     #0
        sta     ECnt,x
        lda     HoseLast,x
        sta     t1
        lda     HoseColHi,x
        sta     mptr+1
        lda     #0
        sta     mptr
        ldx     #HOSE_TOP
@h:     cpx     t1
        bcs     @done
        lda     LineLo,x
        sta     ptr
        lda     LineHi,x
        ora     pageBit
        sta     ptr+1
        txa
        tay
        lda     (mptr),y            ; the column drawn on this row (at most 38: col + 1 is safe)
        tay
        lda     #0
        sta     (ptr),y
        iny
        sta     (ptr),y
        inx
        bne     @h
@done:  rts

HoseColHi:  .byte   >HoseCol, >(HoseCol + $100)

; rows row .. row + A - 1, bytes col .. col + n - 1: the scene's background back (in the sea,
; rows SEA_TOP and below, it is black: zeros)
EraseRect:
        sta     t0
@row:   ldx     row
        lda     LineLo,x            ; ptr = the row + col (LineLo + 39 never carries)
        clc
        adc     col
        sta     ptr
        lda     LineHi,x
        ora     pageBit
        sta     ptr+1
        ldy     #0
        cpx     #SEA_TOP
        bcc     @pat
        tya
@zero:  sta     (ptr),y
        iny
        cpy     n
        bne     @zero
        beq     @next
@pat:   jsr     BgRow               ; (the sky: its pattern, by the byte's column mod 4)
        lda     col
        sta     count
@p:     lda     count
        and     #3
        tax
        lda     pat,x
        sta     (ptr),y
        inc     count
        iny
        cpy     n
        bne     @p
@next:  inc     row
        dec     t0
        bne     @row
        rts

; ptr = row X on the hidden page (X kept)
RowPtr: lda     LineLo,x
        sta     ptr
        lda     LineHi,x
        ora     pageBit
        sta     ptr+1
        rts

; pat = row X's background pattern (X kept)
BgRow:  lda     BgP0,x
        sta     pat
        lda     BgP1,x
        sta     pat+1
        lda     BgP2,x
        sta     pat+2
        lda     BgP3,x
        sta     pat+3
        rts

; the hose: a white pair on each row from HOSE_TOP to hoseEnd - 1, its columns kept for erasing
DrawHose:
        ldx     backPage
        lda     hoseEnd
        sta     HoseLast,x
        lda     HoseColHi,x
        sta     mptr+1
        lda     #0
        sta     mptr
        ldx     #HOSE_TOP
@r:     cpx     hoseEnd
        bcs     @done
        stx     row
        lda     LineLo,x
        sta     ptr
        lda     LineHi,x
        ora     pageBit
        sta     ptr+1
        lda     HoseX,x
        tax                         ; the pair
        ldy     row
        lda     PCol,x
        sta     (mptr),y            ; (its column, for erasing)
        tay
        lda     PM1,x
        ora     (ptr),y
        sta     (ptr),y
        lda     PM2,x
        beq     :+
        iny
        ora     (ptr),y
        sta     (ptr),y
:       ldx     row
        inx
        bne     @r
@done:  rts

; draw sprite A at pair X, row Y (masked: the background kept where it is clear); the rectangle
; is kept for erasing
DrawSpr:
        stx     t0                  ; (pair)
        sty     row
        tay                         ; the frame
        lda     SprW,y
        sta     sw
        lda     SprH,y
        sta     sh
        lda     SprSize,y
        sta     n
        tya                         ; the shift's block: frame * 7 + shift
        asl
        asl
        asl
        sta     t1
        tya
        eor     #$FF
        sec
        adc     t1                  ; (8f - f)
        ldx     t0
        clc
        adc     PSh,x
        tay
        lda     PCol,x
        sta     col
        lda     SprLo,y
        sta     sp
        lda     SprHi,y
        sta     sp+1
        lda     sp                  ; masks after the data
        clc
        adc     n
        sta     sm
        lda     sp+1
        adc     #0
        sta     sm+1
        ldx     backPage            ; the rectangle, for erasing
        lda     ECnt,x
        cmp     #16
        bcs     :+
        inc     ECnt,x
        sta     t1
        txa
        asl
        asl
        asl
        asl
        ora     t1
        tax
        lda     row
        sta     ERow,x
        lda     sh
        sta     EH,x
        lda     col
        sta     ECol,x
        lda     sw
        sta     EW,x
:
@row:   ldx     row                 ; ptr = the row's address + col (LineLo + 39 never carries)
        lda     LineLo,x
        clc
        adc     col
        sta     ptr
        lda     LineHi,x
        ora     pageBit
        sta     ptr+1
        ldy     #0
@b:     lda     (ptr),y
        and     (sm),y
        ora     (sp),y
        sta     (ptr),y
        iny
        cpy     sw
        bne     @b
        lda     sp                  ; the next row of data and masks
        clc
        adc     sw
        sta     sp
        bcc     :+
        inc     sp+1
:       lda     sm
        clc
        adc     sw
        sta     sm
        bcc     :+
        inc     sm+1
:       inc     row
        dec     sh
        bne     @row
        rts


; --- text ------------------------------------------------------------------------------------------
; char A at byte column X (2 columns), row Y (7 rows), white on black, on the hidden page
PrintChar:
        stx     col
        sty     row
        sec
        sbc     #32
        tay
        lda     CharMap,y
        tay
        lda     col
        lsr
        bcs     :+
        lda     GlyELo,y
        sta     gp
        lda     GlyEHi,y
        sta     gp+1
        jmp     @go
:       lda     GlyOLo,y
        sta     gp
        lda     GlyOHi,y
        sta     gp+1
@go:    lda     #0
        sta     gi
        lda     #7
        sta     cnt
@r:     ldx     row
        jsr     RowPtr
        ldy     gi
        lda     (gp),y
        ldy     col
        sta     (ptr),y
        inc     gi
        ldy     gi
        lda     (gp),y
        ldy     col
        iny
        sta     (ptr),y
        inc     gi
        inc     row
        dec     cnt
        bne     @r
        rts

; the string at strp (0 ends) from byte column X, row Y
PrintStr:
        stx     t0
        sty     t1
        ldy     #0
@c:     lda     (strp),y
        beq     @done
        sty     n
        ldx     t0
        ldy     t1
        jsr     PrintChar
        inc     t0
        inc     t0
        ldy     n
        iny
        bne     @c
@done:  rts

; the message (msg), centered on row 100, kept for erasing
MSG_READY   = 1
MSG_CLEAR   = 2
MSG_OVER    = 3
MSG_ROW     = 100
Message:
        ldx     msg
        beq     @done
        lda     MsgLo-1,x
        sta     strp
        lda     MsgHi-1,x
        sta     strp+1
        lda     MsgCol-1,x
        sta     t0
        ldx     backPage            ; its rectangle
        lda     ECnt,x
        cmp     #16
        bcs     @print
        inc     ECnt,x
        sta     t1
        txa
        asl
        asl
        asl
        asl
        ora     t1
        tax
        lda     #MSG_ROW
        sta     ERow,x
        lda     #7
        sta     EH,x
        lda     t0
        sta     ECol,x
        lda     #40
        sec
        sbc     t0
        sbc     t0
        sta     EW,x
@print: ldx     t0
        ldy     #MSG_ROW
        jmp     PrintStr
@done:  rts

MsgLo:  .byte   <StrReady, <StrClear, <StrOver
MsgHi:  .byte   >StrReady, >StrClear, >StrOver
MsgCol: .byte   20 - 9, 20 - 10, 20 - 9      ; 20 - the length

StrScore:   .asciiz "SCORE"
StrLevel:   .asciiz "LEVEL"
StrAir:     .asciiz "AIR"
StrDivers:  .asciiz "DIVERS"
StrReady:   .asciiz "GET READY"
StrClear:   .asciiz "WELL DONE!"
StrOver:    .asciiz "GAME OVER"

; the score, the level, the divers left and the air bar, on the hidden page
Hud:
        ldx     backPage            ; the digits: only when this page shows other values
        ldy     HudOff,x
        lda     score
        cmp     HudShadow,y
        bne     @new
        lda     score+1
        cmp     HudShadow+1,y
        bne     @new
        lda     score+2
        cmp     HudShadow+2,y
        bne     @new
        lda     level
        cmp     HudShadow+3,y
        bne     @new
        lda     lives
        cmp     HudShadow+4,y
        beq     @air
@new:   lda     score
        sta     HudShadow,y
        lda     score+1
        sta     HudShadow+1,y
        lda     score+2
        sta     HudShadow+2,y
        lda     level
        sta     HudShadow+3,y
        lda     lives
        sta     HudShadow+4,y
        lda     #12
        sta     t0
        ldx     #0
@s:     stx     t1
        lda     score,x
        lsr
        lsr
        lsr
        lsr
        jsr     @digit
        ldx     t1
        lda     score,x
        and     #15
        jsr     @digit
        ldx     t1
        inx
        cpx     #3
        bne     @s
        lda     level
        cmp     #10
        bcc     :+
        lda     #9
:       ldx     #38
        ldy     #2
        jsr     @at
        lda     lives
        ldx     #38
        ldy     #11
        jsr     @at
@air:   ; the air bar: rows 12-16, bytes 7-22 (air pairs = 2 * air pixels), blinking when low;
        ; only when this page shows another length
        lda     air
        asl
        sta     n
        lda     air
        cmp     #16
        bcs     :+
        lda     frame
        and     #8
        beq     :+
        lda     #0
        sta     n
:       ldx     backPage
        ldy     HudOff,x
        lda     n
        cmp     HudShadow+5,y
        bne     :+
        rts
:       sta     HudShadow+5,y
        ldx     #0
@b:     lda     n
        cmp     #7
        bcc     :+
        sbc     #7
        sta     n
        lda     #$7F
        bne     @put
:       tay
        lda     LowBits,y
        ldy     #0
        sty     n
@put:   sta     bar,x
        inx
        cpx     #16
        bne     @b
        ldx     #12
@br:    jsr     RowPtr
        lda     ptr
        clc
        adc     #7
        sta     ptr
        ldy     #15
:       lda     bar,y
        sta     (ptr),y             ; (bytes 7-22)
        dey
        bpl     :-
        inx
        cpx     #17
        bne     @br
        rts
@digit: ldx     t0
        ldy     #2
        inc     t0
        inc     t0
@at:    clc
        adc     #'0'
        jmp     PrintChar

LowBits:    .byte   $00, $01, $03, $07, $0F, $1F, $3F
HudOff:     .byte   0, 8

; --- sound (the speaker clicks on every access to $C030; all blocking, short) -----------------------
; A = the period (half period = 9 * A + 11 cycles), Y = half periods
Tone:
        sta     bper
@t:     lda     SPK
        ldx     bper
@d:     dex
        nop
        nop
        bne     @d
        dey
        bne     @t
        rts

; A = a note (tools/mksnd.py; 0 a rest), X = units of 1/30 s
PlayNote:
        stx     nlen
        tay
        beq     @rest
        lda     NoteP,y
        sta     bper
        lda     NoteT,y
        sta     ntog
@u:     ldy     ntog
@t:     lda     SPK
        ldx     bper
@d:     dex
        nop
        nop
        bne     @d
        dey
        bne     @t
        dec     nlen
        bne     @u
        rts
@rest:  ldy     #27                 ; ~1/30 s (27 x 1285 cycles)
@r1:    ldx     #0
@r2:    dex
        bne     @r2
        dey
        bne     @r1
        dec     nlen
        bne     @rest
        rts

; the tune at A/X (low, high): pairs (note, units), (0, 0) ends. PlayTuneKey: SPACE stops it
; (carry set); it also stirs the random numbers
PlayTune:
        ldy     #0
        beq     :+
PlayTuneKey:
        ldy     #1
:       sty     tabort
        sta     tptr
        stx     tptr+1
        ldy     #0
@n:     lda     (tptr),y
        sta     t0
        iny
        lda     (tptr),y
        beq     @end
        tax
        iny
        sty     tidx
        lda     tabort
        beq     :+
        stx     nlen
        jsr     Random
        jsr     ReadKeys
        and     #$10
        bne     @key
        ldx     nlen
:       lda     t0
        jsr     PlayNote
        ldy     tidx
        jmp     @n
@end:   clc
        rts
@key:   sec
        rts

; Y clicks at random intervals (A: the mask of the delay, 5 cycles a step)
Noise:
        sta     nmask
@l:     jsr     Random
        and     nmask
        tax
        inx
@d:     dex
        bne     @d
        lda     SPK
        dey
        bne     @l
        rts

Splash:                             ; water: a burst of noise
        lda     #$7F
        ldy     #70
        jmp     Noise

EelWarn:                            ; an eel: a falling glide
        lda     #14
        sta     t1
@g:     lda     t1
        ldy     #10
        jsr     Tone
        lda     t1
        clc
        adc     #4
        sta     t1
        cmp     #62
        bcc     @g
        rts

SndDie:                             ; stung: a zap, then a falling sweep
        lda     #$1F
        ldy     #120
        jsr     Noise
        lda     #10
        sta     t1
@n:     lda     t1
        ldy     #14
        jsr     Tone
        lda     t1
        clc
        adc     #3
        sta     t1
        cmp     #90
        bcc     @n
        rts

; --- keys, pacing, random numbers, unpacking ------------------------------------------------------
ReadKeys:
        lda     keys
        sta     oldKeys
        lda     #0
        sta     keys
        ldx     #5
@k:     lda     KeyRow,x
        sta     KBOUT
        lda     KBIN
        lsr
        bcc     :+
        lda     KeyBit,x
        ora     keys
        sta     keys
:       dex
        bpl     @k
        lda     keys
        rts
KeyRow:     .byte   $40, $20, $08, $10, $04, $80    ; UP, DOWN, LEFT, RIGHT, SPACE, RETURN
KeyBit:     .byte   $01, $02, $04, $08, $10, $20

; the frames' pace: a wait for the hose rows not drawn (each ~90 cycles), so that every frame
; costs about the same
Pace:
        lda     #DIVER_YMAX + 1
        sec
        sbc     hoseEnd
        tax
        beq     @done
:       ldy     #16
@d:     dey
        bne     @d
        dex
        bne     :-
@done:  rts

Random:                             ; 16-bit Galois LFSR; A = the low byte
        lsr     rnd+1
        ror     rnd
        bcc     :+
        lda     rnd+1
        eor     #$B4
        sta     rnd+1
:       lda     rnd
        rts

; unpack (tools/lz.py format) from A/X (low, high) to the page at Y * 256
Unpack:
        sta     src
        stx     src+1
        sty     dst+1
        lda     #0
        sta     dst
        ldy     #0
@group: lda     (src),y
        sta     flags
        jsr     @next
        lda     #8
        sta     count
@item:  lsr     flags
        bcs     @match
        lda     (src),y
        sta     (dst),y
        jsr     @next
        jsr     @out
        jmp     @done
@match: lda     (src),y             ; distance (low), then distance high << 4 | length - 3
        sta     mptr
        jsr     @next
        lda     (src),y
        jsr     @next
        pha
        lsr
        lsr
        lsr
        lsr
        sta     mptr+1
        ora     mptr
        bne     :+
        pla                         ; distance 0: the end
        rts
:       sec
        lda     dst
        sbc     mptr
        sta     mptr
        lda     dst+1
        sbc     mptr+1
        sta     mptr+1
        pla
        and     #$0F
        clc
        adc     #3
        tax
@copy:  lda     (mptr),y
        sta     (dst),y
        inc     mptr
        bne     :+
        inc     mptr+1
:       jsr     @out
        dex
        bne     @copy
@done:  dec     count
        bne     @item
        beq     @group
@next:  inc     src
        bne     :+
        inc     src+1
:       rts
@out:   inc     dst
        bne     :+
        inc     dst+1
:       rts

        .segment "RODATA"

        .include "gfx.inc"
        .include "snd.inc"
SceneLz:    .incbin "build/scene.lz"
TitleLz:    .incbin "build/title.lz"
