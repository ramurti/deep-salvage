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
        .import __HIGH_LOAD__, __HIGH_RUN__, __HIGH_SIZE__

KBOUT       = $C000         ; keyboard: row select
KBIN        = $C010         ; keyboard: columns (bit 0: column 0, 1 = down)
CTRL_OFF    = $C05E         ; CTRL off / on bit 0 of KBIN
CTRL_ON     = $C05F
SPK         = $C030         ; speaker: toggles on every access
VCOLOR      = $C050
RAMHI       = $C05B         ; RAM at $C100-$FFFF (the 64K model): our data at $C200-$DFFF,
BGPAGE      = $E0           ; and the place's clean background at $E000-$FFFF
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
SHARK_PATROL = 146          ; the shark's depth when it isn't hunting
SHARK_YMAX  = 166
BONUS_TIME  = 600           ; ticks of the pearl bonus (~22 s)
OY_CYCLE    = 90            ; an oyster: open OPEN_T of every OY_CYCLE ticks
OPEN_T      = 40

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
chestY      = $44           ; NUM_CHESTS
place       = $48           ; the place (PLACES in tools/mkgfx.py; PL_BONUS the pearl bonus)
sub         = $49           ; the round in the place: 0, 1 (play), 2 (bonus)
loop        = $4A           ; times around all the places
phFlags     = $4B           ; the place's flags: 1 eel, 2 night, 4 shark, 8 bonus
round       = $4C
stageNew    = $4D           ; a new place: its tune at GET READY
sharkX      = $4E
sharkY      = $4F
sharkDir    = $50           ; 0 right, 1 left
bubY        = $51           ; 6: the vents' bubbles
nVent       = $57
ventS       = $58
solS        = $59           ; the place's solids and slow zones (index, count)
solN        = $5A
zoneS       = $5B
zoneN       = $5C
oyT         = $5D           ; NUM_CHESTS: the oysters' clocks
bonusT      = $61           ; 2 bytes: the bonus's ticks left
hot         = $63           ; the diver in hot water (a vent)
ox          = $64
oy          = $65
pearls      = $66
ri          = $67           ; HitSolids/HitZones
rn          = $68
savex       = $69
ri2         = $6A           ; Vents
rn2         = $6B
cheatN      = $6C           ; CTRL+N: never die (the places go on as usual)
cheatL      = $6D           ; CTRL+L: infinite divers, and the place repeats (practice)
cheatPrev   = $6E           ; the cheat keys held at the last look (bit 0 N, bit 1 L)
cheatNew    = $6F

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
bp          = $CC           ; 2 bytes: the background copy's row
stStep      = $D0           ; the story: the step in the line (0-10)
stTail      = $D1           ; steps after the last line
stR         = $D2           ; the row being built: 0-6 a row of the letters, $80/$81 the accents'
stPos         = $D3           ;  rows, $C0/$C1 the cedillas'; the dot's pair; the line's length;
stLen       = $D4           ;  the index in the line
stJ         = $D5

; --- RAM ---------------------------------------------------------------------------------------
HoseX       = $0800         ; 192: the hose's pair on each row (this tick)
HoseCol     = $0900         ; 2 x 192 ($0900, $0A00): per page, the byte column drawn on each row
HoseLast    = $0B00         ; 2: per page, the hose's end row drawn
ECnt        = $0B02         ; 2: per page, rectangles to erase
ERow        = $0B10         ; 2 x 24 each: per page (page 1 at + 24)
EH          = $0B40
ECol        = $0B70
EW          = $0BA0
HudShadow   = $0BD0         ; 2 x 8: per page, the score, level and lives it shows
StBuf       = $0C00         ; 40: a row of the story
E_MAX       = 24

        .segment "CODE"

