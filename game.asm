; ---------------------------------------------------------------------
; Atari Music Game - step 1: playable core
; Atari 2600, NTSC, 4K. Paddle controller in the left port.
;
; Build:  dasm game.asm -f3 -ogame.bin -Ivcs -lgame.lst -sgame.sym
;         (vcs = folder holding DASM's machines/atari2600 includes)
; ---------------------------------------------------------------------
        processor 6502
        include "vcs.h"
        include "macro.h"

; --- Test switch: -DAUTOPLAY=1 makes the paddle follow the ball -------
        ifnconst AUTOPLAY
AUTOPLAY = 0
        endif

; --- Layout. Vertical positions are lines inside the play field. ------
WALL_H    = 8           ; wall height, top and bottom
FIELD_H   = 176         ; 8 + 176 + 8 = 192 visible lines
PAD_H     = 24
PAD_X     = 16
PAD_W     = 4
BALL_H    = 12
BALL_X0   = 152         ; ball enters at the right edge
PAD_MAX   = FIELD_H-PAD_H

NOTES     = 12          ; one lane per note
SPEEDS    = 5
HITS_UP   = 8           ; hits in a row before the ball speeds up

COL_BG    = $00
COL_WALL  = $04
COL_PAD   = $0C
COL_MISS  = $40

; --- RAM --------------------------------------------------------------
        seg.u vars
        org $80
Frame     ds 1
Playing   ds 1          ; 0 = waiting for the button
Rand      ds 2          ; 16-bit shift register, never zero
PadRaw    ds 1          ; line on which the paddle input charged
PadTop    ds 1
BallTop   ds 1
BallX     ds 1
BallXLo   ds 1          ; fraction of BallX
Note      ds 1          ; lane and pitch of the current ball, 0 = lowest
Speed     ds 1
Streak    ds 1
NoteVol   ds 1          ; volume * 4, so notes fade slowly
FlashHit  ds 1
FlashMiss ds 1
BallCol   ds 1
HitCol    ds 1
Temp      ds 1

; ----------------------------------------------------------------------
        seg code
        org $F000

Start   CLEAN_START
        lda #1
        sta Rand
        lda #%00000001          ; reflected playfield
        sta CTRLPF
        lda #COL_WALL
        sta COLUPF
        jsr NewGame

; ======================================================================
MainLoop
        ; --- 3 lines of vertical sync ---
        lda #%10000010          ; blank the beam, ground the paddle input
        sta VBLANK
        lda #2
        sta WSYNC
        sta VSYNC
        sta WSYNC
        sta WSYNC
        lda #0
        sta WSYNC
        sta VSYNC

        ; --- 37 lines of vertical blank ---
        lda #43
        sta TIM64T
        inc Frame
        jsr ReadInput
        jsr MoveBall
        jsr UpdateSound
        jsr SetColors
        lda #PAD_X
        ldx #0
        jsr SetX
        lda BallX
        ldx #1
        jsr SetX
        sta WSYNC
        sta HMOVE
WaitVB  lda INTIM
        bne WaitVB

        ; --- top wall ---
        sta WSYNC
        lda #%10000000          ; beam on, paddle input still grounded
        sta VBLANK
        lda #$FF
        sta PF0
        sta PF1
        sta PF2
        ldx #WALL_H
TopWall dex
        beq TopDone
        sta WSYNC
        jmp TopWall
TopDone ldy #0
        ldx #0
        lda #0
        sta PadRaw
        sta WSYNC
        sta VBLANK              ; release the paddle input: it starts to charge
        sta PF0
        sta PF1
        sta PF2
        jmp Field

        ; --- play field, one line per pass, Y = line ---
        align 256
Field   lda INPT0               ; bit 7 turns on once the input has charged
        bmi Charged
        sty PadRaw
Charged tya
        sec
        sbc PadTop
        cmp #PAD_H
        lda #0
        bcs NoPad
        lda #$F0
NoPad   tax
        tya
        sec
        sbc BallTop
        cmp #BALL_H
        bcc IsBall
        lda #0
        beq Draw
IsBall  sty Temp
        tay
        lda BallGfx,y
        ldy Temp
Draw    sta WSYNC
        stx GRP0
        sta GRP1
        iny
        cpy #FIELD_H
        bne Field

        ; --- bottom wall ---
        lda #$FF
        ldx #0
        sta WSYNC
        stx GRP0
        stx GRP1
        sta PF0
        sta PF1
        sta PF2
        ldx #WALL_H
BotWall sta WSYNC
        dex
        bne BotWall

        ; --- 30 lines of overscan ---
        lda #%10000010
        sta VBLANK
        lda #0
        sta PF0
        sta PF1
        sta PF2
        ldx #29
Over    sta WSYNC
        dex
        bne Over
        jmp MainLoop

; ======================================================================
; Paddle position, paddle button and console switches
; ======================================================================
ReadInput
        lda SWCHB               ; RESET returns to the waiting screen
        lsr
        bcs NoReset
        jsr NewGame
NoReset
        lda Playing
        bne ReadPad
        if AUTOPLAY
        lda Frame
        cmp #60
        bcc ReadPad
        else
        lda SWCHA               ; bit 7 low = left paddle button pressed
        bmi ReadPad
        endif
        lda Frame               ; the moment you press picks the song
        eor PadRaw
        sta Rand+1
        lda Frame
        ora #1
        sta Rand
        inc Playing
        jsr NewBall

ReadPad
        if AUTOPLAY
        lda BallTop
        clc
        adc #BALL_H/2
        else
        lda PadRaw              ; line that the middle of the paddle points at
        endif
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
        adc #0                  ; round up, so it can reach the bottom
        cmp #PAD_MAX
        bcc PadSet
        lda #PAD_MAX
PadSet  sta PadTop
        rts

; ======================================================================
; Ball movement, hits and misses
; ======================================================================
MoveBall
        lda Playing
        bne Moving
        rts
Moving  ldx Speed
        sec
        lda BallXLo
        sbc SpeedLo,x
        sta BallXLo
        lda BallX
        sbc SpeedHi,x
        sta BallX
        bcs OnScreen
        jmp Missed              ; went off the left edge
MoveEnd rts

OnScreen
        cmp #PAD_X+PAD_W+1      ; close enough to touch the paddle?
        bcs MoveEnd
        cmp #PAD_X-3            ; already past it?
        bcc MoveEnd
        lda BallTop             ; touching if BallTop+BALL_H > PadTop ...
        clc
        adc #BALL_H-1
        cmp PadTop
        bcc MoveEnd
        lda PadTop              ; ... and PadTop+PAD_H > BallTop
        clc
        adc #PAD_H-1
        cmp BallTop
        bcc MoveEnd

        ; hit: play this ball's note
        ldx Note
        lda NoteC,x
        sta AUDC0
        lda NoteF,x
        sta AUDF0
        lda #12*4+3
        sta NoteVol
        lda BallCol
        sta HitCol
        lda #10
        sta FlashHit
        inc Streak
        lda Streak
        cmp #HITS_UP
        bcc NewBall
        lda #0
        sta Streak
        ldx Speed
        cpx #SPEEDS-1
        bcs NewBall
        inc Speed
        jmp NewBall

Missed  lda #0                  ; miss: the note stays silent
        sta Streak
        lda #8
        sta FlashMiss
        lda Speed
        beq NewBall
        dec Speed
        ; fall through

; --- next ball: a random step up or down from the last note -----------
NewBall jsr Random
        and #7
        tax
        lda Note
        clc
        adc Steps,x
        bpl NotLow
        eor #$FF                ; bounce off the ends of the range
        clc
        adc #1
NotLow  cmp #NOTES
        bcc NoteOk
        sta Temp
        lda #2*(NOTES-1)
        sec
        sbc Temp
NoteOk  sta Note
PutBall ldx Note
        lda LaneTop,x
        sta BallTop
        lda NoteCol,x
        sta BallCol
        lda #BALL_X0
        sta BallX
        lda #0
        sta BallXLo
        rts

NewGame lda #0
        sta Playing
        sta Speed
        sta Streak
        sta NoteVol
        sta FlashHit
        sta FlashMiss
        lda #NOTES/2
        sta Note
        jmp PutBall

; 16-bit Galois shift register, stepped 3 times. Result in A.
Random  ldx #3
RandLp  lsr Rand+1
        ror Rand
        bcc RandNo
        lda Rand+1
        eor #$B4
        sta Rand+1
RandNo  dex
        bne RandLp
        lda Rand
        rts

; ======================================================================
UpdateSound
        lda NoteVol
        beq SndOut
        dec NoteVol
        lsr
        lsr
SndOut  sta AUDV0
        rts

SetColors
        ldx #COL_BG
        lda FlashMiss
        beq NoMissF
        dec FlashMiss
        ldx #COL_MISS
NoMissF stx COLUBK
        ldx #COL_PAD
        lda FlashHit
        beq NoHitF
        dec FlashHit
        ldx HitCol
NoHitF  stx COLUP0
        lda BallCol
        ldx Playing
        bne BallSet
        lda Frame               ; blink the ball while waiting
        and #%00100000
        beq BallSet
        lda #COL_WALL
        bne BallPut
BallSet lda BallCol
BallPut sta COLUP1
        rts

; --- Put object X (0 or 1 = player) at horizontal position A ----------
        align 256
SetX    clc
        adc #3                  ; makes 0 the left edge of the screen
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
; Tables
; ======================================================================
BallGfx .byte %00111100
        .byte %01111110
        .byte %01111110
        .byte %11111111
        .byte %11111111
        .byte %11111111
        .byte %11111111
        .byte %11111111
        .byte %11111111
        .byte %01111110
        .byte %01111110
        .byte %00111100

; The C major pentatonic notes that the TIA can play within about 17
; cents of true pitch. G4 is left out: the nearest pitch is 48 cents off.
; Voice 12 gives 5240/(F+1) Hz and voice 4 gives 15720/(F+1) Hz.
;             G3  A3  C4  D4  E4  A4  C5  D5  E5  G5  A5  C6
NoteC   .byte 12, 12, 12, 12, 12, 12,  4,  4,  4,  4,  4,  4
NoteF   .byte 26, 23, 19, 17, 15, 11, 29, 26, 23, 19, 17, 14
NoteCol .byte $86,$98,$A8,$B8,$C8,$D8,$1A,$2A,$3A,$4A,$5A,$6A

LaneTop                         ; low notes at the bottom
N       set 0
        repeat NOTES
        .byte 162-N*14
N       set N+1
        repend

Steps   .byte 1,-1,2,-2,1,-1,3,-3

; pixels per frame: 2, 2.5, 3, 3.5, 4
SpeedHi .byte 2,2,3,3,4
SpeedLo .byte 0,128,0,128,0

        org $FFFC
        .word Start
        .word Start
