; ---------------------------------------------------------------------
; Atari Music Game - step 2: music generator and ball types
; Atari 2600, NTSC, 4K. Paddle controller in the left port.
;
; Build:  dasm game.asm -f3 -ogame.bin -Ivcs -lgame.lst -sgame.sym
;
; How it works
; ------------
; Everything runs on one music clock. A "step" is a sixteenth note and
; lasts 8, 7 or 6 frames, depending on the level. A ball covers exactly
; 16 pixels per step, so its position is worked out from the number of
; steps left until it is due. That means every ball lands on the beat.
;
; The composer works LEAD steps ahead of the backing track. It picks a
; note, and launches it as a ball that arrives when the note is due.
;
; The field has 11 rows, one per note, each 16 lines high:
;   player 1 + missile 1  the balls of a row, moved again for every row
;   player 0              the paddle
;   missile 0             the 45 degree or arc ball, free to cross the rows
;   playfield             a black strip at the far left that hides balls
;                         as the paddle absorbs them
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
FIELD_H   = ROWS*ROW_H  ; 176, plus 2 walls and 2 blank lines = 192
WALL_H    = 7
BLOCK_Y   = 5           ; first ball line inside a row
BLOCK_H   = 11
PAD_H     = 24
PAD_X     = 16
PAD_MAX   = FIELD_H-PAD_H
HIT_X     = PAD_X+4     ; a ball touches the paddle here
LEAD      = 9           ; steps from launch to paddle
GRACE     = 4           ; frames after the beat in which a hit counts
NO_DIAG   = $F0

; ball kinds: 1-4 = that many short notes in a row
K_BAR     = 5           ; long note, 3 steps long
K_DIAG    = 6           ; 45 degree ball
K_ARC     = 7           ; flies out in an arc when hit, and comes back
ARC_STEPS = 4           ; time from a hit to the return
UNMASK    = $80         ; in Kind: let the ball be seen left of the paddle

COL_WALL0 = $04
COL_MISS  = $44
COL_PAD   = $0E

; ======================================================================
        seg.u vars
        org $80
; per row; row 0 is the lowest note, at the bottom
Dist    ds ROWS         ; steps until the first ball of the group is due
Kind    ds ROWS         ; 0 = empty
PosP    ds ROWS         ; kernel: player 1 position  (fine<<4 | coarse)
PosM    ds ROWS         ; kernel: missile 1 position
Ctl     ds ROWS         ; kernel: copies, missile on (bit 3), unmask (7)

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
BBar    ds 1
Wait    ds 1            ; steps to the next launch
Event2  ds 1            ; second half of a two-part cell
Note    ds 1            ; last row composed
Tight   ds 1            ; limits the next step: 1 near, 3 middle, 7 far
Level   ds 1
Meter   ds 1
Tempo   ds 1            ; frames per step
Phase   ds 1            ; frame in step
Sub     ds 1            ; pixels moved in this step
PadRaw  ds 1
PadTop  ds 1
PadTop1 ds 1            ; PadTop-1, for the kernel
DiagY   ds 1
DiagD   ds 1            ; steps until due
DiagRow ds 1            ; row, bit 7 = comes from below
DiagX   ds 1
ArcMode ds 1            ; 0 = 45 degree ball, 1 = arc ball coming, 2 = in its arc
ArcN    ds 1            ; returns left
ArcFrom ds 1            ; row it was last hit in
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
PadGfx  ds 1            ; kernel
Mask    ds 1            ; kernel
RowEnd  ds 1            ; kernel
Row     ds 1            ; kernel
Temp    = PadGfx        ; shared with the kernel
Temp2   = Mask
Temp3   = RowEnd
Temp4   = Row
        echo "RAM free, stack included:", $100-*

; ======================================================================
        seg code
        org $F000

Start   CLEAN_START
        lda #1
        sta Rand
        lda #%00000100          ; playfield hides balls
        sta CTRLPF
        lda #$30                ; 8 pixel wide missile
        sta NUSIZ0
        lda #1
        sta VDELP1              ; player 1 changes along with player 0
        jsr NewGame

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
        lda #43
        sta TIM64T
        jsr Rows
        jsr Diagonal
        ldx #0
        lda #PAD_X
        jsr SetX
        ldx #2
        lda DiagX
        jsr SetX
        sta WSYNC
        sta HMOVE
        jsr Colors
        sta HMCLR
