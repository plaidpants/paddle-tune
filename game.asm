; ---------------------------------------------------------------------
; Atari Music Game - step 4: bouncing balls, smoother arcs, real endings
; Atari 2600, NTSC. 8K cartridge with 128 bytes of extra RAM (type F8SC,
; as used by Atari's own late cartridges). Paddle in the left port.
;
; Build:  dasm game.asm -f3 -ogame.bin -Ivcs -lgame.lst -sgame.sym
;
; How it works
; ------------
; Everything runs on one music clock. A "step" is a sixteenth note and
; lasts 11 frames on level 1 and 6 on the hardest. A ball covers exactly
; 16 pixels per step, so its position is worked out from the number of
; steps left until it is due. That means every ball lands on the beat.
;
; The composer works LEAD steps ahead of the backing track. It picks a
; note, and launches it as a ball that arrives when the note is due.
;
; The field has 11 rows, one per note, each 16 lines high:
;   player 1 + missile 1  the balls of a row, moved again for every row
;   player 0              the paddle
;   missile 0             the 45 degree or arc ball, free to cross rows
;   ball                  short notes bouncing away while the rest of
;                         their run is still coming in
;
; Bank 0 draws the picture. Bank 1 runs the game and the music, once a
; frame, during overscan.
; ---------------------------------------------------------------------
        processor 6502
        include "vcs.h"
        include "macro.h"

; --- Test switch: -DAUTOPLAY=1 makes the paddle play by itself --------
        ifnconst AUTOPLAY
AUTOPLAY = 0
        endif

ROWS      = 11
ROW_H     = 16
FIELD_H   = ROWS*ROW_H  ; 176
WALL_H    = 4
ENERGY    = 16          ; full energy; a miss costs 2, a hit gives 1 back
LEVELS    = 6           ; difficulty stops rising after this many

; Playing: what the game is doing
S_TITLE   = 0
S_PLAY    = 1
S_TALLY   = 2           ; counting the bonus after a song
S_CARD    = 3           ; showing the next level's number
S_OVER    = 4
S_HOLD    = 5           ; a moment to look at the bonus

BLOCK_Y   = 5           ; first ball line inside a row
BLOCK_H   = 11
PAD_H     = 24
PAD_X     = 16
PAD_MAX   = FIELD_H-PAD_H
HIT_X     = PAD_X+4     ; a ball touches the paddle here
LEAD      = 9           ; steps from launch to paddle
GRACE     = 4           ; frames after the beat in which a hit counts
NO_DIAG   = $F0
FLY       = 5           ; pixels per frame of a ball that was hit

; Kind of each row: 0 = empty, 1-4 = that many short notes in a row
K_BAR     = 5           ; long note, 3 steps to hold
K_DIAG    = 6           ; 45 degree ball
K_ARC     = 7           ; flies out in an arc when hit, and comes back
K_FLY     = 8           ; was hit, flying away; Dist holds its position
FREE      = $80         ; in Kind: this long note is not being held
ARC_STEPS = 8           ; time from a hit to the return

; ArcMode, for missile 0
M_DIAG    = 0           ; coming in at 45 degrees
M_ARC     = 1           ; arc ball coming in
M_BOUNCE  = 2           ; arc ball in its arc
M_AWAY    = 3           ; flying away for good

COL_MISS  = $44
COL_PAD   = $0E
NONE      = $FF

; ======================================================================
; Extra RAM on the cartridge: written at one address, read at another
; ======================================================================
WR        = $F000
RD        = $F080
PosP      = 0           ; player 1 position  (fine<<4 | coarse)
PosM      = ROWS        ; missile 1 position
Ctl       = ROWS*2      ; copies and sizes
Gfx       = ROWS*3      ; player 1 shape
MOn       = ROWS*4      ; 2 = missile 1 on
BOn       = ROWS*5      ; 2 = ball on
CARTRAM   = ROWS*6

        seg.u vars
        org $80
; per row; row 0 is the lowest note, at the bottom
Dist    ds ROWS         ; steps until the first ball of the group is due
Kind    ds ROWS
Frame   ds 1
Playing ds 1
Rand    ds 2            ; main random source
Rnd     ds 2            ; bar's random source, reloaded so bars can repeat
SeedA   ds 2
SeedB   ds 2
Prog    ds 1            ; chord progression, composer
BProg   ds 1            ; chord progression, backing track
CStep   ds 1            ; composer: step in bar, bar in section
CBar    ds 1
BStep   ds 1            ; backing track: the same, LEAD steps later
BBar    ds 1            ; 8 and 9 = the two closing bars
Wait    ds 1            ; steps to the next launch
Event2  ds 1            ; second half of a two-part cell
Note    ds 1            ; last row composed
Tight   ds 1            ; limits the next step: 1 near, 3 middle, 7 far
OutI    ds 1            ; place in the closing melody
Level   ds 1            ; difficulty, 0 to LEVELS-1
SongNo  ds 1            ; levels finished
Sects   ds 1            ; 8-bar sections left; negative = closing melody
Meter   ds 1            ; energy
Mult    ds 1            ; points per note, 1 to 4
Streak  ds 1
Misses  ds 1            ; in this song
Score   ds 2            ; decimal, low byte first
HiScore ds 2
Timer   ds 1
Tempo   ds 1            ; frames per step
Phase   ds 1            ; frame in step
Sub     ds 1            ; pixels moved in this step
SubH    ds 1            ; the same in half pixels
PadRaw  ds 1
PadTop  ds 1
PadTop1 ds 1            ; PadTop-1, for the kernel
DiagX   ds 1
DiagY   ds 1
DiagD   ds 1            ; steps until due, $80 = none
DiagRow ds 1            ; row, bit 7 = comes from above
ArcMode ds 1
ArcN    ds 1            ; returns left
ArcT    ds 2            ; place in the arc, 0 to 255 and a fraction
ArcB    ds 2            ; straight line from old row to new, and fraction
ArcDY   ds 2            ; its movement per frame
ArcUp   ds 1            ; 0 high arc, 1 lower, 2 downwards
ArcQ    ds 1            ; composer: beats still taken up by the arc ball
ArcRow  ds 1            ; composer: row it will be in
AwayV   ds 1
FlyX    ds 3            ; short notes bouncing away: position, or NONE
FlyRow  ds 3
FlyI    ds 1            ; the one shown last
BlRow   ds 1            ; the one shown now, or NONE
BlX     ds 1
BlCol   ds 1
Pend    ds 1            ; note due now: kind, 0 = none
PendRow ds 1
Vol0    ds 1            ; melody volume * 4
Dec0    ds 1            ; fade speed
Vol1    ds 1            ; backing volume * 4
Dec1    ds 1
Kick    ds 1            ; kick drum pitch, 0 = off
FlashH  ds 1
FlashM  ds 1
HitCol  ds 1
WallCol ds 1
ScT1    ds 1            ; score display
ScT2    ds 1
ScCnt   ds 1
PadGfx  ds 1            ; field kernel
RowEnd  ds 1
Row     ds 1
Spare   ds 1
Dig1    = PadGfx        ; score display, shared with the field kernel
Dig2    = RowEnd
Dig3    = Row
Dig4    = Spare
Temp    = PadGfx        ; shared with the kernel
Temp2   = RowEnd
Temp3   = Row
Temp4   = Spare
        echo "RAM free, stack included:", $100-*

; --- tables that both banks need --------------------------------------
        mac ROW_COLOURS         ; A3 at the bottom to C6 at the top
        .byte $86,$98,$A8,$B8,$C8,$D8,$1A,$2A,$3A,$4A,$5A
        endm
        mac ROW_LINES           ; top line of the ball in each row
.Y      set ROWS-1
        repeat ROWS
        .byte .Y*ROW_H+BLOCK_Y
.Y      set .Y-1
        repend
        endm

; --- the same bytes sit in both banks, so switching is safe -----------
        mac BANK_ENDS
        org {1}+$FE0
        rorg $FFE0
        sta $FFF8               ; power-on: go to bank 0
        jmp Start
        sta $FFF9               ; $FFE6: bank 0 calls the game
        jmp Game
        sta $FFF8               ; $FFEC: bank 1 returns
        jmp GameDone
        org {1}+$FFC
        rorg $FFFC
        .word $FFE0
        .word $FFE0
        endm

; ======================================================================
; BANK 0: the picture
; ======================================================================
        seg code
        org $1000
        rorg $F000
        ds 256,$FF              ; the extra RAM sits here

Start   CLEAN_START
        lda #0
        ldx #CARTRAM-1
ClrCart sta WR,x
        dex
        bpl ClrCart
        ldx #ROWS-1
        lda #$44                ; any valid position
ClrPos  sta WR+PosP,x
        sta WR+PosM,x
        dex
        bpl ClrPos
        lda #1
        sta Rand
        lda #$30                ; 8 pixel wide missile
        sta NUSIZ0
        lda #1
        sta VDELP1              ; player 1 changes along with player 0
        lda #NONE               ; asks the game for the title screen
        sta Playing
        lda #$80
        sta DiagD
        lda #NONE
        sta BlRow
        jmp Overscan

MainLoop
        lda #%10000010
        sta VBLANK
        lda #2
        sta WSYNC
        sta VSYNC
        sta WSYNC
        sta WSYNC
        lda #0
        sta WSYNC
        sta VSYNC

        lda INTIM               ; see the timer note in the overscan part
        lda #35
        sta TIM64T
        jsr Rows
        jsr Diagonal
        ldx #0
        lda #PAD_X
        jsr SetX
        ldx #2
        lda DiagX
        clc
        adc #1                  ; missiles and ball sit one pixel left
        jsr SetX
        ldx #4
        lda BlX
        clc
        adc #1
        jsr SetX
        sta WSYNC
        sta HMOVE
        jsr Digits              ; HMCLR must not follow HMOVE closely: that
        sta HMCLR               ; would cancel the fine positioning
WaitVB  lda INTIM
        bne WaitVB

        ; --- score: 4 digits, 5 rows of 2 lines, drawn with the playfield ---
        sta WSYNC
        lda #%10000000          ; beam on, paddle input still grounded
        sta VBLANK
ScoreLp sta WSYNC
        lda ScT1
        sta PF1
        lda ScT2
        sta PF2
        ldy Dig1                ; work out the next row, first two digits
        lda Font1H,y
        ldy Dig2
        ora Font1L,y
        tax
        nop
        nop
        nop
        lda #0                  ; nothing on the right half
        sta PF1
        inc Dig1
        inc Dig2
        nop
        sta PF2
        sta WSYNC
        lda ScT1
        sta PF1
        lda ScT2
        sta PF2
        stx ScT1
        ldy Dig3                ; last two digits
        lda Font2L,y
        ldy Dig4
        ora Font2H,y
        sta ScT2
        nop
        lda #0
        sta PF1
        inc Dig3
        inc Dig4
        nop
        sta PF2
        dec ScCnt
        bne ScoreLp
        sta WSYNC

        ; --- top wall: its length shows your energy ---
        lda Meter
        lsr
        tay
        lda WallCol
        ldx #%00110001          ; mirrored
        sta WSYNC
        stx CTRLPF
        sta COLUPF
        sta WSYNC
        lda Wall0,y
        sta PF0
        lda Wall1,y
        sta PF1
        lda Wall2,y
        sta PF2
        ldx #WALL_H
TopWall sta WSYNC
        dex
        bne TopWall
        lda #%00110000          ; ball 8 pixels wide
        sta CTRLPF
        stx PF0                 ; one blank line between wall and field
        stx PF1
        stx PF2
        lda BlCol
        sta COLUPF              ; from here this is the ball's colour
        stx VBLANK              ; the paddle input starts to charge
        stx PadGfx
        lda #ROWS
        sta Row
        ldy #0
        sty PadRaw
        lda PadTop
        bne NotTop
        lda #$F0
        sta PadGfx
NotTop  lda #0
        jmp Field

; ----------------------------------------------------------------------
; Field kernel. Y = line, X = row. 16 lines per row:
;   0 set up, 1 place player, 2 paddle, 3 place missile, 4 move, 5-15 balls
; The paddle's edges can come out up to two lines late near a row change.
; ----------------------------------------------------------------------
        align 256
Field
RowTop  sta WSYNC               ; --- line 0
        sta ENAM0
        lda #0
        sta GRP1
        sta ENAM1
        sta ENABL
        lda PadGfx
        sta GRP0
        ldx Row
        dex
        bpl RowOk
        jmp FieldEnd
RowOk   stx Row
        lda RD+PosP,x
        sta HMP1
        lda RD+PosM,x
        sta HMM1
        lda RD+Ctl,x
        sta NUSIZ1
        lda KRowCol,x
        sta COLUP1
        lda RD+PosP,x
        and #15
        sec
        sta WSYNC               ; --- line 1
PlaceP  sbc #1
        bne PlaceP
        sta RESP1
        sta WSYNC               ; --- line 2
        lda INPT0
        bmi Chg2
        sty PadRaw
Chg2    iny
        iny
        lda EndTab,x
        sta RowEnd
        clc
        tya
        sbc PadTop1
        cmp #PAD_H
        lda #0
        bcs NoPad2
        lda #$F0
NoPad2  sta GRP0
        tya
        sec
        sbc DiagY
        cmp #BLOCK_H
        lda #0
        bcs NoDia2
        lda #2
NoDia2  sta ENAM0
        lda RD+PosM,x
        and #15
        sec
        sta WSYNC               ; --- line 3
PlaceM  sbc #1
        bne PlaceM
        sta RESM1
        sta WSYNC               ; --- line 4
        sta HMOVE
        lda RD+BOn,x
        sta ENABL
        iny
        iny
        iny
        lda RD+Gfx,x
        sta GRP1                ; shows once GRP0 is written on line 5
        lda RD+MOn,x
        tax
        clc
        tya
        sbc PadTop1
        cmp #PAD_H
        lda #0
        bcs NoPad4
        lda #$F0
NoPad4  sta PadGfx
        tya
        sec
        sbc DiagY
        cmp #BLOCK_H
        lda #0
        bcs NoDia4
        lda #2
NoDia4  clc
BallLn  sta WSYNC               ; --- lines 5 to 15; carry is clear here
        stx ENAM1
        sta ENAM0
        lda PadGfx
        sta GRP0
        lda INPT0
        bmi Chg5
        sty PadRaw
Chg5    iny
        tya
        sbc PadTop1
        cmp #PAD_H
        lda #0
        bcs NoPad5
        lda #$F0
NoPad5  sta PadGfx
        tya
        sec
        sbc DiagY
        cmp #BLOCK_H
        lda #0
        bcs NoDia5
        lda #2
NoDia5  cpy RowEnd
        bne BallLn
        jmp RowTop
        if >NoDia5 != >Field
        echo "WARNING: field kernel crosses a page"
        endif

FieldEnd                        ; we are in the blank line below the field
        lda Meter
        lsr
        tay
        ldx #%00110001
        lda WallCol
        sta WSYNC
        stx CTRLPF
        sta COLUPF
        lda Wall0,y
        sta PF0
        lda Wall1,y
        sta PF1
        lda Wall2,y
        sta PF2
        ldx #WALL_H
BotWall sta WSYNC
        dex
        bne BotWall
        lda #%00110000
        sta CTRLPF
        lda #%10000010
        sta VBLANK
        lda #0
        sta PF0
        sta PF1
        sta PF2


        ; --- overscan: the game runs in bank 1 ---
Overscan
        ldx #6                  ; keeps the end of the wait away from the end
OsPad   dex                     ; of a line, so every frame has 262 lines
        bne OsPad
        lda INTIM               ; Timer note: a timer that has run out must be
                                ; read before it is set again. If it is set on
                                ; the exact cycle that it wraps, it stays in
                                ; fast mode and the frame length goes wrong.
        lda #36
        sta TIM64T
        inc Frame
        jmp $FFE6
GameDone
WaitOS  lda INTIM
        bne WaitOS
        jmp MainLoop

; ======================================================================
; Put object X (0 = player 0, 2 = missile 0, 4 = ball) at pixel A
; ======================================================================
        align 16
SetX    clc
        adc #3
        sec
        sta WSYNC
Div15   sbc #15
        bcs Div15
        eor #7
        asl
        asl
        asl
        asl
        sta HMP0,x
        sta RESP0,x
        rts

; ======================================================================
; Work out what the kernel draws in every row
; x = HIT_X + 16*Dist - Sub is the left edge of the group's first ball.
; ======================================================================
Empty   sta WR+Gfx,x            ; A = 0
        sta WR+MOn,x
RowNext dex
        bmi RowsX
RowsLp  lda Kind,x
        beq Empty
        and #15
        cmp #K_BAR
        bcs RowSpec
        sta Temp                ; balls in the group
        lda Dist,x
        asl
        asl
        asl
        asl
        clc
        adc #HIT_X
        sec
        sbc Sub
RowGone beq RowDrop             ; missed ball off the left edge?
        cmp #$C0
        bcc RowOn
RowDrop clc
        adc #16
        dec Temp
        bne RowGone
        lda #0
        sta Kind,x
        beq Empty
RowsX   rts
Rows    ldx #ROWS-1
        bne RowsLp

RowOn   tay                     ; Y = x, 1 to 164
        cpy #160
        bcs Hidden
        lda PTab,y
        sta WR+PosP,x
        lda Clip,y              ; coming in over the right edge?
        sta WR+Gfx,x
        cpy #105                ; are all of them on screen?
        bcc RowAll
        tya
        eor #$FF                ; (152 - x) / 16 + 1 of them are
        clc
        adc #153
        bcc RowOne              ; x > 152
        lsr
        lsr
        lsr
        lsr
        adc #1
        cmp Temp
        bcc RowVis
RowAll  lda Temp
RowVis  cmp #4
        beq RowFour
        tay
        lda Copies,y
        sta WR+Ctl,x
        lda #0
        sta WR+MOn,x
        beq RowNext
RowOne  lda #1
        bne RowVis
RowFour lda PTab+17,y           ; fourth ball: missile copies 16 along
        sta WR+PosM,x
        lda #$33
        sta WR+Ctl,x
        lda #2
        sta WR+MOn,x
        jmp RowNext
Hidden  lda #0
        jmp Empty

RowSpec beq RowBar
        jmp RowFly
RowBar
        ; --- long note: a 32 pixel player and an 8 pixel missile ---
        lda Dist,x
        asl
        asl
        asl
        asl
        clc
        adc #HIT_X
        sec
        sbc Sub
        sta Temp2               ; x, may be negative
        lda Kind,x              ; held: it ends at the paddle
        asl                     ; carry = not held
        lda #PAD_X
        bcc BarLim
        lda #1
BarLim  sta Temp
        lda Temp2
        clc
        adc #40-1
        bmi BarOn
        cmp Temp
        bcs BarOn
        lda #0                  ; the tail is gone too
        sta Kind,x
        jmp Empty
BarHid  lda #0
        jmp Empty
BarOn
        lda #$FF
        sta Temp3               ; shape: 8 columns of 4 pixels
        lda Temp2
        cmp #160
        bcc BarLeft
        cmp #$C0
        bcc BarHid              ; not on screen yet
BarLeft cmp Temp                ; cut columns off the left end
        bcc BarCut
        cmp #$C0
        bcc BarSet
BarCut  asl Temp3
        adc #3
        ldy Temp3
        bne BarLeft
        beq BarTail             ; only the missile is left
BarSet  tay
        cpy #129                ; cut columns off the right edge
        bcc BarPut
        lda #160
        sty Temp4
        sec
        sbc Temp4
        lsr
        lsr
        tay
        lda ColMask,y
        and Temp3
        sta Temp3
        ldy Temp4
BarPut  lda PTab-1,y            ; wide players sit one pixel right
        sta WR+PosP,x
BarTail lda Temp3
        sta WR+Gfx,x
        lda #$37
        sta WR+Ctl,x
        lda Temp2
        clc
        adc #32
        cmp #153
        bcs BarNoM
        cmp Temp
        bcc BarNoM
        tay
        lda PTab+1,y
        sta WR+PosM,x
        lda #2
        sta WR+MOn,x
        jmp RowNext
BarNoM  lda #0
        sta WR+MOn,x
        jmp RowNext

RowFly  lda Dist,x              ; hit: flies off to the right
        tay
        clc
        adc #FLY
        cmp #160
        bcc FlyOn
        lda #0
        sta Kind,x
        jmp Empty
FlyOn   sta Dist,x
        lda PTab,y
        sta WR+PosP,x
        lda Clip,y
        sta WR+Gfx,x
        lda #$30
        sta WR+Ctl,x
        lda #0
        sta WR+MOn,x
        jmp RowNext

; ======================================================================
; The white ball. At 45 degrees it moves 2 lines per pixel, which looks
; right because Atari pixels are about twice as wide as they are tall.
; It bounces off the walls and always ends at the height of its note.
; ======================================================================
DiagOff lda #$80
        sta DiagD
NoDiag
DiagHid lda #NO_DIAG
        sta DiagY
        lda #80
        sta DiagX
DiagX1  rts

Diagonal
        lda DiagD
        cmp #$80
        beq NoDiag
        ldy ArcMode
        cpy #M_AWAY
        beq DiagX1              ; the game bank moves it
        cpy #M_BOUNCE
        bne DiagStr
        cmp #0
        beq DiagStr             ; back at the paddle
        bpl DiagX1
DiagStr asl
        asl
        asl
        asl
        clc
        adc #HIT_X
        sec
        sbc Sub
        beq DiagOff
        cmp #$C0
        bcs DiagOff
        cmp #153
        bcs DiagHid
        sta DiagX
        lda DiagRow
        and #15
        tax
        lda KRowY,x
        sta DiagY
        ldy ArcMode
        bne DiagX1              ; an arc ball comes in straight
        ldy DiagD
        dey
        bmi DiagX1              ; at the paddle or past it
        lda DiagRow
        bpl DiagDn
        lda #160
        sec
        sbc KRowY,x
        clc
        adc #BLOCK_Y
        sta Temp
        jmp DiagGo
DiagDn  lda KRowY,x
        sec
        sbc #BLOCK_Y
        sta Temp
DiagGo  iny                     ; add 32 * steps - half pixels moved
        tya
        lsr
        lsr
        lsr
        sta Temp2
        tya
        asl
        asl
        asl
        asl
        asl
        clc
        adc Temp
        sta Temp
        lda Temp2
        adc #0
        sta Temp2
        lda Temp
        sec
        sbc SubH
        sta Temp
        lda Temp2
        sbc #0
        sta Temp2
        beq DiagLow
        lda Temp                ; 256 to 511: fold at 320
        sec
        sbc #64
        bcs DiagPut             ; 320 and up: v - 320
        eor #$FF                ; 256 to 319: 320 - v
        adc #1
        jmp DiagPut
DiagLow lda Temp
        cmp #161
        bcc DiagPut
        eor #$FF                ; 161 to 255: 320 - v = 64 + (256 - v)
        sec
        adc #64
DiagPut ldy DiagRow
        bpl DiagSet
        eor #$FF
        sec
        adc #160
DiagSet clc
        adc #BLOCK_Y
        sta DiagY
        rts

; ======================================================================
; Which four digits to show: Dig1-4 = place in the font, plus one row
; ======================================================================
Digits  lda Playing
        cmp #S_CARD
        bne DigNum
        lda #10*5               ; "L", blank, level number
        sta Dig1
        lda #11*5
        sta Dig2
        ldx SongNo
        inx
        txa
        ldx #11*5
        cmp #10
        bcc DigOne
        sbc #10
        ldx #1*5
        cmp #10
        bcc DigOne
        lda #9
DigOne  stx Dig3
        ldx #3
        bne DigLow
DigNum  ldy #0
        cmp #S_TITLE
        bne DigSc
        lda Frame               ; title: last score, then high score
        bpl DigSc
        ldy #2
        lda #$4C
        sta COLUPF
DigSc   lda Score+1,y
        ldx #0
        jsr Digit2
        lda Score,y
        ldx #2
        jsr Digit2
        jmp DigRow
DigLow  jsr Digit1
DigRow  ldy Dig1                ; first row
        lda Font1H,y
        ldy Dig2
        ora Font1L,y
        sta ScT1
        ldy Dig3
        lda Font2L,y
        ldy Dig4
        ora Font2H,y
        sta ScT2
        inc Dig1                ; the display loop starts with row 2
        inc Dig2
        inc Dig3
        inc Dig4
        lda #5
        sta ScCnt
        rts

Digit2  pha
        lsr
        lsr
        lsr
        lsr
        jsr Digit1
        pla
        and #15
        inx
Digit1  sta Dig1,x              ; times 5
        asl
        asl
        adc Dig1,x
        sta Dig1,x
        rts

; ======================================================================
; Tables for bank 0
; ======================================================================
; Object positions for the kernel, one byte per pixel: the high half is
; the fine move, the low half counts turns of the 5-cycle placing loop.
        align 256
        ds 1
PTab
X       set 0
        repeat 178
P       set X
        if P >= 160
P       set P-160
        endif
        if P < 11
N       set 4
B       set 3
        else
N       set (P+64)/15
B       set N*15-57
        endif
        .byte (((B-P)&15)<<4)|N
X       set X+1
        repend


KRowCol ROW_COLOURS
KRowY   ROW_LINES
EndTab
Y       set ROWS-1
        repeat ROWS
        .byte Y*ROW_H+ROW_H
Y       set Y-1
        repend
Copies  .byte $30,$30,$31,$33           ; for 0 to 3 balls
ColMask .byte $00,$80,$C0,$E0,$F0,$F8,$FC,$FE,$FF
; shape of a ball at each position: cut off at the right edge
Clip    ds 153,$FF
        .byte $FE,$FC,$F8,$F0,$E0,$C0,$80
        ds 6,0
; Walls get shorter as energy (Meter/2, 0 to 8) runs down
Wall0   .byte $00,$00,$00,$00,$00,$00,$00,$C0,$F0
Wall1   .byte $00,$00,$00,$03,$0F,$3F,$FF,$FF,$FF
Wall2   .byte $F0,$FC,$FF,$FF,$FF,$FF,$FF,$FF,$FF

; Digits 0-9, L and blank, 5 rows each, one table for each place
Font1H
        .byte $E0,$A0,$A0,$A0,$E0,$40,$C0,$40,$40,$E0
        .byte $E0,$20,$E0,$80,$E0,$E0,$20,$E0,$20,$E0
        .byte $A0,$A0,$E0,$20,$20,$E0,$80,$E0,$20,$E0
        .byte $E0,$80,$E0,$A0,$E0,$E0,$20,$20,$20,$20
        .byte $E0,$A0,$E0,$A0,$E0,$E0,$A0,$E0,$20,$E0
        .byte $80,$80,$80,$80,$E0,$00,$00,$00,$00,$00
Font1L
        .byte $0E,$0A,$0A,$0A,$0E,$04,$0C,$04,$04,$0E
        .byte $0E,$02,$0E,$08,$0E,$0E,$02,$0E,$02,$0E
        .byte $0A,$0A,$0E,$02,$02,$0E,$08,$0E,$02,$0E
        .byte $0E,$08,$0E,$0A,$0E,$0E,$02,$02,$02,$02
        .byte $0E,$0A,$0E,$0A,$0E,$0E,$0A,$0E,$02,$0E
        .byte $08,$08,$08,$08,$0E,$00,$00,$00,$00,$00
Font2L
        .byte $07,$05,$05,$05,$07,$02,$03,$02,$02,$07
        .byte $07,$04,$07,$01,$07,$07,$04,$07,$04,$07
        .byte $05,$05,$07,$04,$04,$07,$01,$07,$04,$07
        .byte $07,$01,$07,$05,$07,$07,$04,$04,$04,$04
        .byte $07,$05,$07,$05,$07,$07,$05,$07,$04,$07
        .byte $01,$01,$01,$01,$07,$00,$00,$00,$00,$00
Font2H
        .byte $70,$50,$50,$50,$70,$20,$30,$20,$20,$70
        .byte $70,$40,$70,$10,$70,$70,$40,$70,$40,$70
        .byte $50,$50,$70,$40,$40,$70,$10,$70,$40,$70
        .byte $70,$10,$70,$50,$70,$70,$40,$40,$40,$40
        .byte $70,$50,$70,$50,$70,$70,$50,$70,$40,$70
        .byte $10,$10,$10,$10,$70,$00,$00,$00,$00,$00
        echo "Bank 0 left:", $FFE0-*
        BANK_ENDS $1000

; ======================================================================
; BANK 1: the game and the music
; ======================================================================
        org $2000
        rorg $F000
        ds 256,$FF              ; the extra RAM sits here

Game    lda Playing
        cmp #NONE
        bne GameOn
        jsr NewGame
GameOn  jsr ReadInput
        jsr Clock
        jsr Judge
        jsr Fliers
        jsr Sound
        jsr Colors
        jmp $FFEC

; ======================================================================
; Console switches, button and paddle
; ======================================================================
ReadInput
        lda SWCHB
        lsr
        bcs NoReset
        jsr NewGame
NoReset lda Playing
        bne ReadPad
        if AUTOPLAY
        lda Frame
        cmp #60
        bcc ReadPad
        else
        lda SWCHA               ; bit 7 low = left paddle button
        bmi ReadPad
        endif
        lda Frame               ; the moment you press picks the songs
        eor PadRaw
        eor Rand+1
        sta Rand+1
        lda Frame
        ora #1
        sta Rand
        lda #0
        sta SongNo
        sta Score
        sta Score+1
        lda #ENERGY
        sta Meter
        jsr StartSong
ReadPad
        if AUTOPLAY
        jsr Robot
        else
        lda PadRaw              ; the line the middle of the paddle points at
        sec
        sbc #PAD_H/2
        bcs PadLow
        lda #0
PadLow  cmp #PAD_MAX
        bcc PadOk
        lda #PAD_MAX
PadOk   clc                     ; average with the last frame to stop jitter
        adc PadTop
        ror
        adc #0
        cmp #PAD_MAX
        bcc PadSet
        lda #PAD_MAX
PadSet  sta PadTop
        endif
        ldx PadTop
        dex
        stx PadTop1
        rts

        if AUTOPLAY
; Move at most 6 lines a frame towards the ball that is due next.
Robot   lda #$7F
        sta Temp                ; lowest distance so far, plus 8
        lda #ROWS/2
        sta Temp2
        ldx #ROWS-1
RobLp   lda Kind,x
        and #15
        beq RobNo
        cmp #K_FLY
        beq RobNo
        tay
        lda Notes,y
        clc
        adc Dist,x              ; 0 or less: all its notes are over
        beq RobNo
        bmi RobNo
        lda Dist,x
        clc
        adc #8
        cmp Temp
        bcs RobNo
        sta Temp
        stx Temp2
RobNo   dex
        bpl RobLp
        ldy Temp2
        lda ArcMode
        cmp #M_AWAY
        beq RobGo
        lda DiagD
        bmi RobGo
        clc
        adc #8
        cmp Temp
        bcs RobGo
        lda DiagRow
        and #15
        tay
RobGo   lda RowY,y
        sec
        sbc #(PAD_H-BLOCK_H)/2
        bcs RobA
        lda #0
RobA    cmp #PAD_MAX
        bcc RobB
        lda #PAD_MAX
RobB    sta Temp
        sec
        sbc PadTop
        beq RobX
        bcc RobUp
        cmp #6
        bcc RobX
        lda #6
        bne RobX
RobUp   cmp #-6
        bcs RobX
        lda #-6
RobX    clc
        adc PadTop
        sta PadTop
        rts
        endif

; ======================================================================
; New game: a still picture until the button is pressed
; ======================================================================
NewGame jsr ClearRows
        sta Playing             ; ClearRows leaves A = 0
        sta Level
        sta Phase
        sta Sub
        sta Vol0
        sta Vol1
        sta Kick
        sta Pend
        sta FlashH
        sta FlashM
        lda #ENERGY
        sta Meter
        lda #1
        sta Mult
        ldx #ROWS-1
IdleLp  lda IdleTab,x
        sta Dist,x
        lda #1
        sta Kind,x
        dex
        bpl IdleLp
        rts

ClearRows
        lda #$80
        sta DiagD
        lda #NONE
        sta FlyX
        sta FlyX+1
        sta FlyX+2
        lda #0
        ldx #ROWS-1
ClrLp   sta Kind,x
        dex
        bpl ClrLp
        rts

StartSong
        jsr ClearRows
        sta CStep
        sta CBar
        sta Event2
        sta ArcQ
        sta Misses
        sta Streak
        lda SongNo
        cmp #LEVELS
        bcc LevelOk
        lda #LEVELS-1
LevelOk sta Level
        tax
        lda SectTab,x
        sta Sects
        lda TempoTab,x
        sta Tempo
        lda #7
        sta Tight
        lda #S_PLAY             ; = 1
        sta Playing
        sta Wait
        sta Mult
        lda #5
        sta Note
        lda #15-LEAD            ; the backing track runs LEAD steps behind,
        sta BStep               ; with two drum beats to count you in
        lda #$FF
        sta BBar
        ldx Tempo
        dex
        stx Phase               ; first step on the next frame
        rts

; ======================================================================
; Music clock
; ======================================================================
Clock   lda Playing
        cmp #S_PLAY
        beq ClkRun
        jmp Between
ClkRun  inc Phase
        lda Phase
        cmp Tempo
        bcc ClkNew
        lda #0
        sta Phase
        jsr Advance
        jsr Backing
        jmp ClkSub
ClkNew  cmp #1                  ; compose one frame later, to share the load
        bne ClkSub
        jsr Compose
ClkSub  ldx Tempo
        lda SubRow-6,x
        clc
        adc Phase
        tax
        lda SubTab,x
        sta SubH
        lsr
        sta Sub
        rts

; ======================================================================
; Between songs. Timer counts frames; each state acts when it runs out.
; ======================================================================
Between lda Timer
        beq BtNow
        dec Timer
BtX     rts
BtNow   lda Playing
        cmp #S_TALLY
        beq Tally
        cmp #S_HOLD
        beq ToCard
        cmp #S_CARD
        beq NextSong
        cmp #S_OVER
        bne BtX
        jmp NewGame             ; back to the title; the score stays
NextSong jmp StartSong

; Light one row for every mistake you did not make, bottom to top. Each
; lit row plays its note and is worth 10 points. All 11: 100 more.
Tally   ldx Note
        txa
        clc
        adc Misses
        cmp #ROWS
        bcs TallyEnd
        lda #3                  ; three blocks
        sta Kind,x
        lda #3
        sta Dist,x
        jsr PlayNote
        inc Note
        lda #9
        sta Timer
        lda #$10
        jmp AddScore
TallyEnd lda #S_HOLD
        sta Playing
        lda #100
        sta Timer
        lda Misses
        bne BtX
        lda #60                 ; perfect: long flash
        sta FlashH
        lda #$99
        jsr AddScore
        lda #1
        jmp AddScore

ToCard  jsr ClearRows
        inc SongNo
        lda #S_CARD
        sta Playing
        lda #110
        sta Timer
        rts

EndSong jsr ClearRows           ; the last note has rung out
        sta Note
        sta Sub
        sta SubH
        sta Pend
        lda #S_TALLY
        sta Playing
        lda #45
        sta Timer
        rts

; add A (decimal) to the score
AddScore
        sed
        clc
        adc Score
        sta Score
        lda Score+1
        adc #0
        sta Score+1
        cld
        rts

; --- every ball is one step closer; is one due now? -------------------
Advance ldx #ROWS-1
AdvLp   lda Kind,x
        beq AdvNo
        cmp #K_FLY
        beq AdvNo
        dec Dist,x
        bne AdvLate
        cmp #K_BAR
        bne AdvLate
        lda #K_BAR|FREE
        sta Kind,x
AdvLate and #7
        tay
        lda Notes,y
        clc
        adc Dist,x              ; due if 0 >= Dist > -notes
        beq AdvNo
        bmi AdvNo
        lda Dist,x
        beq AdvDue
        bpl AdvNo
AdvDue  lda Kind,x
        and #7
        sta Pend
        stx PendRow
AdvNo   dex
        bpl AdvLp
        lda DiagD
        cmp #$80
        beq AdvEnd
        ldy ArcMode
        cpy #M_AWAY
        beq AdvEnd
        dec DiagD
        bne AdvEnd
        lda #K_DIAG
        sta Pend
        lda DiagRow
        and #15
        sta PendRow
AdvEnd  rts

; ======================================================================
; Hit or miss
; ======================================================================
Judge   lda Pend
        beq JudgeX
        ldx PendRow
        lda RowY,x
        clc
        adc #BLOCK_H-1
        cmp PadTop
        bcc NoTouch
        lda PadTop
        clc
        adc #PAD_H-1
        cmp RowY,x
        bcs Hit
NoTouch lda Phase
        cmp #GRACE
        bcc JudgeX
        jmp Miss
JudgeX  rts

; play the note of row X
PlayNote lda NoteC,x
        sta AUDC0
        lda NoteF,x
        sta AUDF0
        lda #12*4+3
        sta Vol0
        lda #2
        sta Dec0
        lda RowCol,x
        sta HitCol
        lda #6
        sta FlashH
        rts

Hit     jsr PlayNote
        ldy Pend
        lda DecTab,y
        sta Dec0
        cpy #K_DIAG
        bne HitRow
        lda #HIT_X              ; the white ball
        sta DiagX
        lda RowY,x
        sta DiagY
        lda ArcN
        beq DiagHit
        dec ArcN                ; arc ball: send it out again
        jsr StartArc
        jmp HitCnt
DiagHit lda #M_AWAY             ; otherwise it bounces away
        sta ArcMode
        lda #-4
        ldy DiagRow
        bpl AwaySet
        lda #4
AwaySet sta AwayV
        bne HitCnt

HitRow  cpy #K_BAR
        bne HitRun
        lda #K_BAR              ; held: it ends at the paddle
        sta Kind,x
        lda Dist,x
        cmp #-2
        bne HitCnt
        lda #1                  ; its last step: let the note ring out
        sta Dec0
        bne HitFly
HitRun  inc Dist,x              ; take the ball that was hit, and any
        dec Kind,x              ; missed one before it, off the group
        beq HitFly
        lda Dist,x
        beq HitRun
        bmi HitRun
        jsr AddFly              ; more to come: it bounces off on its own
        jmp HitCnt
HitFly  lda #K_FLY              ; the last one: the row itself flies away
        sta Kind,x
        lda #HIT_X
        sta Dist,x
HitCnt  lda #0
        sta Pend
        lda Meter
        cmp #ENERGY
        bcs HitFull
        inc Meter
HitFull inc Streak              ; 8 in a row: one more point per note
        lda Streak
        and #7
        bne HitPts
        lda Mult
        cmp #4
        bcs HitPts
        inc Mult
HitPts  lda Mult
        jmp AddScore

Miss    lda Pend
        cmp #K_DIAG
        bne MisBar
        lda #0
        sta ArcN                ; a missed arc ball does not come back
        beq MisCnt
MisBar  cmp #K_BAR
        bne MisRow
        lda #6                  ; let go of a long note: cut it short
        sta Dec0
        lda Dist,x              ; one long note costs energy only once
        beq MisRow
        lda Kind,x
        bpl MisBarL
        lda #0
        sta Pend
        rts
MisBarL lda #K_BAR|FREE
        sta Kind,x
MisRow
MisCnt  lda #0
        sta Pend
        sta Streak
        lda #1
        sta Mult
        lda #6
        sta FlashM
        inc Misses
        lda Meter
        sec
        sbc #2
        bcc GameOver
        sta Meter
        rts

GameOver
        jsr ClearRows
        sta Meter
        sta Sub
        sta SubH
        sta Vol1
        lda #S_OVER
        sta Playing
        lda #150
        sta Timer
        ldx #0                  ; one long low note
        jsr PlayNote
        lda #1
        sta Dec0
        lda #60
        sta FlashM
        lda HiScore             ; new high score?
        cmp Score
        lda HiScore+1
        sbc Score+1
        bcs MisX
        lda Score
        sta HiScore
        lda Score+1
        sta HiScore+1
MisX    rts

; ======================================================================
; Balls that bounce away. The hardware ball shows them; when more than
; one is out, they take turns.
; ======================================================================
AddFly  ldy #2
AddLp   lda FlyX,y
        cmp #NONE
        beq AddOk
        dey
        bne AddLp
AddOk   lda #HIT_X
        sta FlyX,y
        stx FlyRow,y
        rts

Fliers  ldx #2
FliLp   lda FlyX,x
        cmp #NONE
        beq FliNo
        clc
        adc #FLY
        cmp #153
        bcc FliSet
        lda #NONE
FliSet  sta FlyX,x
FliNo   dex
        bpl FliLp

        ldx BlRow               ; take down the one shown last
        bmi FliPick
        lda #0
        sta WR+BOn,x
FliPick lda #NONE
        sta BlRow
        ldy #3
        ldx FlyI
FliNext dex
        bpl FliTry
        ldx #2
FliTry  lda FlyX,x
        cmp #NONE
        bne FliShow
        dey
        bne FliNext
        beq WhiteB
FliShow sta BlX
        stx FlyI
        lda FlyRow,x
        tax
        stx BlRow
        lda RowCol,x
        sta BlCol
        lda #2
        sta WR+BOn,x

; --- the white ball after a hit ---------------------------------------
WhiteB  lda DiagD
        cmp #$80
        beq WhiteX
        lda ArcMode
        cmp #M_AWAY
        beq Away
        cmp #M_BOUNCE
        beq InArc
WhiteX  rts
Away    lda DiagX
        clc
        adc #4
        cmp #153
        bcc AwayOn
        lda #$80
        sta DiagD
        rts
AwayOn  sta DiagX
        lda DiagY
        clc
        adc AwayV
        cmp #BLOCK_Y
        bcc AwayTrn
        cmp #166
        bcc AwayY
AwayTrn lda #0                  ; bounce off a wall
        sec
        sbc AwayV
        sta AwayV
        lda DiagY
AwayY   sta DiagY
        rts

; In its arc: a table gives the way out and back, another the height,
; added to a steady move from the old row to the new one.
InArc   lda DiagD
        beq WhiteX
        bmi WhiteX
        ldx Level
        lda ArcT+1
        clc
        adc ArcLo,x
        sta ArcT+1
        lda ArcT
        adc ArcHi,x
        bcc ArcOk
        lda #$FF                ; never start the next arc by itself
ArcOk   sta ArcT
        tay
        lda ArcB+1
        clc
        adc ArcDY+1
        sta ArcB+1
        lda ArcB
        adc ArcDY
        sta ArcB
        lda ArcX,y
        sta DiagX
        lda ArcH,y
        ldx ArcUp
        beq ArcHigh
        dex
        bne ArcDown
        lsr                     ; three quarters
        lsr
        sta Temp
        lda ArcH,y
        sec
        sbc Temp
ArcHigh eor #$FF                ; upwards
        sec
        adc ArcB
        sta DiagY
        rts
ArcDown clc
        adc ArcB
        sta DiagY
        rts

; send the arc ball from row X to its next row
StartArc
        lda #M_BOUNCE
        sta ArcMode
        lda #ARC_STEPS
        sta DiagD
        lda ArcDir,x
        sta ArcUp
        lda RowY,x
        sta ArcB
        lda ArcTo,x
        sta DiagRow
        lda #0
        sta ArcB+1
        sta ArcT
        sta ArcT+1
        sta ArcDY
        sta ArcDY+1
        txa
        sec
        sbc DiagRow             ; rows to go down
        php
        bcs ArcCnt
        eor #$FF
        adc #1
ArcCnt  tay
        ldx Level
ArcMul  lda ArcDY+1
        clc
        adc ArcRise,x
        sta ArcDY+1
        bcc ArcM2
        inc ArcDY
ArcM2   dey
        bne ArcMul
        plp
        bcs ArcPh
        lda #0                  ; going up
        sec
        sbc ArcDY+1
        sta ArcDY+1
        lda #0
        sbc ArcDY
        sta ArcDY
ArcPh   ldy Phase               ; hit a little late: catch up
        beq ArcSX
ArcLate lda ArcT+1
        clc
        adc ArcLo,x
        sta ArcT+1
        lda ArcT
        adc ArcHi,x
        sta ArcT
        dey
        bne ArcLate
ArcSX   rts

; ======================================================================
; Composer: runs once a step, LEAD steps ahead of the backing track
; ======================================================================
Compose lda Sects
        bpl CmpOn
        lda OutI                ; the closing melody
        bmi CmpOff
        dec Wait
        beq OutNow
CmpOff  rts
CmpOn   lda CStep
        beq CmpBar
        jmp CmpGo
CmpBar
        ; --- new bar ---
        lda CBar
        bne SameSec
        dec Sects
        bpl NewSec
        jsr RandMain            ; the song closes: pick a melody
        and #3
        asl
        asl
        asl
        sta OutI
; Closing melody: four beats that walk to C over the G chord, then a long
; C on the first beat of the last bar.
OutNow  ldx OutI
        lda OutRow,x
        tay
        lda Kind,y              ; row still in use: take the nearest free one
        beq OutFree
        sty Temp
        txa
        and #7
        cmp #4
        bne OutNear
        ldy #5                  ; the last note must be a C
        lda Kind+5
        beq OutFree
        ldy #1
        lda Kind+1
        beq OutFree
        ldy #10
        lda Kind+10
        beq OutFree
OutNear jsr FindFree
        ldy Note
OutFree sty Note
        lda #LEAD
        sta Dist,y
        lda OutI
        inc OutI
        and #7
        cmp #4
        beq OutLast
        lda #1
        sta Kind,y
        lda #4
        sta Wait
        rts
OutLast lda #K_BAR
        sta Kind,y
        lda #NONE
        sta OutI
        rts
NewSec  ldx #3                  ; new section every 8 bars: two new bars, A
SeedLp  jsr RandMain            ; and B, and a new chord progression
        sta SeedA,x
        dex
        bpl SeedLp
        and #3
        sta Prog
        lda SeedA
        ora #1
        sta SeedA
        lda SeedB
        ora #1
        sta SeedB
SameSec ldx #0                  ; bars go A A B A
        lda CBar
        and #3
        cmp #2
        bne BarA
        ldx #2
BarA    lda SeedA,x             ; the same seed gives the same rhythm and
        sta Rnd                 ; tune shape, fitted to the bar's chord
        lda SeedA+1,x
        sta Rnd+1

CmpGo   dec Wait
        beq CmpNow
        jmp CmpEnd
CmpNow
        lda Event2
        ldx #0
        stx Event2
        cmp #0
        beq NoEv2
        jmp DoEvent
NoEv2   lda ArcQ                ; an arc ball is out: one note while it is
        beq NewCell             ; away, then a rest for its return
        dec ArcQ
        lda ArcQ
        lsr
        bcc ArcBack
        lda #3
        sta Tight
        lda #$41
        jmp DoEvent
ArcBack ldx ArcRow
        lda ArcTo,x
        sta ArcRow
        sta Note
        lda #4
        sta Wait
        lda #7
        sta Tight
        jmp CmpEnd
NewCell jsr RandBar             ; pick a rhythm cell, 4 steps long
        ldy CStep
        cpy #12
        bne CellAny
        ldx Sects               ; keep the beat before the last note easy
        bne NotLast
        ldx CBar
        cpx #7
        bne NotLast
        lda #0
        beq CellSet
NotLast
        tay                     ; end of a bar: 1 in 4 is a long note
        and #$30
        bne CellAny2
        lda #5
        bne CellSet
CellAny2 tya
CellAny and #15
        sta Temp
        lda Level
        asl
        asl
        asl
        asl
        ora Temp
        tax
        lda CellPick,x
CellSet tax
        lda Cell2,x
        sta Event2
        lda Cell1,x

DoEvent sta Temp4
        lsr
        lsr
        lsr
        lsr
        sta Wait
        lda Temp4
        and #7
        beq CmpEnd              ; a rest
        cmp #K_DIAG
        bcc EvOk
        ldx DiagD               ; one 45 degree or arc ball at a time
        cpx #$80
        bne EvPlain
        cmp #K_ARC
        bne EvOk
        ldx Sects               ; and no arcs near the end
        bne EvOk
        ldx CBar
        cpx #4
        bcc EvOk
EvPlain lda #4
        sta Wait
        lda #1
EvOk    sta Temp4
        jsr NextNote
        ldx Note
        lda Temp4               ; no free row: a rest (X is another ball!)
        bne EvLaunch
        jmp CmpEnd
EvLaunch
        cmp #K_DIAG
        bcs EvDiag
        sta Kind,x
        lda #LEAD
        sta Dist,x
        bne EvDone
EvDiag  lda #LEAD
        sta DiagD
        lda Rnd+1
        and #$80
        ora Note
        sta DiagRow
        lda #0
        sta ArcMode
        sta ArcN
        lda Temp4
        cmp #K_ARC
        bne EvDone
        lda Note
        sta DiagRow
        inc ArcMode
        lda Wait                ; 8 steps: 1 return, 12 steps: 2 returns
        lsr
        lsr
        tay
        dey
        sty ArcN
        tya
        asl
        sta ArcQ                ; beats to keep in mind
        lda Note
        sta ArcRow
        lda #4
        sta Wait
EvDone  ldx Temp4
        lda TightTab,x          ; how far may the next ball be?
        bne EvTight
        ldx Wait
        lda #3                  ; after 2 steps: up to 2 rows
        cpx #2
        beq EvTight
        lda #7                  ; after 4: up to 3 rows
EvTight sta Tight

CmpEnd  inc CStep
        lda CStep
        cmp #16
        bcc CmpX
        lda #0
        sta CStep
        inc CBar
        lda CBar
        and #7
        sta CBar
CmpX    rts

; --- choose the next row: a small step, then the nearest chord note
;     in a row that has no ball in it ----------------------------------
NextNote
        jsr RandBar
        and Tight               ; 1, 3 or 7
        tax
        lda Note
        clc
        adc Steps,x
        bpl NotLow
        eor #$FF
        clc
        adc #1
NotLow  cmp #ROWS
        bcc NoteOk
        sta Temp
        lda #2*(ROWS-1)
        sec
        sbc Temp
NoteOk  sta Temp
        ldx Tight
        dex
        bne Roomy
        tax                     ; little time: only a row next to the last
        lda Kind,x              ; one, so the paddle can cover both at once
        beq Found
        lda Note                ; that one is taken, so try the other side
        asl
        sec
        sbc Temp
        cmp #ROWS
        bcs NoRoom
        tax
        lda Kind,x
        beq Found
NoRoom  lda #0                  ; no free row: leave a rest
        sta Temp4
        rts
Found   stx Note
        rts
Roomy
        lda Prog
        ldx CBar
        jsr Chord
        lda ChordBit,y
        sta Temp2
        ldy #0
Near    lda Temp                ; up to two rows away, chord notes only
        clc
        adc Offs,y
        cmp #ROWS
        bcs NearNo
        tax
        lda Kind,x
        bne NearNo
        lda ChordTab,x
        and Temp2
        bne Found
NearNo  iny
        cpy #5
        bcc Near
FindFree ldy #0
Far     lda Temp                ; any free row
        clc
        adc Offs,y
        cmp #ROWS
        bcs FarNo
        tax
        lda Kind,x
        beq Found
FarNo   iny
        cpy #OFFS
        bcc Far
        bcs NoRoom

; chord number for progression A, bar X, in Y
Chord   asl
        asl
        sta Temp3
        txa
        and #3
        ora Temp3
        tay
        lda Progs,y
        tay
        cpx #7                  ; the last bar of the song's body: F, so that
        bne ChX                 ; it closes F, G, C
        lda Sects
        beq ChF
        bpl ChX
ChF     ldy #2
ChX     rts

; ======================================================================
; Backing track: drums and bass share the second voice
; ======================================================================
Backing inc BStep
        lda BStep
        cmp #16
        bcc BkBar
        lda #0
        sta BStep
        inc BBar
        lda BBar
        cmp #9
        beq BkBar
        and #7
        sta BBar
        bne BkBar
        lda Prog
        sta BProg
        lda Sects
        bpl BkBar
        lda #8                  ; the closing bars
        sta BBar
BkBar   lda BBar
        bpl BkPlay
        lda BStep               ; count-in
        and #3
        beq BkCount
        rts
BkCount jmp BkKick
BkPlay  cmp #8
        bcc BkSong
        tay
        lda BStep               ; closing bars: slow down on every beat
        and #3
        bne BkSame
        lda Tempo
        cmp #15
        bcs BkSame
        inc Tempo
BkSame  cpy #9
        beq BkFinal
        lda BStep
        tax
        lda OutBeat,x
        jmp BkCode
; Last bar: C in the bass under the long note, then the C chord runs up
; and a ball flies off for every note.
BkFinal lda BStep
        beq BkLow
        cmp #7
        bcc BkX
        beq BkLow
        cmp #15
        bcc BkRun
        jmp EndSong
BkRun   tax
        lda FinRow-8,x
        bmi BkX
        tax
        lda #K_FLY
        sta Kind,x
        lda #HIT_X
        sta Dist,x
        jsr PlayNote
        cpx #10
        bne BkX
        lda #1                  ; the top note rings
        sta Dec0
        rts
BkLow   ldx #0
        stx Kick
        ldy #4                  ; low C
        jsr BkNote
        lda #10*4+3
        sta Vol1
        rts
BkSong  ldx Mult                ; the better you play, the fuller it sounds
        lda BeatRow-1,x
        asl
        asl
        asl
        asl
        ora BStep
        tax
        lda Beats,x
BkCode  beq BkX
        cmp #1
        beq BkKick
        ldx #0
        stx Kick
        cmp #4
        beq BkBass
        tax
        lda DrumF-2,x
        sta AUDF1
        lda DrumV-2,x
        sta Vol1
        lda #8
        sta AUDC1
        lda #4
        sta Dec1
BkX     rts
BkKick  lda #6
        sta Kick
        sta AUDC1
        sta AUDF1
        lda #11*4+3
        sta Vol1
        lda #4
        sta Dec1
        rts
BkBass  ldy #3                  ; the first closing bar is G
        ldx BBar
        cpx #8
        beq BkNote
        lda BProg
        jsr Chord
BkNote  lda BassF,y
        sta AUDF1
        lda #1
        sta AUDC1
        sta Dec1
        lda #6*4+3
        sta Vol1
        rts

Sound   lda Vol0
        lsr
        lsr
        sta AUDV0
        lda Vol0
        sec
        sbc Dec0
        bcs Snd0
        lda #0
Snd0    sta Vol0
        lda Vol1
        lsr
        lsr
        sta AUDV1
        lda Vol1
        sec
        sbc Dec1
        bcs Snd1
        lda #0
Snd1    sta Vol1
        lda Kick                ; the kick drum's pitch drops quickly
        beq SndX
        clc
        adc #3
        cmp #32
        bcs SndX
        sta Kick
        sta AUDF1
SndX    rts

; ======================================================================
; Random numbers: 16-bit shift registers
; ======================================================================
RandMain ldy #0
        beq RandGo
RandBar ldy #Rnd-Rand
RandGo  sty Temp3
        lda #4
        sta Temp2
RandLp  ldy Temp3
        lda Rand+1,y
        lsr
        sta Rand+1,y
        lda Rand,y
        ror
        sta Rand,y
        bcc RandNo
        lda Rand+1,y
        eor #$B4
        sta Rand+1,y
RandNo  dec Temp2
        bne RandLp
        lda Rand,y
        rts

; ======================================================================
Colors  lda #0
        sta COLUBK
        ldx #COL_PAD
        ldy Mult
        lda WallTab-1,y
        sta WallCol
        lda BStep               ; walls pulse on the beat
        and #3
        bne NoPulse
        lda WallCol
        ora #$08
        sta WallCol
NoPulse lda FlashH
        beq NoFlH
        dec FlashH
        ldx HitCol
NoFlH   lda FlashM
        beq NoFlM
        dec FlashM
        lda #COL_MISS
        sta WallCol
NoFlM   stx COLUP0
        lda #$1C                ; score
        ldy Playing
        cpy #S_CARD
        bne ScCol
        lda #$9C
ScCol   sta COLUPF
        rts

; ======================================================================
; Tables for bank 1
; ======================================================================
; steps up and down the scale; the first two are for tight spots
Steps   .byte 1,-1,2,-2,1,-1,3,-3
Offs    .byte 0,1,-1,2,-2,3,-3,4,-4,5,-5,6,-6,7,-7,8,-8,9,-9,10,-10
OFFS    = *-Offs


; Per level: frames per step, 8-bar sections
TempoTab .byte 11,10,9,8,7,6
SectTab .byte 2,2,2,3,3,4
; Half pixels moved after each frame of a step, for 6 to 15 frames a step
SubRow  .byte 0,6,13,21,30,40,51,63,76,90
SubTab
        .byte 0,5,11,16,21,27
        .byte 0,5,9,14,18,23,27
        .byte 0,4,8,12,16,20,24,28
        .byte 0,4,7,11,14,18,21,25,28
        .byte 0,3,6,10,13,16,19,22,26,29
        .byte 0,3,6,9,12,15,17,20,23,26,29
        .byte 0,3,5,8,11,13,16,19,21,24,27,29
        .byte 0,2,5,7,10,12,15,17,20,22,25,27,30
        .byte 0,2,5,7,9,11,14,16,18,21,23,25,27,30
        .byte 0,2,4,6,9,11,13,15,17,19,21,23,26,28,30
; The arc, per level: movement along the tables, and height of one row
ArcHi   .byte 2,3,3,4,4,5
ArcLo   .byte 233,51,142,0,146,85
ArcRise .byte 47,51,57,64,73,85
ArcTo   .byte 2,4,5,1,1,3,3,5,5,7,7      ; row an arc ball returns to
ArcDir  .byte 0,0,0,0,0,1,1,2,2,2,2      ; 0 high, 1 lower, 2 downwards
ArcX
        .byte 20,20,21,22,22,23,23,24,25,26,26,27,28,29,30,30
        .byte 31,32,33,34,35,36,37,37,38,39,40,41,42,43,44,45
        .byte 46,47,48,49,50,50,51,52,53,54,55,56,57,58,59,60
        .byte 61,62,63,64,65,66,67,68,69,70,71,72,73,74,74,75
        .byte 76,77,78,79,80,81,82,83,84,84,85,86,87,88,89,90
        .byte 90,91,92,93,94,95,95,96,97,98,98,99,100,101,101,102
        .byte 103,103,104,105,105,106,107,107,108,108,109,109,110,111,111,112
        .byte 112,113,113,113,114,114,115,115,116,116,116,117,117,117,118,118
        .byte 118,118,119,119,119,119,119,119,120,120,120,120,120,120,120,120
        .byte 120,120,120,120,120,120,120,119,119,119,119,119,119,118,118,118
        .byte 117,117,117,116,116,116,115,115,114,114,114,113,113,112,112,111
        .byte 110,110,109,109,108,107,107,106,105,104,104,103,102,101,100,100
        .byte 99,98,97,96,95,94,93,92,91,90,89,88,87,86,85,84
        .byte 83,82,81,80,78,77,76,75,74,73,71,70,69,68,66,65
        .byte 64,62,61,60,58,57,56,54,53,52,50,49,48,46,45,43
        .byte 42,40,39,38,36,35,33,32,30,29,27,26,24,23,21,20
ArcH
        .byte 0,4,6,9,11,13,15,17,19,21,22,24,26,27,29,31
        .byte 32,34,35,37,38,40,41,42,44,45,47,48,49,50,52,53
        .byte 54,55,56,57,59,60,61,62,63,64,65,66,67,68,69,70
        .byte 71,71,72,73,74,75,76,76,77,78,79,79,80,81,81,82
        .byte 83,83,84,85,85,86,86,87,87,88,88,89,89,90,90,90
        .byte 91,91,92,92,92,93,93,93,93,94,94,94,94,95,95,95
        .byte 95,95,95,96,96,96,96,96,96,96,96,96,96,96,96,96
        .byte 96,96,96,96,95,95,95,95,95,95,95,94,94,94,94,94
        .byte 93,93,93,92,92,92,92,91,91,90,90,90,89,89,89,88
        .byte 88,87,87,86,86,85,85,84,84,83,83,82,82,81,81,80
        .byte 80,79,78,78,77,77,76,75,75,74,73,73,72,71,71,70
        .byte 69,69,68,67,66,66,65,64,63,63,62,61,60,60,59,58
        .byte 57,56,56,55,54,53,52,51,51,50,49,48,47,46,45,45
        .byte 44,43,42,41,40,39,38,37,37,36,35,34,33,32,31,30
        .byte 29,28,27,26,26,25,24,23,22,21,20,19,18,17,16,15
        .byte 14,13,12,11,10,9,9,8,7,6,5,4,3,2,1,0
Notes   .byte 0,1,2,3,4,3               ; steps each kind lasts
DecTab  .byte 0,2,6,6,6,0,2,2           ; how fast each kind fades
TightTab .byte 0,0,1,0,1,1,0,0

; The C major pentatonic notes that the TIA can play within 17 cents.
; Voice 12 is 5240/(F+1) Hz, voice 4 is 15720/(F+1) Hz. No G4: it is 48
; cents off.    A3  C4  D4  E4  A4  C5  D5  E5  G5  A5  C6
NoteC   .byte 12, 12, 12, 12, 12,  4,  4,  4,  4,  4,  4
NoteF   .byte 23, 19, 17, 15, 11, 29, 26, 23, 19, 17, 14
RowCol  ROW_COLOURS
IdleTab .byte 2,3,4,5,6,7,6,5,4,3,2

RowY    ROW_LINES

; Chords: 0 = C, 1 = A minor, 2 = F, 3 = G. The bass plays C3, A2, F2 and
; B2, which the TIA hits within 3 cents. (Its low G is 31 cents off.)
ChordBit .byte 1,2,4,8
BassF   .byte 15,18,23,16,31    ; and low C for the end
;             A3    C4      D4    E4    A4    C5      D5    E5
ChordTab .byte 2|4, 1|2|4,  8,    1|2,  2|4,  1|2|4,  8,    1|2
;             G5    A5    C6
        .byte 1|8,  2|4,  1|2|4
Progs   .byte 0,1,2,3           ; C  Am F  G
        .byte 1,2,0,3           ; Am F  C  G
        .byte 0,3,1,2           ; C  G  Am F
        .byte 2,3,1,0           ; F  G  Am C

; Rhythm cells of 4 steps, or 8 and 12. Each event is (steps << 4) | kind.
;             one  two  2+1  3    4    bar  45   off  arc  arc2 half
Cell1   .byte $41,$21,$22,$43,$44,$45,$46,$20,$87,$C7,$81
Cell2   .byte $00,$21,$21,$00,$00,$00,$00,$21,$00,$00,$00
; Every level draws its cells from 16 choices.
CellPick .byte 10,10,10,10,0,0,0,0,0,0,0,5,5,1,2,2
        .byte 10,10,0,0,0,0,0,1,1,2,2,3,5,6,6,8
        .byte 10,0,0,0,1,1,1,2,2,3,3,4,5,6,8,8
        .byte 0,0,0,0,1,1,1,2,2,3,3,4,5,6,8,8
        .byte 0,0,1,1,1,2,2,2,3,3,4,5,6,8,9,7
        .byte 1,1,1,2,2,2,3,3,4,4,5,6,8,9,9,7

; Backing track, thin to full: 1 kick, 2 snare, 3 hat, 4 bass
Beats   .byte 1,0,0,0,4,0,4,0,1,0,4,0,4,0,0,0
        .byte 1,0,4,0,2,0,4,0,1,0,4,4,2,0,4,0
        .byte 1,3,4,3,2,3,4,4,1,3,4,4,2,3,4,3
DrumF   .byte 7,0
DrumV   .byte 8*4+3,4*4+3
WallTab .byte $06,$94,$64,$26   ; wall colour and backing for each multiplier
BeatRow .byte 0,1,1,2


; Closing melodies: four beats and the last note, all rows of the scale
OutRow  .byte 9,8,7,6,5,0,0,0           ; A G E D C, down
        .byte 6,7,8,9,10,0,0,0          ; D E G A C, up
        .byte 2,3,4,6,5,0,0,0           ; D E A D C
        .byte 4,3,0,2,1,0,0,0           ; A E A D C, low
OutBeat .byte 1,0,4,0,2,0,4,0,1,0,4,0,2,2,2,2
FinRow  .byte 1,3,5,7,8,10,$FF          ; C E C E G C
        echo "Bank 1 left:", $FFE0-*
        BANK_ENDS $2000
