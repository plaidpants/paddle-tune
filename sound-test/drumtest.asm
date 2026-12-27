; Drum listening test for Paddle Tune. 4K, NTSC, plain 2600.
; F1 (SELECT), Space or the joystick button: next page. F2: page 1.
;   1  the three drums the game has now, one at a time
;   2  the new kit, one at a time: kick, snare, closed hat, open hat, clap,
;      rim shot, cowbell, high tom, middle tom, low tom, crash
;   3  the game's fullest backing beat with a tune, today's engine
;   4  the same tune with the new engine: a drum and the bass share a voice
;   5  drums only, both voices, a new pattern every four bars
        processor 6502
NO_ILLEGAL_OPCODES = 1
        include "vcs.h"
        include "macro.h"

SPEED   = 7             ; frames per step
BAND    = 40

        seg.u vars
        org $80
Frame   ds 1
Page    ds 1            ; 0 to 4
Held    ds 1
Phase   ds 1
Step    ds 1            ; 0 to 15
Bar     ds 1            ; 0 to 3
Solo    ds 1
Rand    ds 2            ; runs freely
Rnd     ds 2            ; tune or pattern, set again to repeat it
Seed    ds 2
; today's engine
Vol0    ds 1
Dec0    ds 1
Vol1    ds 1
Dec1    ds 1
Kick    ds 1
; the new one: a place in the drum tables for each voice, 0 = no drum,
; and the bass note to go back to
Drum    ds 2
Bass    ds 1            ; AUDF, bit 7: voice 6 instead of 1
Show    ds 2            ; brightness of the two bands
Temp    ds 1
Dig     ds 1

        seg code
        org $F000
Start   CLEAN_START
        lda #$5A
        sta Rand
        sta Seed
        lda #$C3
        sta Rand+1
        sta Seed+1
        jsr NewPage

Main    lda #2
        sta VBLANK
        sta WSYNC
        sta VSYNC
        sta WSYNC
        sta WSYNC
        sta WSYNC
        lda #0
        sta VSYNC
        lda #43
        sta TIM64T
        inc Frame
        lda Rand                ; free-running random numbers
        asl
        rol Rand+1
        bcc NoTap
        eor #$2D
NoTap   sta Rand
        jsr Keys
        jsr Clock
SndIn   jsr NewSnd              ; (labels for the cycle count)
SndOut  nop
WaitVB  lda INTIM
        bne WaitVB

; --- picture: band for voice 0, page number, band for voice 1 ---------
        sta WSYNC
        sta VBLANK
        lda Show
        sta COLUBK
        ldx #BAND
Pic1    sta WSYNC
        dex
        bne Pic1
        stx COLUBK
        lda #$0E
        sta COLUPF
        ldx Page
        lda Mul5,x
        sta Dig
        lda #5
        sta Temp
        ldx #16
Pic2    sta WSYNC
        dex
        bne Pic2
PicRow  ldy Dig
        lda Font,y
        ldx #16
        sta WSYNC
PicLn   lda #0
        sta PF2
        ldy Dig
        lda Font,y
        sta PF1                 ; left half only
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        lda #0
        sta PF1
        sta WSYNC
        dex
        bne PicLn
        inc Dig
        dec Temp
        bne PicRow
        lda #0
        sta PF1
        ldx #13
Pic3    sta WSYNC
        dex
        bne Pic3
        lda Show+1
        sta COLUBK
        ldx #BAND
Pic4    sta WSYNC
        dex
        bne Pic4
        stx COLUBK
        lda #2
        sta VBLANK
        lda #34
        sta TIM64T
        ldx #1                  ; the bands fade
Fade    lda Show,x
        and #15
        beq Faded
        dec Show,x
        dec Show,x
Faded   dex
        bpl Fade
WaitOS  lda INTIM
        bne WaitOS
        jmp Main

Keys    lda INPT4
        bpl KeyOn
        lda SWCHB
        lsr
        bcc KeyRes
        lsr
        bcc KeyOn
        lda #0
        sta Held
        rts
KeyRes  lda #0
        sta Page
        jmp NewPage