WaitVB  lda INTIM
        bne WaitVB

        ; --- top wall ---
        sta WSYNC
        lda #%10000000          ; paddle input still grounded
        sta VBLANK
        lda #$FF
        sta PF0
        sta PF1
        sta PF2
        ldx #WALL_H
TopWall sta WSYNC
        dex
        bne TopWall
        stx PF0                 ; one blank line between wall and field
        stx PF1
        stx PF2
        stx COLUPF              ; from here the playfield is a black mask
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
        sta PF0
        lda PadGfx
        sta GRP0
        ldx Row
        dex
        bpl RowOk
        jmp FieldEnd
RowOk   stx Row
        lda PosP,x
        sta HMP1
        lda PosM,x
        sta HMM1
        lda Ctl,x
        sta NUSIZ1
        lda RowCol,x
        sta COLUP1
        lda PosP,x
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
        lda PosM,x
        and #15
        sec
        sta WSYNC               ; --- line 3
PlaceM  sbc #1
        bne PlaceM
        sta RESM1
        sta WSYNC               ; --- line 4
        sta HMOVE
        iny
        iny
        iny
        lda Ctl,x
        asl
        lda #$FF
        sta GRP1                ; shows once GRP0 is written on line 5
        adc #0                  ; bit 7 set: 0, clear: $FF
        sta Mask
        lda Ctl,x
        lsr
        lsr
        tax                     ; bit 1 = missile 1 on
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
        lda Mask
        sta PF0                 ; left strip on ...
        lda INPT0
        bmi Chg5
        sty PadRaw
Chg5    lda #0
        sta PF0                 ; ... and off before the right half
        iny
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
        lda WallCol
        ldy #$FF
        ldx #WALL_H
        sta WSYNC
        sta COLUPF
        sty PF0
        sty PF1
        sty PF2
BotWall sta WSYNC
        dex
        bne BotWall
        lda #%10000010
        sta VBLANK
        lda #0
        sta PF0
        sta PF1
        sta PF2

        ; --- overscan: game and music ---
        lda INTIM               ; Timer note: a timer that has run out must be
                                ; read before it is set again. If it is set on
                                ; the exact cycle that it wraps, it stays in
                                ; fast mode and the frame length goes wrong.
        lda #36
        sta TIM64T
        inc Frame
        jsr ReadInput
        jsr Clock
        jsr Judge
        jsr Sound
WaitOS  lda INTIM
        bne WaitOS
        jmp MainLoop

; ======================================================================
; Put object X (0 = player 0, 2 = missile 0) at pixel A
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
        lda Frame               ; the moment you press picks the song
        eor PadRaw
        sta Rand+1
        lda Frame
        ora #1
        sta Rand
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
        ldy #ROWS/2
        ldx #ROWS-1
RobLp   lda Kind,x
        and #7
        beq RobNo
        cmp #K_BAR
        bne RobCnt
        lda #3
RobCnt  clc
        adc Dist,x              ; 0 or less: all its notes are over
        beq RobNo
        bmi RobNo
        lda Dist,x
        clc
        adc #8
        cmp Temp
        bcs RobNo
        sta Temp
        txa
        tay
RobNo   dex
        bpl RobLp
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
        sta Meter
        sta Phase
        sta Sub
        sta Vol0
        sta Vol1
        sta Kick
        sta Pend
        sta FlashH
        sta FlashM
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
        lda #7
        sta Tight
        lda #1
        sta Playing
        sta Wait
        lda #5
        sta Note
        lda #15-LEAD            ; the backing track runs LEAD steps behind,
        sta BStep               ; with two drum beats to count you in
        lda #$FF
        sta BBar
        lda #8
        sta Tempo
        lda #7
        sta Phase               ; first step on the next frame
        rts

; ======================================================================
; Music clock
; ======================================================================
Clock   lda Playing
        bne ClkRun
        rts
ClkRun  inc Phase
        lda Phase
        cmp Tempo
        bcc ClkNew
        ldx Level
        lda TempoTab,x
        sta Tempo
        lda #0
        sta Phase
        jsr Advance
        jsr Backing
        jmp ClkSub
ClkNew  cmp #1                  ; compose one frame later, to share the load
        bne ClkSub
        jsr Compose