Start:
        sei
        cld
        ldx     #$FF
        txs
        sta     CTRL_OFF            ; (CTRL not on the columns: it would look like the arrows)
        lda     #0
        sta     cheatN
        sta     cheatL
        sta     cheatPrev
        sta     RAMHI               ; the RAM under the ROM, and our data there (from the file's
        lda     #<__HIGH_LOAD__     ; end, past $A000: before page 2 is used)
        sta     src
        lda     #>__HIGH_LOAD__
        sta     src+1
        lda     #<__HIGH_RUN__
        sta     dst
        lda     #>__HIGH_RUN__
        sta     dst+1
        ldx     #>(__HIGH_SIZE__ + 255)
        ldy     #0
:       lda     (src),y
        sta     (dst),y
        iny
        bne     :-
        inc     src+1
        inc     dst+1
        dex
        bne     :-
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
        jsr     Story               ; the story rolls up; SPACE starts the game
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
        lda     #0
        sta     score
        sta     score+1
        sta     score+2
        sta     round
        sta     stageNew
        lda     #LIVES
        sta     lives
        lda     #1
        sta     level
        lda     #$FF                ; (no place yet: SetScene)
        sta     place
        lda     #61
        sta     boatX
        lda     #1
        sta     backPage            ; draw on page 2 first (page 1 shown)
        jsr     NewRound
        lda     #0                  ; (the first place: the plain ready tune)
        sta     stageNew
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

; the place's scene: unpacked to the background copy (BGPAGE), copied to both hi-res pages, the
; labels on both; nothing drawn on them yet
SetScene:
        ldx     place
        lda     PhSceneLo,x
        pha
        lda     PhSceneHi,x
        tax
        pla
        ldy     #BGPAGE
        jsr     Unpack
        ldy     #$20
        jsr     CopyBg
        ldy     #$A0
        jsr     CopyBg
        lda     #$00
        sta     pageBit
        jsr     Labels
        lda     #$80
        sta     pageBit
        jsr     Labels
        lda     #0
        sta     ECnt
        sta     ECnt+1
        lda     #$FF                ; (the HUD drawn again on both pages)
        ldx     #15
:       sta     HudShadow,x
        dex
        bpl     :-
        lda     #HOSE_TOP
        sta     HoseLast
        sta     HoseLast+1
        rts

CopyBg: sty     dst+1               ; the background copy to the page at Y * 256
        lda     #0
        sta     dst
        sta     src
        lda     #BGPAGE
        sta     src+1
        ldx     #32
        ldy     #0
:       lda     (src),y
        sta     (dst),y
        iny
        bne     :-
        inc     src+1
        inc     dst+1
        dex
        bne     :-
        rts

; a round: round mod 18 gives the place and the sub-round (0, 1: play; 2: the pearl bonus after
; the place's two levels); round / 18 is the loop (harder each time around)
NewRound:
        lda     round
        ldy     #0
@m:     cmp     #18
        bcc     @k
        sbc     #18
        iny
        bne     @m
@k:     sty     loop
        tax
        lda     RoundSub,x
        sta     sub
        lda     RoundPlace,x
        cmp     place
        beq     @same
        sta     place
        jsr     SetScene
        lda     #1
        sta     stageNew
@same:  ldx     place
        lda     PhFlags,x
        sta     phFlags
        lda     PhSolS,x
        sta     solS
        lda     PhSolN,x
        sta     solN
        lda     PhZoneS,x
        sta     zoneS
        lda     PhZoneN,x
        sta     zoneN
        lda     PhVentS,x
        sta     ventS
        lda     PhVentN,x
        sta     nVent
        txa                         ; the chests (or the oysters): the place's spots
        asl
        asl
        sta     t1
        ldx     #NUM_CHESTS - 1
@c:     txa
        clc
        adc     t1
        tay
        jsr     Random
        and     PhChestJ,y
        clc
        adc     PhChestX,y
        sta     chestX,x
        lda     PhChestY,y
        sta     chestY,x
        lda     #1
        sta     chestOn,x
        lda     OyStart,x
        sta     oyT,x
        dex
        bpl     @c
        lda     #0
        sta     pearls
        lda     #<BONUS_TIME
        sta     bonusT
        lda     #>BONUS_TIME
        sta     bonusT+1
        lda     phFlags             ; the jellyfish: the place's, + the sub-round, + the loop
        and     #8
        beq     :+
        lda     #0
        beq     @nj
:       ldx     place
        lda     PhJelly,x
        clc
        adc     sub
        adc     loop
        cmp     #MAX_JELLY + 1
        bcc     @nj
        lda     #MAX_JELLY
@nj:    sta     nJelly
        ldx     #MAX_JELLY - 1
@j:     ldy     #10                 ; (a few tries: not in the kelp)
@try:   jsr     JellyPlace
        jsr     JellyBox
        jsr     HitWalls
        bcc     @ok
        dey
        bne     @try
@ok:    jsr     Random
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
        lda     #0                  ; no eel for a while; the shark at its depth; the bubbles
        sta     eelOn
        sta     sharkX
        sta     sharkDir
        lda     #150
        sta     eelTimer
        lda     #SHARK_PATROL
        sta     sharkY
        ldx     #5
:       txa
        asl
        asl
        asl
        asl
        clc
        adc     #64
        sta     bubY,x
        dex
        bpl     :-
        ldx     level               ; the level's speeds and current
        cpx     #8
        bcc     :+
        ldx     #8
:       lda     EelSpeedTab,x
        sta     eelSpeed
        lda     JellyRateTab,x
        ldy     loop                ; (from the second loop on: fast jellyfish)
        beq     :+
        lda     #0
:       sta     jellyRate
        lda     CurRateTab,x
        sta     curRate
        lda     CurDirTab,x
        sta     curDir
        lda     phFlags             ; (no current in the bonus)
        and     #8
        beq     NewLife
        lda     #0
        sta     curRate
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
        sta     hot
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
        lda     phFlags             ; (in the bonus: the bar shows the time)
        and     #8
        beq     :+
        lda     #BONUS_TIME / 11
        sta     air
:       lda     #ST_READY
        sta     state
        lda     #60
        sta     timer
        lda     place
        clc
        adc     #MSG_PLACE
        sta     msg
        ldx     nJelly              ; jellyfish near the surface go deeper: a new diver must not
        beq     @nj                 ; start on one (it was stung at once, diver after diver)
        dex
@jl:    lda     jy,x
        cmp     #SEA_TOP + 42
        bcs     @jn
        ldy     #20
@jt:    jsr     JellyPlace
        lda     jy,x
        cmp     #SEA_TOP + 42
        bcc     @jt2
        jsr     JellyBox
        jsr     HitWalls
        bcc     @jn
@jt2:   dey
        bne     @jt
        lda     #120
        sta     jy,x
@jn:    dex
        bpl     @jl
@nj:    jsr     Hose
        rts

; jellyfish X at a random place (x 0..JELLY_XMAX, y 60..154); X and Y kept
JellyPlace:
        jsr     Random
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
        rts

JellyBox:                           ; box a = jellyfish X
        lda     jx,x
        sta     ax
        lda     jy,x
        sta     ay
        lda     #JELLY_W
        sta     aw
        lda     #JELLY_H
        sta     ah
        rts

; carry set when box a overlaps one of the place's solids / slow zones (X and Y kept)
HitSolids:
        stx     savex
        lda     solS
        sta     ri
        lda     solN
        beq     @no
        sta     rn
@l:     ldx     ri
        lda     SolX,x
        sta     bx
        lda     SolY,x
        sta     by
        lda     SolW,x
        sta     bw
        lda     SolH,x
        sta     bh
        jsr     Overlap
        bcs     @yes
        inc     ri
        dec     rn
        bne     @l
@no:    clc
@yes:   ldx     savex
        rts

HitWalls:                           ; zones or solids (jellyfish keep out of both)
        jsr     HitZones
        bcs     :+
        jmp     HitSolids
:       rts

HitZones:
        stx     savex
        lda     zoneS
        sta     ri
        lda     zoneN
        beq     @no
        sta     rn
@l:     ldx     ri
        lda     ZoneX,x
        sta     bx
        lda     ZoneY,x
        sta     by
        lda     ZoneW,x
        sta     bw
        lda     ZoneH,x
        sta     bh
        jsr     Overlap
        bcs     @yes
        inc     ri
        dec     rn
        bne     @l
@no:    clc
@yes:   ldx     savex
        rts

ChestBase:
DriftTab:   .byte   0, 1, $FF, 0
OyStart:    .byte   0, 22, 45, 67
; the rounds: place and sub-round (0, 1: play, 2: the pearl bonus)
RoundPlace: .byte   0, 0, PL_BONUS, 1, 1, PL_BONUS, 2, 2, PL_BONUS, 3, 3, PL_BONUS, 4, 4, PL_BONUS, 5, 5, PL_BONUS
RoundSub:   .byte   0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2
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
        bne     :+
        jmp     Play
:       cmp     #ST_READY
        bne     @notRdy
        lda     timer
        cmp     #55                 ; (the message is on the screen by now)
        bne     @rdy
        lda     stageNew            ; a new place: its celebration; else the ready fanfare
        beq     @fan
        lda     #0
        sta     stageNew
        lda     #<TuneStage
        ldx     #>TuneStage
        jsr     PlayTune
        jmp     @rdy
@fan:   lda     #<TuneReady
        ldx     #>TuneReady
        jsr     PlayTune
@rdy:   lda     timer
        bne     @done
        lda     #ST_PLAY
        sta     state
        lda     #0
        sta     msg
@done:  rts
@notRdy: cmp    #ST_DYING
        bne     :+
        lda     timer
        bne     @done
        lda     cheatL              ; CTRL+L: the divers never run out
        bne     @life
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
        lda     sub                 ; the next round (the level counts the played ones)
        cmp     #2
        beq     :+
        inc     level
:       lda     sub                 ; after the pearl bonus: an extra diver (up to 9)
        cmp     #2
        bne     :+
        lda     lives
        cmp     #9
        bcs     :+
        inc     lives
:       lda     cheatL              ; CTRL+L: the place again (its two levels, no bonus)
        beq     @adv
        lda     sub
        beq     @adv
        dec     round               ; (from its second level: back to its first;
        lda     sub                 ;  from the bonus: back to the place's first level)
        cmp     #2
        bne     :+
        dec     round
:       jmp     NewRound
@adv:   inc     round
        jmp     NewRound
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
        lda     phFlags
        and     #8
        beq     :+
        jmp     Bonus
:       jsr     MoveJellies
        jsr     MoveEel
        jsr     MoveShark
        jsr     Bubbles
        jsr     Pinch
        jsr     Air
        lda     state
        cmp     #ST_PLAY
        bne     :+
        jsr     Chests
        jsr     Stings
:       rts

MoveDiver:
        lda     #0
        sta     hot
        jsr     DiverBox            ; in the kelp: no swimming on odd ticks
        jsr     HitZones
        bcc     @swim
        lda     frame
        and     #1
        bne     @drift
@swim:  lda     dy
        sta     oy
        lda     keys
        lsr                         ; up
        bcc     :+
        dec     dy
        dec     dy
:       lsr                         ; down
        bcc     :+
        inc     dy
        inc     dy
:       jsr     ClampY
        jsr     BackY
        lda     dx
        sta     ox
        lda     keys
        and     #4                  ; left
        beq     :+
        dec     dx
:       lda     keys
        and     #8                  ; right
        beq     :+
        inc     dx
:       jsr     ClampX
        jsr     BackX
@drift: lda     dy                  ; the current, underwater
        cmp     #SEA_TOP + 1
        bcc     @vent
        lda     curRate
        beq     @vent
        lda     frame
:       sec                         ; frame mod curRate = 0
        sbc     curRate
        bcs     :-
        adc     curRate
        bne     @vent
        lda     dx
        sta     ox
        clc
        adc     curDir
        sta     dx
        jsr     ClampX
        jsr     BackX
@vent:  jsr     Vents
        ldx     #0                  ; a splash when diving in or coming up
        lda     dy
        cmp     #SEA_TOP
        bne     :+
        inx
:       cpx     lastSurf
        beq     :+
        stx     lastSurf
        jsr     Splash
:       rts

ClampY:
        lda     dy                  ; (rows go past 127: no sign test)
        cmp     #SEA_TOP
        bcs     :+
        lda     #SEA_TOP
:       cmp     #DIVER_YMAX + 1
        bcc     :+
        lda     #DIVER_YMAX
:       sta     dy
        rts

ClampX:
        lda     dx                  ; on the screen
        cmp     #$F0
        bcc     :+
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
:       rts

BackY:                              ; in a solid: back to oy
        jsr     DiverBox
        jsr     HitSolids
        bcc     :+
        lda     oy
        sta     dy
:       rts

BackX:                              ; in a solid: back to ox
        jsr     DiverBox
        jsr     HitSolids
        bcc     :+
        lda     ox
        sta     dx
:       rts

; the vents: above each one an updraft (the diver pushed up a row a tick), just above the floor
; the hot water (the air goes fast: hot)
Vents:
        lda     nVent
        beq     @done
        sta     rn2
        lda     ventS
        sta     ri2
@v:     ldx     ri2
        lda     VentX,x
        sec
        sbc     #4
        sta     bx
        lda     #9
        sta     bw
        lda     #60
        sta     by
        lda     #116
        sta     bh
        jsr     DiverBox
        jsr     Overlap
        bcc     @next
        lda     dy
        sta     oy
        dec     dy
        jsr     ClampY
        jsr     BackY
        ldx     ri2
        lda     VentX,x
        sec
        sbc     #3
        sta     bx
        lda     #7
        sta     bw
        lda     #160
        sta     by
        lda     #16
        sta     bh
        jsr     DiverBox
        jsr     Overlap
        bcc     @next
        lda     #1
        sta     hot
@next:  inc     ri2
        dec     rn2
        bne     @v
@done:  rts

; the shark: patrols near the floor; while you carry a chest it comes after you
MoveShark:
        lda     phFlags
        and     #4
        bne     :+
        rts
:       lda     carry
        beq     @patrol
        lda     dx                  ; after the diver: x to dx - 7, y to dy + 3
        sec
        sbc     #7
        bcs     :+
        lda     #0
:       cmp     #SHARK_XMAX + 1
        bcc     :+
        lda     #SHARK_XMAX
:       cmp     sharkX
        beq     @y
        bcc     @l
        inc     sharkX
        lda     #0
        sta     sharkDir
        beq     @y
@l:     dec     sharkX
        lda     #1
        sta     sharkDir
@y:     lda     dy
        clc
        adc     #3
        cmp     #44
        bcs     :+
        lda     #44
:       cmp     #SHARK_YMAX + 1
        bcc     :+
        lda     #SHARK_YMAX
:       cmp     sharkY
        beq     @done
        bcc     @up
        inc     sharkY
        rts
@up:    dec     sharkY
@done:  rts
@patrol: lda    sharkY              ; back to its depth, side to side
        cmp     #SHARK_PATROL
        beq     @px
        bcc     :+
        dec     sharkY
        jmp     @px
:       inc     sharkY
@px:    lda     frame
        and     #1
        bne     @done
        lda     sharkDir
        bne     @pl
        inc     sharkX
        lda     sharkX
        cmp     #SHARK_XMAX
        bcc     @done
        lda     #1
        sta     sharkDir
        rts
@pl:    dec     sharkX
        bne     @done
        lda     #0
        sta     sharkDir
        rts

Bubbles:                            ; two bubbles per vent, rising
        lda     nVent
        beq     @done
        asl
        tax
        dex
@b:     lda     bubY,x
        sec
        sbc     #2
        cmp     #62
        bcs     :+
        lda     #168
:       sta     bubY,x
        dex
        bpl     @b
@done:  rts

; the pearl bonus: the oysters open and close; a pearl when you touch an open one; the bar is the
; time left
Bonus:
        ldx     #NUM_CHESTS - 1
@t:     inc     oyT,x
        lda     oyT,x
        cmp     #OY_CYCLE
        bcc     :+
        lda     #0
        sta     oyT,x
:       dex
        bpl     @t
        lda     bonusT
        bne     :+
        dec     bonusT+1
:       dec     bonusT
        lda     bonusT
        ora     bonusT+1
        beq     @timeup
        lda     bonusT
        sta     dvd
        lda     bonusT+1
        sta     dvd+1
        lda     #11
        sta     n
        jsr     Div16
        lda     dvd
        sta     air
        jsr     DiverBox
        ldx     #NUM_CHESTS - 1
@p:     lda     chestOn,x
        beq     @pn
        lda     oyT,x
        cmp     #OPEN_T
        bcs     @pn
        lda     chestX,x
        sta     bx
        lda     chestY,x
        sta     by
        lda     #OYSTER_W
        sta     bw
        lda     #OYSTER_H
        sta     bh
        jsr     Overlap
        bcc     @pn
        lda     #0
        sta     chestOn,x
        inc     pearls
        stx     loopI
        lda     #$05                ; 500 points
        jsr     AddHundreds
        lda     #<TunePearl
        ldx     #>TunePearl
        jsr     PlayTune
        ldx     loopI
@pn:    dex
        bpl     @p
        lda     pearls
        cmp     #NUM_CHESTS
        bne     @done
        lda     #$10                ; all four: 1000 more
        jsr     AddHundreds
        lda     #MSG_PERFECT
        bne     @end
@timeup: lda    #MSG_TIMEUP
@end:   sta     msg
        lda     #ST_CLEAR
        sta     state
        lda     #90
        sta     timer
@done:  rts

AddHundreds:                        ; A (BCD) hundreds to the score
        sed
        clc
        adc     score+1
        sta     score+1
        lda     score
        adc     #0
        sta     score
        cld
        rts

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
        sta     oy
        clc
        adc     jvy,x
        sta     jy,x
        jsr     JellyBox            ; (into the kelp or the wreck: back, and the other way)
        jsr     HitWalls
        bcc     :+
        lda     oy
        sta     jy,x
        lda     #0
        sec
        sbc     jvy,x
        sta     jvy,x
:       lda     jy,x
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
        sta     ax                  ; and away from the kelp
        lda     jy,x
        sta     ay
        lda     #JELLY_W
        sta     aw
        lda     #JELLY_H
        sta     ah
        jsr     HitWalls
        bcs     @turn
        lda     ax
        sta     jx,x
        jmp     @next
@turn:  lda     #0
        sec
        sbc     jvx,x
        sta     jvx,x
@next:  dex
        bpl     @j
@anim:  rts

MoveEel:
        lda     phFlags             ; (not in every place)
        and     #1
        bne     :+
        rts
:       lda     eelOn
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
        beq     @no2
        lda     eelX
        sta     bx
        lda     eelY
        sta     by
        lda     #EEL_W
        sta     bw
        lda     #EEL_H
        sta     bh
        jsr     OnHose
        bcs     @yes
@no2:   lda     phFlags             ; the shark
        and     #4
        beq     @sol
        lda     sharkX
        sta     bx
        lda     sharkY
        clc
        adc     #2
        sta     by
        lda     #SHARK_W
        sta     bw
        lda     #5
        sta     bh
        jsr     OnHose
        bcs     @yes
@sol:   lda     solN                ; the wreck
        beq     @no
        sta     rn
        lda     solS
        sta     ri
@s:     ldx     ri
        lda     SolX,x
        sta     bx
        lda     SolY,x
        sta     by
        lda     SolW,x
        sta     bw
        lda     SolH,x
        sta     bh
        jsr     OnHose
        bcs     @yes
        inc     ri
        dec     rn
        bne     @s
        beq     @no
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
@under: lda     pinched             ; pinched or in hot water: a unit every other tick
        ora     hot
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
        lda     chestY,x
        sta     by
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
@done:  lda     phFlags             ; the shark's jaws
        and     #4
        beq     @end
        lda     sharkX
        clc
        adc     #2
        sta     bx
        lda     sharkY
        clc
        adc     #2
        sta     by
        lda     #SHARK_W - 4
        sta     bw
        lda     #5
        sta     bh
        jsr     Overlap
        bcs     Die
@end:   rts

Die:
        lda     cheatN              ; CTRL+N: no dying (the air kept above 0)
        beq     :+
        lda     air
        bne     @r
        inc     air
@r:     rts
:       lda     #ST_DYING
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

Bank:                               ; a chest: 100 points x the level (up to 9)
        lda     level
        cmp     #10
        bcc     :+
        lda     #9
:       jmp     AddHundreds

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
        lda     phFlags
        and     #8
        bne     @oys
        ldx     #NUM_CHESTS - 1     ; the chests on the floor
@c:     lda     chestOn,x
        cmp     #1
        bne     @cn
        lda     phFlags             ; at night: seen only near the diver's lamp
        and     #2
        beq     @show
        lda     chestX,x
        sec
        sbc     dx
        bcs     :+
        eor     #$FF
        adc     #1
:       cmp     #20
        bcs     @cn
        lda     chestY,x
        sec
        sbc     dy
        cmp     #56
        bcs     @cn
@show:  stx     loopI
        lda     chestY,x
        tay
        lda     chestX,x
        tax
        lda     #SPR_CHEST
        jsr     DrawSpr
        ldx     loopI
@cn:    dex
        bpl     @c
        jmp     @jel
@oys:   ldx     #NUM_CHESTS - 1     ; the oysters: closed, open with the pearl, open empty
@o:     stx     loopI
        lda     oyT,x
        cmp     #OPEN_T
        lda     #SPR_OYSTERC
        bcs     :+
        lda     chestOn,x
        beq     @emp
        lda     #SPR_OYSTERO
        bne     :+
@emp:   lda     #SPR_OYSTERE
:       pha
        lda     chestY,x
        tay
        lda     chestX,x
        tax
        pla
        jsr     DrawSpr
        ldx     loopI
        dex
        bpl     @o
@jel:   ldx     nJelly              ; the jellyfish
        dex
        bmi     @eel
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
@eel:   lda     eelOn               ; the eel
        beq     @shark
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
@shark: lda     phFlags             ; the shark
        and     #4
        beq     @bub
        lda     frame
        lsr
        lsr
        lsr
        and     #1
        ldx     sharkDir
        beq     :+
        clc
        adc     #SPR_SHARKL1 - SPR_SHARKR1
:       clc
        adc     #SPR_SHARKR1
        ldx     sharkX
        ldy     sharkY
        jsr     DrawSpr
@bub:   lda     nVent               ; the vents' bubbles, wobbling
        beq     @boat
        asl
        tax
        dex
@bb:    stx     loopI
        txa
        lsr
        clc
        adc     ventS
        tay
        lda     bubY,x
        lsr
        lsr
        lsr
        and     #1
        clc
        adc     VentX,y
        sec
        sbc     #1
        tax
        ldy     loopI
        lda     bubY,y
        tay
        lda     #SPR_BUBBLE
        jsr     DrawSpr
        ldx     loopI
        dex
        bpl     @bb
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
        lda     EOff,x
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
@hose:  ldx     backPage            ; the hose: the background back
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
        sta     bp
        lda     LineHi,x
        ora     pageBit
        sta     ptr+1
        lda     LineHi,x
        clc
        adc     #BGPAGE - $20
        sta     bp+1
        txa
        tay
        lda     (mptr),y            ; the column drawn on this row (at most 38: col + 1 is safe)
        tay
        lda     (bp),y
        sta     (ptr),y
        iny
        lda     (bp),y
        sta     (ptr),y
        inx
        bne     @h
@done:  rts

HoseColHi:  .byte   >HoseCol, >(HoseCol + $100)
EOff:       .byte   0, E_MAX

; rows row .. row + A - 1, bytes col .. col + n - 1: the place's background back (BGPAGE)
EraseRect:
        sta     t0
@row:   ldx     row
        lda     LineLo,x            ; ptr = the row + col (LineLo + 39 never carries)
        clc
        adc     col
        sta     ptr
        sta     bp
        lda     LineHi,x
        ora     pageBit
        sta     ptr+1
        lda     LineHi,x
        clc
        adc     #BGPAGE - $20
        sta     bp+1
        ldy     #0
@c:     lda     (bp),y
        sta     (ptr),y
        iny
        cpy     n
        bne     @c
        inc     row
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
        cmp     #E_MAX
        bcs     :+
        inc     ECnt,x
        clc
        adc     EOff,x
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
MSG_CLEAR   = 1
MSG_OVER    = 2
MSG_PERFECT = 3
MSG_TIMEUP  = 4
MSG_PLACE   = 5             ; + the place: its name
MSG_ROW     = 100
Message:
        ldx     msg
        beq     @done
        cpx     #MSG_PLACE
        bcc     :+
        lda     PhNameLo-MSG_PLACE,x    ; a place's name
        sta     strp
        lda     PhNameHi-MSG_PLACE,x
        sta     strp+1
        lda     PhNameCol-MSG_PLACE,x
        sta     t0
        jmp     @rect
:       lda     MsgLo-1,x
        sta     strp
        lda     MsgHi-1,x
        sta     strp+1
        lda     MsgCol-1,x
        sta     t0
@rect:
        ldx     backPage            ; its rectangle
        lda     ECnt,x
        cmp     #E_MAX
        bcs     @print
        inc     ECnt,x
        clc
        adc     EOff,x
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

MsgLo:  .byte   <StrClear, <StrOver, <StrPerfect, <StrTimeUp
MsgHi:  .byte   >StrClear, >StrOver, >StrPerfect, >StrTimeUp
MsgCol: .byte   20 - 10, 20 - 9, 20 - 8, 20 - 7      ; 20 - the length

StrScore:   .asciiz "SCORE"
StrLevel:   .asciiz "LEVEL"
StrAir:     .asciiz "AIR"
StrDivers:  .asciiz "DIVERS"
StrPerfect: .asciiz "PERFECT!"
StrTimeUp:  .asciiz "TIME UP"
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
@air:   lda     cheatL              ; the cheats' mark: N, L or ! (both), between the score
        asl                         ; and LEVEL
        ora     cheatN
        ldx     backPage
        ldy     HudOff,x
        cmp     HudShadow+6,y
        beq     @bar
        sta     HudShadow+6,y
        tax
        lda     CheatChar,x
        ldx     #24
        ldy     #2
        jsr     PrintChar
@bar:   ; the air bar: rows 12-16, bytes 7-22 (air pairs = 2 * air pixels), blinking when low;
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
CheatChar:  .byte   " NL!"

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

;  --- the story: it rolls up in blue on black (page 1), a line at a time (tools/mkstory.py) ---------
ST_STEPS    = 11                ; a line: 11 steps of 2 rows
Story:
        lda     #$20                ; page 1 black
        sta     dst+1
        lda     #0
        sta     dst
        sta     pageBit
        sta     stStep
        sta     stTail
        ldx     #32
        tay
:       sta     (dst),y
        iny
        bne     :-
        inc     dst+1
        dex
        bne     :-
        sta     PAGE1
        lda     #<StoryText
        sta     strp
        lda     #>StoryText
        sta     strp+1
@rel:   jsr     ReadKeys            ; (SPACE released first)
        and     #$10
        bne     @rel
@step:  jsr     ScrollUp2
        ldy     #0
        lda     (strp),y
        cmp     #$FF
        beq     @tail
        jsr     StoryRows           ; the line's next two rows, at the bottom
        inc     stStep
        lda     stStep
        cmp     #ST_STEPS
        bcc     @key
        lda     #0
        sta     stStep
        ldy     #1                  ; the next line: 2 + its length further
        lda     (strp),y
        clc
        adc     #2
        adc     strp
        sta     strp
        bcc     @key
        inc     strp+1
        bne     @key
@tail:  jsr     BlankRows           ; after the last line: on until it sits in the middle
        inc     stTail
        lda     stTail
        cmp     #20
        bcs     @wait
@key:   jsr     ReadKeys
        and     #$10
        beq     @step
        rts
@wait:  jsr     ReadKeys
        and     #$10
        beq     @wait
        rts

ScrollUp2:                          ; page 1: rows 2-191 to 0-189
        ldx     #0
@r:     lda     LineLo+2,x
        sta     src
        lda     LineHi+2,x
        sta     src+1
        lda     LineLo,x
        sta     dst
        lda     LineHi,x
        sta     dst+1
        ldy     #39
:       lda     (src),y
        sta     (dst),y
        dey
        bpl     :-
        inx
        cpx     #190
        bne     @r
        rts

StoryRows:                          ; rows 190 and 191 for step stStep of the line
        lda     stStep
        beq     BlankRows
        cmp     #ST_STEPS - 1
        beq     BlankRows
        cmp     #1
        beq     @acc
        cmp     #ST_STEPS - 2
        beq     @ced
        sec
        sbc     #2
        sta     stR
        jsr     BuildRow
        ldx     #190
        jsr     PutRow
        ldx     #191
        jmp     PutRow
@acc:   lda     #$80
        bne     :+
@ced:   lda     #$C0
:       sta     stR
        jsr     BuildRow
        ldx     #190
        jsr     PutRow
        inc     stR
        jsr     BuildRow
        ldx     #191
        jmp     PutRow

BlankRows:
        ldx     #39
        lda     #0
:       sta     StBuf,x
        dex
        bpl     :-
        ldx     #190
        jsr     PutRow
        ldx     #191
PutRow: jsr     RowPtr              ; StBuf to row X (page 1)
        ldy     #39
:       lda     StBuf,y
        sta     (ptr),y
        dey
        bpl     :-
        rts

; StBuf = row stR of the line at strp, in blue dots (each dot: a pair's right pixel)
BuildRow:
        ldx     #39
        lda     #0
:       sta     StBuf,x
        dex
        bpl     :-
        ldy     #1
        lda     (strp),y
        sta     stLen
        beq     @done
        dey
        lda     (strp),y
        sta     stPos
        lda     #2
        sta     stJ
@ch:    ldy     stJ
        lda     (strp),y
        tax                         ; the character's code
        lda     stR
        bmi     @mark
        tay                         ; a row of the letter
        lda     StGLo,y
        sta     gp
        lda     StGHi,y
        sta     gp+1
        txa
        tay
        lda     (gp),y
        jmp     @dots
@mark:  lda     StAcc,x             ; an accent's row: above (ids 1-4) or the cedilla (5) below
        beq     @next
        bit     stR
        bvs     @below
        cmp     #5
        beq     @next
        bne     @m
@below: cmp     #5
        bne     @next
@m:     asl
        sta     t0
        lda     stR
        and     #1
        ora     t0
        tay
        lda     StMark,y
@dots:  beq     @next
        sta     t1
        lda     #0
        sta     t0
@d:     ldy     t0
        lda     t1
        and     DotMask,y
        beq     @nd
        tya
        clc
        adc     stPos
        tax
        ldy     StBCol,x
        lda     StBBit,x
        ora     StBuf,y
        sta     StBuf,y
@nd:    inc     t0
        lda     t0
        cmp     #5
        bne     @d
@next:  lda     stPos
        clc
        adc     #6
        sta     stPos
        inc     stJ
        dec     stLen
        bne     @ch
@done:  rts

DotMask:    .byte   $10, $08, $04, $02, $01
StGLo:      .byte   <StG0, <StG1, <StG2, <StG3, <StG4, <StG5, <StG6
StGHi:      .byte   >StG0, >StG1, >StG2, >StG3, >StG4, >StG5, >StG6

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
        jsr     Cheats
        lda     keys
        rts

; CTRL+N and CTRL+L: each switches its cheat on or off when pressed (a high blip: on, low: off)
Cheats:
        sta     CTRL_ON             ; CTRL on bit 0 of KBIN (no row selected)
        lda     #0
        sta     KBOUT
        lda     KBIN
        sta     CTRL_OFF
        and     #1
        beq     @none
        ldy     #0
        lda     #$80                ; N: row 7, column 1
        sta     KBOUT
        lda     KBIN
        and     #$02
        beq     :+
        iny
:       lda     #$40                ; L: row 6, column 4
        sta     KBOUT
        lda     KBIN
        and     #$10
        beq     :+
        iny
        iny
:       lda     cheatPrev           ; newly pressed: held now, not before
        eor     #$FF
        sty     cheatPrev
        and     cheatPrev
        sta     cheatNew
        lsr
        bcc     :+
        lda     cheatN
        eor     #1
        sta     cheatN
        jsr     CheatBeep
:       lda     cheatNew
        and     #2
        beq     :+
        lda     cheatL
        eor     #1
        sta     cheatL
        jmp     CheatBeep
:       rts
@none:  lda     #0
        sta     cheatPrev
        rts

CheatBeep:
        ldy     #40
        and     #1                  ; (A: the cheat's new value)
        beq     :+
        lda     #12
        jmp     Tone
:       lda     #40
        jmp     Tone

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
TitleLz:    .incbin "build/title.lz"
        .include "places.inc"
        .segment "RODATA"
        .include "story.inc"