KeyOn   lda Held
        bne KeyX
        inc Held
        ldx Page
        inx
        cpx #5
        bcc KeySet
        ldx #0
KeySet  stx Page
NewPage lda #0
        ldx #12
NewClr  sta Vol0-1,x
        dex
        bne NewClr
        sta AUDV0
        sta AUDV1
        sta Bar
        sta Solo
        lda #15                 ; the first step comes next
        sta Step
        lda #3
        sta Bar
        lda #20
        sta Phase
KeyX    rts

Clock   dec Phase
        beq ClkStep
        rts
ClkStep lda #SPEED
        sta Phase
        inc Step
        lda Step
        cmp #16
        bcc ClkGo
        lda #0
        sta Step
        inc Bar
        lda Bar
        and #3
        sta Bar
        bne ClkSeed
        lda Rand                ; page 5: a new pattern
        ora #1
        sta Seed
        lda Rand+1
        sta Seed+1
ClkSeed lda Bar                 ; bars 1 and 3, 2 and 4 are alike
        and #1
        beq ClkA
        lda #$77
ClkA    ldx Page
        cpx #4
        beq ClkDr
        eor #$39                ; pages 3 and 4: always the same tune
        ora #1
        sta Rnd
        lda #$A6
        sta Rnd+1
        bne ClkGo
ClkDr   eor Seed
        sta Rnd
        lda Seed+1
        ora #1
        sta Rnd+1
ClkGo   lda Rnd
        asl
        rol Rnd+1
        bcc ClkTap
        eor #$2D
ClkTap  sta Rnd
        ldx Page
        beq P1
        dex
        beq P2
        dex
        beq P3
        dex
        beq P4
        jmp P5

; --- page 1: today's drums
P1      lda Step
        and #7
        bne PX
        ldx Solo
        inx
        cpx #3
        bcc P1a
        ldx #0
P1a     stx Solo
        lda SoloOld,x
        jmp OldBack
PX      rts

; --- page 2: the new kit
P2      lda Step
        and #7
        bne PX
        ldx Solo
        lda DrumAt,x
        ldy #1
        jsr Hit
        inc Solo
        lda Solo
        cmp #KIT
        bcc PX
        lda #0
        sta Solo
        rts

; --- page 3: today's beat (row 3 of Beats in the game)
P3      jsr Tune
        ldx Step
        lda OldBeat,x
        jmp OldBack

; --- page 4: a track for the drums and a track for the bass
P4      jsr Tune
        ldx Step
        lda NewDrum,x
        beq P4b
        tax
        lda DrumAt-1,x
        ldy #1
        jsr Hit
P4b     ldx Step
        lda NewBass,x
        beq PX
        ldx Bar
        lda BassF,x
        sta Bass
        lda #7*4+3
        sta Vol1
        lda #1
        sta Dec1
        lda Drum+1              ; a drum sounds: the bass comes after it
        bne PX
        jmp SetBass

; --- page 5: drums only. Voice 1 keeps the beat, voice 0 plays what the
; player would hit
P5      ldy Step
        lda Bar
        cmp #3
        bne P5a
        cpy #8
        bcs P5Fill
P5a     lda Rnd                 ; 0 to 7
        and #7
        ora Main1,y
        tax
        lda Pick1,x
        beq P5b
        tax
        lda DrumAt-1,x
        ldy #1
        jsr Hit
P5b     ldy Step
        lda Rnd+1
        and #7
        ora Main0,y
        tax
        lda Pick0,x
        beq P5x
P5Play  tax
        lda DrumAt-1,x
        ldy #0
        jmp Hit
P5x     rts
P5Fill  lda Fill-8,y            ; the toms run down
        bne P5Play
        rts

; the tune: one of 8 notes on most even steps
Tune    lda Step
        lsr
        bcs TuneX
        lda Rnd+1
        and #3
        beq TuneX
        lda Rnd
        lsr
        lsr
        and #7
        tax
        lda TuneF,x
        sta AUDF0
        asl
        lda #12
        bcc TuneC
        lda #4