ClkSub  lda Tempo               ; 8, 7 or 6
        and #3                  ; 0, 3 or 2
        asl
        asl
        asl
        ora Phase
        tax
        lda SubTab,x
        sta Sub
        rts

; --- every ball is one step closer; is one due now? -------------------
Advance ldx #ROWS-1
AdvLp   lda Kind,x
        beq AdvNo
        dec Dist,x
        bne AdvLate
        ora #UNMASK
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
        bcs Miss
JudgeX  rts

Hit     lda NoteC,x
        sta AUDC0
        lda NoteF,x
        sta AUDF0
        lda #12*4+3
        sta Vol0
        ldy Pend
        lda DecTab,y
        sta Dec0
        lda RowCol,x
        sta HitCol
        lda #6
        sta FlashH
        cpy #K_DIAG
        bne HitRow
        lda ArcN
        beq DiagHit
        dec ArcN                ; arc ball: send it out again
        lda #2
        sta ArcMode
        stx ArcFrom
        lda ArcTo,x
        sta DiagRow
        lda #ARC_STEPS
        sta DiagD
        bne HitCnt
DiagHit lda #$80                ; otherwise it is gone at once
        sta DiagD
        bne HitCnt
HitRow  lda Kind,x              ; hide it behind the paddle
        and #7
        sta Kind,x
        cpy #K_BAR
        bne HitCnt
        lda Dist,x              ; hold a long note until its last step
        cmp #-2
        bne HitCnt
        lda #1
        sta Dec0
HitCnt  lda #0
        sta Pend
        inc Meter
        lda Meter
        cmp #32
        bcc JudgeX
        lda #0
        sta Meter
        lda Level
        cmp #2
        bcs JudgeX
        inc Level
        rts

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
MisRow  lda Kind,x
        ora #UNMASK
        sta Kind,x
MisCnt  lda #0
        sta Pend
        lda #6
        sta FlashM
        lda Meter
        sec
        sbc #4
        bcs MisSet
        lda Level
        beq MisSet              ; A = 0
        dec Level
        lda #16
MisSet  sta Meter
        rts

; ======================================================================
; Composer: runs once a step, LEAD steps ahead of the backing track
; ======================================================================
Compose lda CStep
        bne CmpGo
        ; --- new bar ---
        lda CBar
        bne SameSec
        ldx #3                  ; new section every 8 bars: two new bars, A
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
        bne DoEvent
        jsr RandBar             ; pick a rhythm cell, 4 steps long
        ldy CStep
        cpy #12
        bne CellAny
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
        beq EvOk
        lda #4
        sta Wait
        lda #1
EvOk    sta Temp4
        jsr NextNote
        ldx Note
        lda Temp4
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
ArcEnd  ldx Note                ; carry on from the row it ends in
        lda ArcTo,x
        sta Note
        dey
        bne ArcEnd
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
        ldy #0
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
        rts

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
        and #7
        sta BBar
        bne BkBar
        lda Prog
        sta BProg
BkBar   lda BBar
        bpl BkPlay
        lda BStep               ; count-in
        and #3
        bne BkX
        beq BkKick
BkPlay  lda Level
        asl
        asl
        asl
        asl
        ora BStep
        tax
        lda Beats,x
        beq BkX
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
BkBass  lda BProg
        ldx BBar
        jsr Chord
        lda BassF,y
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
; Work out what the kernel draws in every row
; x = HIT_X + 16*Dist - Sub is the left edge of the group's first ball.
; ======================================================================
Rows    ldx #ROWS-1
RowsLp  lda Kind,x
        beq Empty
        and #7
        sta Temp3               ; kind
        cmp #K_BAR
        bne RowCnt
        lda #3
RowCnt  sta Temp                ; balls left
        lda Dist,x
        asl
        asl
        asl
        asl
        clc
        adc #HIT_X
        sec
        sbc Sub
RowGone beq Drop                ; ball fully off the left edge?
        cmp #$C0
        bcc RowOn
Drop    clc
        adc #16
        dec Temp
        bne RowGone
        lda #0
        sta Kind,x
        beq Empty
RowOn   cmp #160
        bcs Empty               ; not on screen yet
        tay
        lda PTab,y
        sta PosP,x
        sty Temp2
        lda #159                ; how many balls are on screen so far?
        sec
        sbc Temp2
        lsr
        lsr
        lsr
        lsr
        clc
        adc #1
        cmp Temp
        bcc RowVis
        lda Temp
RowVis  tay
        lda Kind,x
        and #UNMASK
        ora Copies,y
        sta Ctl,x
        lda Temp3
        cmp #K_BAR
        beq RowBar
        lda Temp2               ; fourth ball: missile copies 16 along
        clc
        adc #17
RowMis  tay
        lda PTab,y
        sta PosM,x
        dex
        bpl RowsLp
        rts
RowBar  lda Ctl,x               ; long note: missiles fill the gaps
        ora #8
        sta Ctl,x
        lda Temp2
        clc
        adc #9
        bne RowMis
Empty   lda PTab+4              ; parked behind the black strip
        sta PosP,x
        sta PosM,x
        lda #$30
        sta Ctl,x
        dex
        bmi RowsX
        jmp RowsLp
RowsX   rts

; ======================================================================
; The 45 degree ball. It moves 2 lines per pixel, which looks like 45
; degrees because Atari pixels are about twice as wide as they are tall.
; It bounces off the walls and always ends at the height of its note.
; ======================================================================
Diagonal
        lda DiagD
        cmp #$80
        beq NoDiag
        ldy ArcMode
        cpy #2
        bne DiagStr
        cmp #0
        beq DiagStr             ; back at the paddle
        bpl InArc
DiagStr asl
        asl
        asl
        asl
        clc
        adc #HIT_X
        sec
        sbc Sub
        cmp #3
        bcc DiagOff
        cmp #$C0
        bcc DiagOn
DiagOff lda #$80
        sta DiagD
NoDiag  lda #NO_DIAG
        sta DiagY
        lda #80
        sta DiagX
        rts
DiagOn  cmp #160
        bcs NoDiag
        sta DiagX
        inc DiagX               ; missiles sit one pixel left of players
        sec
        sbc #HIT_X
        bcs DiagFar
        lda #0
DiagFar ldy ArcMode
        beq DiagAng
        lda #0                  ; an arc ball comes in straight
DiagAng sta Temp                ; pixels to go = half lines to go
        lda DiagRow
        and #15
        tax
        lda RowY,x
        lsr                     ; (RowY-5)/2, 0 to 80
        sec
        sbc #BLOCK_Y/2
        ldy DiagRow
        bpl DiagDn
        eor #$FF                ; mirror: 80 - A
        clc
        adc #81
DiagDn  clc
        adc Temp
        cmp #160
        bcc Fold
        sbc #160
Fold    cmp #81
        bcc FoldOk
        eor #$FF
        clc
        adc #161
FoldOk  cpy #0
        bpl DiagSet
        eor #$FF
        clc
        adc #81
DiagSet asl
        adc #BLOCK_Y
        sta DiagY
        rts

; In its arc: out and back sideways along a parabola, while it moves
; evenly from the row it was hit in to the row it will return to.
InArc   eor #$FF
        clc
        adc #ARC_STEPS+1        ; steps since the hit
        asl
        asl
        asl
        asl
        adc Sub
        sta Temp                ; 0 to 63
        tay
        lda ArcX,y
        clc
        adc #HIT_X+1            ; missiles sit one pixel left of players
        sta DiagX
        lda ArcFrom
        sec
        sbc DiagRow             ; rows to go down
        php
        bcs ArcDn
        eor #$FF
        adc #1
ArcDn   tay
        lda #0                  ; rows * 16 lines * Temp/64
ArcMul  clc
        adc Temp
        dey
        bne ArcMul
        lsr
        lsr
        ldx ArcFrom
        plp
        bcs ArcAdd
        eor #$FF                ; moving up: subtract
        sec
        adc RowY,x
        sta DiagY
        rts
ArcAdd  clc
        adc RowY,x
        sta DiagY
        rts

; ======================================================================
Colors  lda #0
        sta COLUBK
        ldx #COL_PAD
        ldy Level
        lda WallTab,y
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
        lda WallCol
        sta COLUPF
        rts

; ======================================================================
; Tables
; ======================================================================
        align 256
; Object positions for the kernel, one byte per pixel: the high half is
; the fine move, the low half counts turns of the 5-cycle placing loop.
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