TuneC   sta AUDC0
        lda #10*4+3
        sta Vol0
        lda #2
        sta Dec0
        lda #$4E
        sta Show
TuneX   rts

; start the drum at place A on voice Y
Hit     sta Drum,y
        lda ShowCol,y
        sta Show,y
        rts
ShowCol .byte $4E,$9E

; --- backing as in the game: 1 kick, 2 snare, 3 hat, 4 bass
OldBack beq OldX
        ldx #$9E
        stx Show+1
        cmp #1
        beq OldKick
        ldx #0
        stx Kick
        cmp #4
        beq OldBass
        tax
        lda OldF-2,x
        sta AUDF1
        lda OldV-2,x
        sta Vol1
        lda #8
        sta AUDC1
        lda #4
        sta Dec1
OldX    rts
OldKick lda #6
        sta Kick
        sta AUDC1
        sta AUDF1
        lda #11*4+3
        sta Vol1
        lda #4
        sta Dec1
        rts
OldBass ldx Bar
        lda BassF,x
        sta Bass
        lda #1
        sta Dec1
        lda #6*4+3
        sta Vol1
SetBass lda Bass
        sta AUDF1
        asl
        lda #1
        bcc SetB
        lda #6
SetB    sta AUDC1
        rts

; ----------------------------------------------------------------------
; Once a frame. The part from here to NewVol is all that is new: one step
; through the drum tables for each voice.
; ----------------------------------------------------------------------
NewSnd
        ldx Drum
        beq Snd0
        lda DrCV,x
        beq End0
        sta AUDV0               ; the chip uses only the low four bits
        lsr
        lsr
        lsr
        lsr
        sta AUDC0
        lda DrF,x
        sta AUDF0
        inc Drum
        bne Drum1               ; always
End0    sta Drum
        sta Vol0
Snd0    lda Vol0
        lsr
        lsr
        sta AUDV0
        lda Vol0
        sec
        sbc Dec0
        bcs Snd0a
        lda #0
Snd0a   sta Vol0

Drum1   ldx Drum+1
        beq Snd1
        lda DrCV,x
        beq End1
        sta AUDV1
        lsr
        lsr
        lsr
        lsr
        sta AUDC1
        lda DrF,x
        sta AUDF1
        inc Drum+1
        lda Vol1                ; the bass fades meanwhile
        beq SndX
        sec
        sbc Dec1
        bcs Snd1b
        lda #0
Snd1b   sta Vol1
        rts
End1    sta Drum+1              ; back to the bass
        jsr SetBass
Snd1    lda Vol1
        lsr
        lsr
        sta AUDV1
        lda Vol1
        sec
        sbc Dec1
        bcs Snd1a
        lda #0
Snd1a   sta Vol1
        lda Kick
        beq SndX
        clc
        adc #3
        cmp #32
        bcs SndX
        sta Kick
        sta AUDF1
SndX    rts

; ----------------------------------------------------------------------
; The drums: for each frame AUDC*16+AUDV, and AUDF. 0 ends a drum.
; ----------------------------------------------------------------------
        align 256
DrCV    .byte 0
cKick   .byte $8F,$6F,$6F,$6E,$6C,$6A,$67,$64,$62,0
cSnare  .byte $8F,$CE,$8C,$8B,$89,$87,$85,$83,$82,$81,0
cHat    .byte $88,$83,0
cOpen   .byte $88,$87,$86,$86,$85,$85,$84,$84,$83,$83,$82,$82,$81,$81,0
cClap   .byte $8C,$80,$8C,$80,$8D,$8A,$87,$85,$83,$82,$81,0
cRim    .byte $4D,$87,$43,0
cBell   .byte $4C,$4C,$4A,$4A,$48,$48,$46,$46,$44,$44,$43,$43,$42,$42,$41,$41,0
cTomH   .byte $8C,$CE,$CD,$CC,$CA,$C8,$C6,$C5,$C3,$C2,$C1,0
cTomM   .byte $8C,$CE,$CE,$CC,$CB,$C9,$C7,$C5,$C4,$C2,$C1,0
cTomL   .byte $8C,$6E,$6E,$6D,$6B,$69,$67,$66,$64,$63,$61,0
cCrash  .byte $8D,$8C,$8B,$8A,$89,$88,$88,$87,$87,$86,$86,$85,$85,$84,$84,$84
        .byte $83,$83,$83,$82,$82,$82,$81,$81,$81,0