; steps up and down the scale; the first two are for tight spots
Steps   .byte 1,-1,2,-2,1,-1,3,-3
Offs    .byte 0,1,-1,2,-2,3,-3,4,-4,5,-5,6,-6,7,-7,8,-8,9,-9,10,-10
OFFS    = *-Offs

ArcX                            ; distance from the paddle in an arc
X       set 0
        repeat 64
        .byte X*(64-X)/16
X       set X+1
        repend

; Pixels moved after each frame of a step.  8 frames, -, 6 and 7 frames
SubTab  .byte 0,2,4,6,8,10,12,14
        .byte 0,0,0,0,0,0,0,0
        .byte 0,3,5,8,11,13,0,0
        .byte 0,2,5,7,9,11,14,0
TempoTab .byte 8,7,6

Notes   .byte 0,1,2,3,4,3               ; steps each kind lasts
Copies  .byte $30,$30,$31,$33,$3B       ; for 0 to 4 balls on screen
DecTab  .byte 0,2,6,6,6,0,2,2           ; how fast each kind fades
TightTab .byte 0,0,1,0,1,1,0,0

        align 256
; The C major pentatonic notes that the TIA can play within 17 cents.
; Voice 12 is 5240/(F+1) Hz, voice 4 is 15720/(F+1) Hz. No G4: it is 48
; cents off.    A3  C4  D4  E4  A4  C5  D5  E5  G5  A5  C6
NoteC   .byte 12, 12, 12, 12, 12,  4,  4,  4,  4,  4,  4
NoteF   .byte 23, 19, 17, 15, 11, 29, 26, 23, 19, 17, 14
RowCol  .byte $86,$98,$A8,$B8,$C8,$D8,$1A,$2A,$3A,$4A,$5A
ArcTo   .byte 3,4,5,5,1,8,3,4,5,7,7      ; row an arc ball returns to
IdleTab .byte 2,3,4,5,6,7,6,5,4,3,2

RowY                            ; top line of the ball in each row
Y       set ROWS-1
        repeat ROWS
        .byte Y*ROW_H+BLOCK_Y
Y       set Y-1
        repend
EndTab
Y       set ROWS-1
        repeat ROWS
        .byte Y*ROW_H+ROW_H
Y       set Y-1
        repend

; Chords: 0 = C, 1 = A minor, 2 = F, 3 = G. The bass plays C3, A2, F2 and
; B2, which the TIA hits within 3 cents. (Its low G is 31 cents off.)
ChordBit .byte 1,2,4,8
BassF   .byte 15,18,23,16
;             A3    C4      D4    E4    A4    C5      D5    E5
ChordTab .byte 2|4, 1|2|4,  8,    1|2,  2|4,  1|2|4,  8,    1|2
;             G5    A5    C6
        .byte 1|8,  2|4,  1|2|4
Progs   .byte 0,1,2,3           ; C  Am F  G
        .byte 1,2,0,3           ; Am F  C  G
        .byte 0,3,1,2           ; C  G  Am F
        .byte 2,3,1,0           ; F  G  Am C

; Rhythm cells of 4 steps, or 8 and 12 for the arc ball. Each event is (steps << 4) | kind.
Cell1   .byte $41,$21,$22,$43,$44,$45,$46,$20,$87,$C7
Cell2   .byte $00,$21,$21,$00,$00,$00,$00,$21,$00,$00
CellPick .byte 0,0,0,0,1,1,1,2,2,3,3,4,5,6,8,8
        .byte 0,0,1,1,1,2,2,2,3,3,4,5,6,8,9,7
        .byte 1,1,1,2,2,2,3,3,4,4,5,6,8,9,9,7

; Backing track for each level: 1 kick, 2 snare, 3 hat, 4 bass
Beats   .byte 1,0,0,0,4,0,4,0,1,0,4,0,4,0,0,0
        .byte 1,0,4,0,2,0,4,0,1,0,4,4,2,0,4,0
        .byte 1,3,4,3,2,3,4,4,1,3,4,4,2,3,4,3
DrumF   .byte 7,0
DrumV   .byte 8*4+3,4*4+3
WallTab .byte $04,$64,$14

        echo "ROM used:", *-$F000
        org $FFFC
        .word Start
        .word Start