cKick2  .byte $8E,$6F,$6F,$6C,0         ; short ones, to leave room for bass
cSnar2  .byte $8F,$CD,$8B,$88,$84,0
        align 256
DrF     .byte 0
        .byte 4,2,5,8,11,14,17,21,25,0
        .byte 4,20,5,6,6,7,7,8,8,8,0
        .byte 0,0,0
        .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        .byte 3,3,3,3,3,3,4,4,4,4,4,0
        .byte 8,2,8,0
        .byte 27,18,27,18,27,18,27,18,27,18,27,18,27,18,27,18,0
        .byte 5,15,16,17,18,19,20,21,22,22,23,0
        .byte 7,21,22,23,25,26,27,28,29,30,31,0
        .byte 9,5,5,6,6,7,7,8,8,9,9,0
        .byte 1,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,0
        .byte 5,3,6,10,0
        .byte 5,20,6,7,8,0
DrumEnd

; places in the tables, in the order of page 2
KICK    = 1
SNARE   = 2
HAT     = 3
OPEN    = 4
CLAP    = 5
RIM     = 6
BELL    = 7
TOMH    = 8
TOMM    = 9
TOML    = 10
CRASH   = 11
KICK2   = 12
SNAR2   = 13
KIT     = 11
DrumAt  .byte cKick-DrCV,cSnare-DrCV,cHat-DrCV,cOpen-DrCV,cClap-DrCV
        .byte cRim-DrCV,cBell-DrCV,cTomH-DrCV,cTomM-DrCV,cTomL-DrCV
        .byte cCrash-DrCV,cKick2-DrCV,cSnar2-DrCV

SoloOld .byte 1,2,3
OldBeat .byte 1,3,4,3,2,3,4,4,1,3,4,4,2,3,4,3
OldF    .byte 7,0
OldV    .byte 8*4+3,4*4+3
BassF   .byte 15,18,23,16               ; C Am F G/B
TuneF   .byte 19,17,15,11,$80|29,$80|26,$80|23,$80|19

NewDrum .byte KICK2,HAT,HAT,HAT,SNAR2,HAT,HAT,HAT
        .byte KICK2,HAT,KICK2,HAT,SNAR2,HAT,HAT,SNAR2
NewBass .byte 1,0,1,0,0,0,1,1,1,0,1,1,0,0,1,0

; page 5: which row of the pick tables each step uses
Main1   .byte 0,16,8,16,24,16,8,16,0,16,8,16,24,16,8,16
Main0   .byte 8,0,16,0,8,0,16,0,8,0,16,0,8,0,16,8
Pick1   .byte KICK,KICK,KICK,KICK,KICK,KICK,KICK,KICK
        .byte HAT,HAT,HAT,KICK,KICK,OPEN,HAT,HAT
        .byte 0,HAT,0,HAT,0,0,HAT,0
        .byte SNARE,SNARE,SNARE,SNARE,CLAP,SNARE,SNARE,CLAP
Pick0   .byte 0,0,0,RIM,0,0,0,TOMH
        .byte BELL,TOML,TOMM,0,BELL,RIM,CRASH,TOMH
        .byte 0,TOMH,RIM,0,BELL,TOMM,CLAP,0
Fill    .byte TOMH,TOMH,TOMM,TOMM,TOML,0,TOML,TOML

Mul5    .byte 0,5,10,15,20
Font    .byte %00001000,%00011000,%00001000,%00001000,%00011100
        .byte %00111000,%00000100,%00011000,%00100000,%00111100
        .byte %00111000,%00000100,%00011000,%00000100,%00111000
        .byte %00100100,%00100100,%00111100,%00000100,%00000100
        .byte %00111100,%00100000,%00111000,%00000100,%00111000
        echo "code and data end:", *

        org $FFFC
        .word Start
        .word Start
