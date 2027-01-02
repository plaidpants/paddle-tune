; ---------------------------------------------------------------------
; PADDLE TUNE
; Atari 2600, NTSC. 32K cartridge with 128 bytes of extra RAM (type F4SC,
; as used by Atari's own late cartridges). Paddles in the left port.
;
; Build:  dasm game.asm -f3 -ogame.bin -Ivcs -lgame.lst -sgame.sym
;
; How it works
; ------------
; Everything runs on one music clock. A "step" is a sixteenth note and
; lasts about 11 frames on level 1 and 7 on the hardest. The tempo is kept
; in frames per beat (TempoB), so it can change in small steps; it follows
; the kind of balls that come (WaveTmp). A ball covers exactly
; 16 pixels per step (fast ones 32), so its position is worked out from
; the number of steps left until it is due. That means every ball lands
; on the beat, whatever its speed.
;
; The composer works LEAD steps ahead of the backing track. It picks a
; note, and launches it as a ball that arrives when the note is due.
; Every 4 bars are a wave, which decides the kinds of balls. WaveTab lists
; the waves of each level. Each level also has its own scale (ScaleF).
;
; The field has 11 rows, one per note, each 16 lines high:
;   player 1 + missile 1  the balls of a row, moved again for every row
;   player 0              the paddle
;   missile 0             the 45 degree or arc ball, free to cross rows
;   ball                  short notes bouncing away while the rest of
;                         their run is still coming in
;
; With two players, both paddles are on the same field. A kernel of its own
; draws it: missile 0 and the ball are the paddles, player 0 the white ball.
; The composer adds notes in the half of the field that the tune is not in.
;
; Bank 0 draws the picture. Bank 1 runs the game and the music, once a
; frame, during overscan. Bank 2 draws the title and the final score. Bank 3
; is the composer. Bank 4 has what is not needed in every frame: a new song,
; the chords' runs, how a note sounds, and the computer players (XScan picks
; their notes). Bank 5 draws the field. Bank 6 knows the song and its groove
; and moves the paddles. Bank 7 has the diagonal and arc blocks (XObj), and
; the help pages.
; The rows of the next picture are worked out in the time that is left in
; overscan, and the rest in the vertical blank.
; ---------------------------------------------------------------------
        processor 6502
        include "vcs.h"
        include "macro.h"

; --- Test switch: -DAUTOPLAY=1 makes the paddle play by itself, 2 both -
        ifnconst RATE           ; -DRATE=1: random songs to rate, see RateIn
RATE = 0
        endif
        ifnconst AUTOPLAY
AUTOPLAY = 0
        endif

ROWS      = 11
ROW_H     = 16
FIELD_H   = ROWS*ROW_H  ; 176
WALL_H    = 4
BURST     = 32          ; a miss so few frames after the last one costs only 1
REDWALL   = 6           ; for so many of them the walls are red
LOST      = 18          ; Meter of a player who is out: an empty bar
ENERGY    = 16          ; full energy; a miss costs 2, a hit gives 1 back
        if RATE = 0 && AUTOPLAY = 0
REWARD    = 1           ; songs that the game plays by itself, after these levels
        else
REWARD    = 0
        endif
REW_1     = 20
REW_2     = 50
REW_3     = 99
LEVELS    = 24          ; steps of difficulty: the first 10 levels one each, the
                        ; others spread out up to level 75, see LevFrom
COSTLY    = 22          ; from this step on (level 51) a miss costs 3
VERSION   = 61
LOSTHOLD  = 15          ; lost: the red picture stays this long * 8 frames (2 seconds)          ; goes into the signature on the final score, see XSign: count it up
STARTS    = 20          ; SELECT offers this many
LISTED    = 10          ; levels with a list of waves; the rest is random
BEAT_MIN  = 28          ; fastest tempo: frames per beat
BEAT_MAX  = 48          ; slowest, apart from the ending

; The waves: kinds of balls that come for 4 bars
W_CALM  = 0
W_ONES  = 1
W_RUNS  = 2
W_LONG  = 3
W_DIAG  = 4
W_ARC   = 5
W_FAST  = 6
W_DIVE  = 7
W_MARCH = 8
W_CHORD = 9
W_FORM  = 10
W_SPLIT = 11
W_MIX1  = 12
W_MIX2  = 13
WAVES   = 14
W_THREES = 14           ; accents in threes, see NewWave
W_FEW   = 15            ; a verse with three or four notes, see NextNote

; Playing: what the game is doing
S_TITLE   = 0
S_PLAY    = 1
S_TALLY   = 2           ; counting the bonus after a song
S_CARD    = 3           ; showing the next level's number
S_OVER    = 4
S_HOLD    = 5           ; a moment to look at the bonus
S_FINAL   = 6           ; final score after a lost game
S_SONG    = 7           ; the code of a song: see it, change it, hear it, play it

BLOCK_Y   = 5           ; first ball line inside a row
BLOCK_H   = 11
PAD_X     = 16
HIT_X     = PAD_X+4     ; a ball touches the paddle here
LEAD      = 9           ; steps from launch to paddle
GRACE     = 4           ; frames after the beat in which a hit counts
; pictures of player 0, see Pics
P_ONE     = 0
P_UP32    = 1
P_UP21    = 2
P_UP11    = 3
P_SIDE    = 4
P_DOWN11  = 5
P_DOWN21  = 6
P_DOWN32  = 7
P_DOWN0   = 8
P_DOWN8   = 9
P_UP8     = 10
NO_DIAG   = $F0
FLY       = 5           ; pixels per frame of a ball that was hit

; Kind of each row: 0 = empty, 1-4 = that many short notes in a row
K_BAR     = 5           ; long note; also the lowest of a chord. Bits
                        ; 4 and 5 are its length: 0 = 3 steps, then 2, 4, 5
K_DIAG    = 6           ; 45 degree ball
K_ARC     = 7           ; flies out in an arc when hit, and comes back
K_FLY     = 8           ; was hit, flying away; Dist holds its position.
K_FAST    = 9           ; twice as fast
K_DIVE    = 10          ; waits on the right, then dives at double speed
K_MARCH   = 11          ; comes on in smooth surges, one every beat
K_CHO     = 12          ; another note of a chord; follows the lowest
K_FORM    = 13          ; one of 4 that fly in, sway back and come on
K_SPLIT   = 14          ; wide block: splits in 2 when hit; with bit 7 it is
                        ; twice as wide and splits in 3
K_OUT     = 15          ; a part of it on its way out; turns into kind 1
CHORD     = $40         ; in Kind: the lowest note of a chord
LOOSE     = $80         ; in Kind: a long note that was missed or left over from
                        ; a chord. It bounces off whatever paddle it meets
ECHONLY   = 15          ; in EchoS
ECHASK    = $E0         ; + row: can it echo?
LOWNOTE   = $13         ; from here on (in voice 12 or 1) a pitch is low: C4 and below
PLUCK     = 5           ; Dec0 of a low note at its start, see VShape
STACC     = 9           ; Dec0 of a clipped note: gone in 5 or 6 frames
LONGFLY   = $80         ; in Kind: K_FLY is a long note that the paddle takes in
WIDE      = $20         ; in Kind, with 1: an accent, twice as wide
OWN2      = $40         ; in Kind, two-colour levels: player 2 has to hit it
ARC_STEPS = 8           ; time from a hit to the return

; ArcMode, for missile 0
M_DIAG    = 0           ; coming in at 45 degrees
M_ARC     = 1           ; arc ball coming in
M_BOUNCE  = 2           ; arc ball in its arc

; EndTyp, how a song closes
E_LONG    = 0           ; slows down, long note, a run up
E_COLD    = 1           ; in tempo, one short note, at once a run up, stops dead
E_RUN     = 2           ; four quick notes, then a run down
E_CHORD   = 3           ; slows down to a big chord, then a run up

COL_MISS  = $44
COL_PAD   = $0E
COL_PAD2  = $1A         ; second player
COL_COMP  = $9C         ; the same, played by the computer
COL_ONE   = $2A         ; the colours of a two-colour level
COL_TWO   = $9C
NONE      = $FF
SHOW      = $FE           ; as Phase, for the composer's bank: a reward song
HIDDEN    = FIELD_H+8   ; as the line of something that does not show
; The shield: a press of the paddle's button. While it is up, that paddle touches
; every block (PadMove, bank 6)
SHIELD    = 245         ; PadH meanwhile: so high that Touch always says yes. The real
                        ; height is in Rob1 or Rob2, for a computer has no shield
SH_COST   = 4           ; energy, of 16
SH_LEN    = 10          ; steps, up to 15; 4 steps are a beat. In the last three it
                        ; flashes and fades (ShCol, bank 2)

; ======================================================================
; Extra RAM on the cartridge: written at one address, read at another
; ======================================================================
WR        = $F000
RD        = $F080
PosP      = 0           ; player 1 position  (fine<<4 | coarse)
PosM      = ROWS        ; missile 1 position
Ctl       = ROWS*2      ; copies and sizes
ShL       = ROWS*3      ; player 1 shape: address minus the row's first line
MOn       = ROWS*4      ; 2 = missile 1 on
ColR      = ROWS*5      ; its colour
P0X       = ROWS*6      ; player 0: position, line (FIELD_H or more: off) and
P0Y       = P0X+1       ; shape: one or two white blocks, or a short note that
P0G       = P0X+2       ; bounces away
M0X       = P0X+3       ; the same for missile 0, with one player
M0Y       = P0X+4
DiagS     = P0X+5       ; a set of diagonal blocks: how many follow the first
                        ; one; bits 4 to 6: block 1 to 3 was hit
ColL      = P0X+6       ; not 0: two colours, one for each player
Drum0     = P0X+8       ; voice 0: place in the drum tables, 0 = no drum
DrumL     = P0X+9       ; $40: drum level, each block you hit plays a drum;
                        ; bits 0 and 1: what is special (Drm, bank 7) and
                        ; which set of drums (KitTab); bit 7: the backing plays
                        ; Drm's drums, and louder
LateR     = P0X+7       ; a long note was caught late: row, bit 6 = by player 2
ScOfs     = ROWS*7      ; this song's scale: offset in ScaleF, ChordTab, BassF
SongSd    = ScOfs+1     ; 2 bytes: four digits that the song comes from, see XSeed
MisAt     = ScOfs+3     ; Misses at the last hit; bit 7: slower than usual
WaveC     = ScOfs+4     ; composer's wave * 8
GrvNow    = ScOfs+5     ; what the backing track plays: groove * 6 + pattern;
                        ; bits 6 and 7: how loud, 0 = loud to 3 = very soft
WaveN     = ScOfs+6     ; bit 1: the first verse has begun; what this song has (XStart,
                        ; bank 4): 7: it opens with just the beat, 6: this verse is
                        ; mirrored, 5: verses with three or four notes, 4: a mirrored
                        ; second verse, 3: accents in threes
StartLv   = ScOfs+7     ; level to start at, set with SELECT. Bits 5 to 7 are for the
                        ; signature (XSign): 0, or after a code was entered 1 and
                        ; the number of songs since, 7 at most
Arp       = ScOfs+8     ; middle row of the chord being played, or NONE
ArpI      = ScOfs+9
WideT     = ScOfs+10    ; steps for which the paddle stays wide
MidQ      = ScOfs+11    ; a chord to launch on the next frame: row, or NONE;
                        ; with bit 6 a formation
WaveQ     = ScOfs+12    ; not 0: pick a wave on the next frame
Style     = ScOfs+13    ; this song's groove, see bank 6
EndTyp    = ScOfs+14
BtnOld    = ScOfs+15    ; paddle buttons, first and second player: bits 7 and 6
                        ; just pressed, 5 and 4 up now, bit 0: the port
HiScore   = ScOfs+16    ; 3 bytes, decimal, low byte first
Digs      = ScOfs+19    ; score display: the six digits
Two       = Digs+6      ; not 0: two players; bit 7: each on their own
PadTop2   = Digs+7
PadRaw2   = Digs+8
Pend2     = Digs+9      ; a second note that is due now
PendRow2  = Digs+10
Comp      = Digs+11     ; who is a computer: bit 0 player 1, bit 1 player 2;
                        ; bit 7: the demo that follows the title; bit 5:
                        ; NEWCODE, bit 6: LISTEN; bit 4: SOMEDONE
SAYWHO    = $0C         ; not 0: show who plays; counts down
NEWCODE   = $20         ; a new game: make a new code
LISTEN    = $40         ; the computer plays a song again, just to listen
SOMEDONE  = $10         ; at least one song was finished in this game
Rob1      = Digs+12     ; the line where each computer wants its middle (or see SHIELD)
HitBy     = Digs+13     ; not 0: the second player hit the last note. Each on
                        ; their own: bit 0 = player 1, bit 1 = player 2
TempoB    = Digs+14     ; frames per beat
ScoreCol  = Digs+15
; two players, each on their own; players are bits as in HitBy
VKind     = Digs+16     ; the note that is being judged: kind, 0 = none
VRow      = Digs+17
VThis     = Digs+18     ; who caught it
VGot      = Digs+19     ; who caught a note in this step; bit 4-7: the row of
                        ; the first note that got away from both
VStep     = Digs+20     ; notes that got away: bit 0 one for both, bit 1 a
                        ; second one (row VRow), bit 4 and 5: one that player
                        ; 1 or 2 had to hit alone
ArpM      = Digs+21     ; the notes of a chord that sound: bit 0 = the lowest
Alive     = Digs+22     ; who is still in
WallCol2  = Digs+23
Batch     = HiScore+2     ; music rating: four digits that all 30 songs come
Batch2    = WallCol2      ; from
SelOld    = VRow          ; and SELECT in the last frame
VBusy     = Digs+24     ; frame 3 of the step: the composer needs it
VFull     = Digs+25     ; how many rows are in use
Rob2      = Digs+26
RobE      = Digs+27     ; steps for which computer 2 is not paying attention
; a chord: its lowest note is a long one (K_BAR|CHORD), the others K_CHO
ShNew     = Digs+28     ; the last one launched: bit 1 to 6 = there is a note so
                        ; many rows up; bit 0: the inner ones join in later
ShCur     = Digs+29     ; the same for the one at the paddle,
ChRow     = Digs+30     ; its lowest row, or NONE,
ChMask    = Digs+31     ; and the notes that can be hit at once, as in ArpM
WideH     = P0X+10      ; how high it is then
CARTRAM   = Digs+32
JudgeS    = VKind       ; Pend and PendRow meanwhile (shared notes only)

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
Prog    ds 1            ; chord progression (see CHORD_SUB), composer; bit 2: the song's
                        ; second groove
BProg   ds 1            ; chord progression, backing track
CStep   ds 1            ; composer: step in bar, bar in section
CBar    ds 1
BStep   ds 1            ; backing track: the same, LEAD steps later
BBar    ds 1            ; 8 and 9 = the two closing bars
Wait    ds 1            ; steps to the next launch
Event2  ds 1            ; second half of a two-part cell
Note    ds 1            ; last row composed
FreeRow ds 1            ; composer: nearest free row
Tight   ds 1            ; limits the next step: 1 near, 3 middle, 7 far
OutI    ds 1            ; place in the closing melody
Level   ds 1            ; difficulty, 0 to LEVELS-1
SongNo  ds 1            ; levels finished
Sects   ds 1            ; 8-bar sections left; negative = closing melody
; one for each player
Meter   ds 2            ; energy
Mult    ds 2            ; points per note, 1 to 4
Streak  ds 2
Misses  ds 1            ; in this song
Score   ds 6            ; decimal, low byte first
Timer   ds 1            ; during a song: steps left of the shields, player 2's * 16
Tempo   ds 1            ; frames in this step
Phase   ds 1            ; frame in step
Sub     ds 1            ; pixels moved in this step
SubH    ds 1            ; the same in half pixels
PadRaw  ds 1
PadTop  ds 1
Temp5   ds 1
PadH    ds 1            ; paddle height now
PadH2   ds 1
Shp     ds 2            ; kernel: shape of this row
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
EchoS   ds 1            ; the note that echoes: steps since the hit * 16 + row,
                        ; or NONE; row ECHONLY: no block, only the sound
SpCol   = EchoS         ; (the title)
FlyX    ds 3            ; short notes bouncing away: position, or NONE
FlyRow  ds 3
FlyX2   ds 1            ; position of the one before it, or NONE
BlRow   ds 1            ; the one shown now, or NONE
BlX     ds 1
BlCol   ds 1
Pend    ds 1            ; note due now: kind, 0 = none
PendRow ds 1
Vol0    ds 1            ; melody volume * 4
Dec0    ds 1            ; fade speed
Vol1    ds 1            ; backing volume * 4
Bass    ds 1            ; bass note, comes back after a drum
Drum1   ds 1            ; voice 1: place in the drum tables, 0 = no drum
FlashH  ds 1
FlashM  ds 1
HitCol  ds 1
WallCol ds 1
FormG   ds 1            ; steps until a formation's first note
FormX   ds 1            ; Rows: position of its first block
OutX    ds 1            ; parts of a split block: position on the way out
Base    ds 1            ; Rows: HIT_X - Sub
Temp    ds 1            ; shared by everything
RowEnd  ds 1
Row     ds 1
Spare   ds 1
; the title shares its variables with the arc ball
SpL     = ArcT          ; letters shown, or NONE: start again
SpRow   = ArcT+1        ; next row of the last letter
SpX     = ArcB          ; first block
SpT     = ArcB+1        ; wait before the title starts again
SpY     = ArcDY         ; block that was hit: line, $80 = none
SpBX    = ArcDY+1       ; and position
SpTune  = ArcRow        ; on the final score screen: 1 = new high score
HelpSw  = Misses        ; the console switches as they were
Temp2   = RowEnd
Temp3   = Row
RowAt   = Temp3         ; from overscan to the blank: where to go on
Temp4   = Spare
        echo "RAM free, stack included:", $100-*
; The kernel for two players has its pointers in the stack, which is empty
; then: they point into Masks and tell on which lines each thing shows.
K1Top   = $F6
K1End   = $F8
K2Top   = $FA
K2End   = $FC
KBall   = $FE
; So does the score display: the digits that it draws
Draw1   = $F6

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

        mac ARC_SPEED           ; 256 table places in 2 beats, from BEAT_MIN to
ArcHi{1}                          ; BEAT_MAX+6 frames per beat
        .byte 4,4,4,4,4,3,3
        .byte 3,3,3,3,3,3,3
        .byte 3,2,2,2,2,2,2
        .byte 2,2,2,2,2,2
ArcLo{1}
        .byte 146,106,68,33,0,225,196
        .byte 168,142,118,94,72,51,31
        .byte 12,250,233,216,200,185,171
        .byte 157,143,131,118,106,95
        endm
        mac ARC_TO              ; row an arc ball returns to
        .byte 2,4,5,1,1,3,3,5,5,7,7
        endm
        mac KIT_TWO
        .byte cZapK-DrCV,cZapT-DrCV,cTick-DrCV,cZapK-DrCV,cBuzz-DrCV,cZapK-DrCV
        .byte cBuzz-DrCV,cTick-DrCV,cOpen-DrCV,cClap-DrCV,cCrash-DrCV
        endm
        mac KIT_TABLE
; The drums of each row, from the bottom: low and high tom, a hat, kick, snare,
; the same two again, hat, open hat, bell, crash. For the four sets
        .byte cTomL-DrCV,cTomH-DrCV,cHit-DrCV,cKick-DrCV,cSnare-DrCV,cKick-DrCV
        .byte cSnare-DrCV,cHit-DrCV,cOpen-DrCV,cBell-DrCV,cCrash-DrCV
        .byte cCongaL-DrCV,cCongaH-DrCV,cRim-DrCV,cCongaL-DrCV,cSlap-DrCV,cCongaL-DrCV
        .byte cSlap-DrCV,cBell-DrCV,cRim-DrCV,cBell-DrCV,cCrash-DrCV
        KIT_TWO
        .byte cTomL-DrCV,cTomM-DrCV,cTomH-DrCV,cCongaH-DrCV,cBell-DrCV,cKick-DrCV ; (all it needs)
        endm
        mac CHORD_SUB
; chord number for progression A, bar X, in Y. Bits 0, 1 and 3 are the
; progression: 0 to 3, or 11 for a bridge with a darker home note
        and #$0B
        asl
        asl
        sta Temp3
        txa
        and #3
        ora Temp3
        tay
        lda Progs{1},y
        tay
        cpx #7                  ; the last bar of the song's body: F, so that
        bne .ChX                ; it closes F, G, C
        lda Sects
        beq .ChF
        bpl .ChX
.ChF    ldy #2
.ChX    rts
        endm

; --- the same bytes sit in every bank, so switching is safe -----------
; Switching banks: each of these sits at the same place in the two banks that use it
PowerOn = $FFEE
CallM   = $FFE4
CallPad = $FFDA
CallX   = $FFD0
CallDia = $FFC6
CallCmp = $FFBC
CallDg1 = $FFB2
CallSeq = $FFC6                 ; (as CallDia, in two other banks)
GoGame  = $FFAC
GoGamDn = $FFA6
CallDig = $FF9C
GoTitle = $FF96
GoSplDn = $FF90
GoHelp  = $FF8A
GoField = $FF84
GoFldEn = $FF7E
CallObj = $FF74
STUBS0  = $FF74
STUBS1  = $FFA6
STUBS2  = $FF8A
STUBS3  = $FFBC
STUBS4  = $FFC6
STUBS5  = $FF7E
STUBS6  = $FFDA
STUBS7  = $FF74
VS_OS   = 27                    ; two scores: time below and above the picture
VS_VB   = 30
        mac BANK_ENDS          ; {1} = bank
        if {1} == 0 || {1} == 7
        org ({1}+1)*$1000+CallObj-$F000
        rorg CallObj
        sta $FFFB
        jsr XObj
        sta $FFF4
        rts
        endif
        if {1} == 0 || {1} == 5
        org ({1}+1)*$1000+GoFldEn-$F000
        rorg GoFldEn
        sta $FFF4
        jmp FieldEnd
        endif
        if {1} == 0 || {1} == 5
        org ({1}+1)*$1000+GoField-$F000
        rorg GoField
        sta $FFF9
        jmp Field2
        endif
        if {1} == 2 || {1} == 7
        org ({1}+1)*$1000+GoHelp-$F000
        rorg GoHelp
        sta $FFFB
        jmp Help
        endif
        if {1} == 0 || {1} == 2 || {1} == 7
        org ({1}+1)*$1000+GoSplDn-$F000
        rorg GoSplDn
        sta $FFF4
        jmp SplDone
        endif
        if {1} == 0 || {1} == 2
        org ({1}+1)*$1000+GoTitle-$F000
        rorg GoTitle
        sta $FFF6
        jmp Splash
        endif
        if {1} == 0 || {1} == 2
        org ({1}+1)*$1000+CallDig-$F000
        rorg CallDig
        sta $FFF6
        jsr Digits
        sta $FFF4
        rts
        endif
        if {1} == 0 || {1} == 1
        org ({1}+1)*$1000+GoGamDn-$F000
        rorg GoGamDn
        sta $FFF4
        jmp GameDone
        endif
        if {1} == 0 || {1} == 1
        org ({1}+1)*$1000+GoGame-$F000
        rorg GoGame
        sta $FFF5
        jmp Game
        endif
        if {1} == 1 || {1} == 2
        org ({1}+1)*$1000+CallDg1-$F000
        rorg CallDg1
        sta $FFF6
        jsr Digits
        sta $FFF5
        rts
        endif
        if {1} == 1 || {1} == 3
        org ({1}+1)*$1000+CallCmp-$F000
        rorg CallCmp
        sta $FFF7
        jsr Cmp3
        sta $FFF5
        rts
        endif
        if {1} == 5
        if REWARD
        org $6000+$F8A
        rorg $FF8A
ShSeq2  lda ShStp               ; the end: once up through the chord
        lsr
        ldx ShBar
        cpx #SHEND
        bcs ShSeq3
        txa                     ; one of the patterns, others each time
        lsr
        lsr
        eor Rand
        asl
        asl
        asl
        asl
        and #$30
        sta Temp
        lda ShStp
        and #15
        ora Temp
        jsr ShRun
ShSeq3  and #7
        sta ShAr
        ora ShCh
        tax
        lda MaskOn+72,x
        sta ShAf
        lda ShStp               ; every second step a drum or a bass note
        lsr
        sta Temp
        lda #0
        sta ShEv
        bcs ShSeqX
        jmp ShSeq5
        echo "Bank 5, second part left:", CallSeq-*
        if * > CallSeq
        echo "WARNING: ShSeq2 is too long"
        endif
        endif
        endif
        if {1} == 0 || {1} == 4
        org ({1}+1)*$1000+CallDia-$F000
        rorg CallDia
        sta $FFF8
        jsr ExtraVB
        sta $FFF4
        rts
        endif
        if REWARD
        if {1} == 3
        org $4FC6
        rorg $FFC6
; How long is the note? If the chord plays in the next step, it fades fast, or else it rings
ShLong  lda ShTex,x
        and ShBit+1,y
        cmp #16
        lda #1
        bcc *+4
        lda #3
        sta ShDc
        rts
ShBlock lda #14
        sta ShGlow,x
        bit ShBr                ; the bridge: from the sides
        bmi ShBlk2
        lda ShPic+22,x
        ora #$80
        sta ShPic+22,x
        rts
ShBlk2  lda ShPic,x
        ora #$10
        sta ShPic,x
        rts
        echo "Bank 3, second part left:", $FFEE-*
        endif
        if {1} == 1 || {1} == 5
        org ({1}+1)*$1000+CallSeq-$F000
        rorg CallSeq
        sta $FFF9
        jsr ShSeq
        sta $FFF5
        rts
        endif
        endif
        if {1} == 1 || {1} == 4
        org ({1}+1)*$1000+CallX-$F000
        rorg CallX
        sta $FFF8
        jsr Extras
        sta $FFF5
        rts
        endif
        if {1} == 0 || {1} == 6
        org ({1}+1)*$1000+CallPad-$F000
        rorg CallPad
        sta $FFFA
        jsr PadMove
        sta $FFF4
        rts
        endif
        if {1} == 1
        org $2FDA
        rorg $FFDA
LightRow lda #3                 ; three blocks, and the note of their row
        sta Kind,x
        sta Dist,x
        jmp PlayNote
        endif
        if {1} == 1 || {1} == 6
        org ({1}+1)*$1000+CallM-$F000
        rorg CallM
        sta $FFFA
        jsr Extra6
        sta $FFF5
        rts
        endif
        if {1} == 4
        if REWARD
        org $5000+$FDA
        rorg $FFDA
ShSetB  cmp #2                  ; how long is the song?
        lda #28
        bcc *+4
        lda #0
        sta ShBar
        lda #<-32
        sta ShStp
        lsr ShBr                ; not minus
        stx Rand+1
        rts
        endif
        endif
        if {1} == 5
        if REWARD
        org $6000+$FD0
        rorg $FFD0
ShSeq5  lda ShBar
        and #3
        cmp #3                  ; the fourth bar has its own
        lda ShTx
        and #%00011100
        bcc *+4
        ora #2
        asl
        asl
        asl
        ora Temp
        tax
        lda Sparks,x
        sta ShEv
        rts
        echo "Bank 5, last part left:", PowerOn-*
        if * > PowerOn
        echo "WARNING: ShSeq5 is too long"
        endif
        endif
        endif
        org ({1}+1)*$1000+PowerOn-$F000
        rorg PowerOn
        sta $FFF4
        jmp Start
        org ({1}+1)*$1000+$FFC
        rorg $FFFC
        .word PowerOn
        .word PowerOn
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
        lda #8                  ; until the first real scores
        sta PadH
        jsr PlacePad
        jmp Overscan

; The paddle never moves sideways, so it is placed only once.
PlacePad
        sta HMCLR
        ldx #0
        lda #PAD_X
        jsr SetX
        sta WSYNC
        sta HMOVE
        ldx #10
PlcWait dex
        bne PlcWait
        sta HMCLR
        rts

MainLoop
        lda #%10000010
        sta VBLANK
        lda #2
        sta WSYNC
        sta VSYNC
; Paddles work in either port. On the title, on the final score and in the demo
; the port where a button is pressed becomes the one that counts. (These lines
; are free, so this takes no time from the game.)
        lda SWCHA
        sta Temp
        lda RD+BtnOld
        and #1
        tax
        lda Playing
        beq BtnAny
        cmp #S_FINAL
        beq BtnAny
        bit RD+Comp
        bmi BtnAny
        lda RD+Two              ; two players: the first frames of a step are full,
        beq BtnPort             ; so ReadInput leaves a press in them alone. Now
        lda Phase               ; it counts: as if the button had still been up
        beq BtnPort
        cmp #5
        bcs BtnPort
        lda RD+BtnOld
        and #$C0
        beq BtnPort
        lsr
        lsr
        ora RD+BtnOld
        sta WR+BtnOld
        bne BtnPort             ; always
BtnAny  lda Temp
        cmp #$C0                ; both up on the left?
        ldx #0
        bcc BtnPort
        and #$0C
        cmp #$0C
        bne BtnRgt
        lda RD+BtnOld           ; none at all: as it was
        and #1
        tax
        bpl BtnPort
BtnRgt  inx
BtnPort sta WSYNC
        lda Temp                ; bits 7 and 6: left port, 3 and 2: right
        cpx #0
        beq BtnLft
        asl
        asl
        asl
        asl
BtnLft  sta Temp
        lda RD+BtnOld           ; was it up before, and down now?
        asl
        asl
        sta Temp2
        eor Temp
        and Temp2
        and #$C0
        sta Temp4
        lda Temp
        lsr
        lsr
        and #$30
        ora Temp4
        stx Temp2
        ora Temp2
        sta WSYNC
        jmp VShape
VShapeX ldy #31                 ; time for the lines above the picture
        lda RD+Two
        bpl VbTime
        lda Playing             ; (not on the title and final score)
        beq VbTime
        cmp #S_FINAL
        beq VbTime
        ldy #VS_VB              ; two scores: more time for the game
VbTime  lda INTIM               ; see the timer note in the overscan part
        lda #0
        sta WSYNC
        sty TIM64T              ; first of all: the wait for it ends just before
        sta VSYNC               ; the end of a line
        lda Playing
        beq PosTit
        cmp #S_FINAL
        beq PosTit
        lda #$37                ; player 0 has blocks of 8 pixels, 16 apart
        sta NUSIZ0              ; (ObEcho may change that)
        jsr CallObj             ; where player 0 and missile 0 go
        lda RD+P0Y
        cmp #FIELD_H
        bcs PosNo0
        ldx #0
        lda RD+P0X
        jsr SetX
PosNo0  lda RD+Two
        bne PosTwo
        ldx #2
        lda RD+M0X
        jsr SetX
PosTwo  lda BBar                ; the paddles stay where they are put during
        bpl PosDone             ; the count-in, when there is time for it
        lda BStep
        cmp #11
        bcs PosDone
        lda RD+Two
        beq PosPad1
        lda #PAD_X-4+1          ; two players: missile 0, 8 pixels, and the
        ldx #2                  ; ball in front of its right half. So both can
        jsr SetX                ; be seen, and blocks bounce off at the same X
PosPad1 lda #PAD_X+1            ; one player: the ball
        bne PosBl
PosTit  lda #$30                ; title: player 0 is the paddle
        sta NUSIZ0
        ldx #0
        lda #PAD_X
        jsr SetX
        ldx #2
        lda DiagX
        clc
        adc #1                  ; missiles and ball sit one pixel left
        jsr SetX
        lda BlX
        clc
        adc #1
PosBl   ldx #4
        jsr SetX
PosDone
        sta WSYNC
        sta HMOVE
        lda Playing             ; title and final score: bank 2 keeps its
        beq VbDone              ; picture where Rows writes
        cmp #S_FINAL
        beq VbFinal
        cmp #S_PLAY             ; two scores: the paddles move here, there is
        bne VbRows              ; more time than below the picture
        lda RD+Two
        bpl VbRows
        lda RowAt
        pha
        jsr CallPad
        pla
        sta RowAt
VbRows  jsr RowsVB              ; HMCLR must not follow HMOVE closely: that
VbDone  sta HMCLR               ; would cancel the fine positioning
        lda INTIM               ; time for a computer to look? Ask this first:
        cmp #15                 ; there may hardly be any
        bcc WaitVB
        cmp #40                 ; (ran out)
        bcs WaitVB
        lda RD+RobE
        bpl WaitVB
        lda RD+Comp
        and #3
        beq WaitVB
        ldy #1
        jsr CallDia
        jmp WaitVB
VbFinal ldy #1                  ; draws the final score, bit by bit
        jsr CallDig
        sta HMCLR
WaitVB  lda INTIM
        beq WaitVBx
        cmp #40
        bcc WaitVB
WaitVBx

        ; --- score: 6 digits, 5 rows of 2 lines, drawn with the playfield ---
        lda RD+ScoreCol
        sta COLUPF
        ldy #2
        jsr CallDig
        lda Playing
        beq SplGo2
        cmp #S_FINAL
        bne TopWal0
SplGo2  jmp GoTitle               ; bank 2 draws the rest of the picture
TopWal0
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
        jmp GoField               ; bank 5 goes on from here

FieldEnd                        ; we are in the blank line below the field
        lda RD+Two
        bmi FieldVs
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
        beq SplEnd
FieldVs lda Meter+1             ; each on their own: the second player's
        lsr                     ; energy and score
        tay
        ldx #%00110001
        lda RD+WallCol2
        sta WSYNC
        stx CTRLPF
        sta COLUPF
        lda Wall0,y
        sta PF0
        lda Wall1,y
        sta PF1
        lda Wall2,y
        sta PF2
        ldy #3
        jsr CallDig
        lda #%10000010
        sta VBLANK
        ldx #6
OsPad2  dex
        bne OsPad2
        lda INTIM
        lda #VS_OS
        bne OsTimer
SplEnd  lda #%00110000
        sta CTRLPF
        lda #%10000010
        sta VBLANK
        lda #0
        sta PF0
        sta PF1
        sta PF2


        jmp Overscan
SplDone lda #%10000010          ; after the title
        sta VBLANK
        ldx #7                  ; ends well inside a line, like OsPad
SplPad  dex
        bne SplPad
        lda INTIM
        lda #4
        sta TIM64T
SplWait lda INTIM
        bne SplWait
        beq SplEnd

        ; --- overscan: the game runs in bank 1 ---
Overscan
        ldx #6                  ; keeps the end of the wait away from the end
OsPad   dex                     ; of a line, so every frame has 262 lines
        bne OsPad
        lda INTIM               ; Timer note: a timer that has run out must be
                                ; read before it is set again. If it is set on
                                ; the exact cycle that it wraps, it stays in
                                ; fast mode and the frame length goes wrong.
        lda #39
OsTimer sta TIM64T
        inc Frame
        jmp GoGame
GameDone                        ; time left: start with the next picture
        lda Playing
        beq WaitOS
        cmp #S_FINAL
        beq WaitOS
        lda #$FE                ; (or not)
        sta RowAt
        lda INTIM
        beq WaitOSx             ; (none at all)
        cmp #40                 ; (ran out)
        bcs WaitOS
        cmp #18
        bcc NoLook
        lda RD+RobE             ; a computer looks for the next note, once a
        bpl NoLook              ; step
        lda RD+Comp
        and #3
        beq NoLook
        ldy #1
        jsr CallDia
        lda #$FE
        sta RowAt
NoLook  jmp BarLok0
EchDone lda INTIM
        cmp #6
        bcc WaitOS
        cmp #40
        bcs WaitOS
        jsr RowsIni
        jsr RowTime
WaitOS  lda INTIM
        beq WaitOSx
        cmp #40                 ; (ran out: it goes on from 255)
        bcc WaitOS
WaitOSx
        jmp MainLoop

        ds 0                 ; (keeps the code after it clear of page borders)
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
Empty   sta WR+MOn,x            ; A = 0
        lda NoneLo,x
        sta WR+ShL,x
        dex
        bmi RowsX
        lda Kind,x
        beq Empty
        bne RowTime
RowNext dex
        bmi RowsX
RowTime lda INTIM               ; time for another one?
        cmp #10
        bcc RowTim1
        cmp #40                 ; (ran out)
        bcc RowsLp
RowsX   stx RowAt
        rts
RowTim1 ldy #16                 ; not for the slowest: it depends on what it is
        lda Kind,x
        beq RowTimE
        bmi RowTim2
        and #15
        tay
RowTim2 lda INTIM
        cmp RowNeed,y
        bcs RowsLp
        bcc RowsX
RowTimE lda INTIM               ; empty: all the empty ones after it, too
        cmp EmpNeed,x
        bcc RowsX
RowsLp  lda Kind,x
        beq Empty
        cmp #K_BAR              ; (plain blocks first: they are the most)
        bcc RowRun
        and #15
        cmp #K_BAR
        bcc RowFlag
        jmp RowSpec
RowFlag tay
        lda Kind,x
        and #WIDE
        beq *+5
        jmp RowWide
        tya
RowRun  sta Temp                ; balls in the group
        lda Dist,x
        asl
        asl
        asl
        asl
        clc
        adc Base
RowGone beq RowDrop             ; missed ball off the left edge?
        cmp #$C0
        bcc RowOn
RowDrop clc
        adc #16
        dec Temp
        bne RowGone
RowKill lda #0
        sta Kind,x
EmptyX  sta WR+MOn,x            ; A = 0: nothing in this row
        lda NoneLo,x
        sta WR+ShL,x
        jmp RowNext
; timer ticks that a row may take, by its kind;
; 16 = a long note that a paddle takes in, or a loose block
RowNeed .byte 5, 4,4,4,5,    7,  4, 4,  4,  4,   5,   5,    6,    5,   6,    5, 10
EmpNeed .byte 2,3,3,4,4,4,5,5,6,6,7 ; and by its row, if it is empty
RowsVB  ldx RowAt               ; (short of time: what is left keeps the
                                ; picture of the last frame)
        bmi *+5
        jmp RowTime
        cpx #$FE
        bne RowsRts
        jsr RowsIni
        jmp RowTime
RowsIni lda #HIT_X
        sec
        sbc Sub
        sta Base
        lda OutX                ; parts of a split block move out
        cmp #160
        bcs FormPos
        adc #FLY
        sta OutX
FormPos lda FormG               ; a formation flies in, sways back, and at
        sec                     ; step 2 its blocks turn into ordinary ones
        sbc #3
        bcc FormNo
        asl
        asl
        asl
        asl
        adc #16                 ; carry is clear
        sec
        sbc Sub
        tay
        lda FormTab,y
        sta FormX
FormNo
        ldx #NONE
        stx Shp                 ; rows of the last two long notes
        stx WR+ShNew
        ldx #ROWS-1
        stx RowAt
RowsRts rts

RowOn   tay                     ; Y = x, 1 to 164
        cpy #160
        bcs Hidden
        lda PTab,y
        sta WR+PosP,x
        lda Clip,y              ; coming in over the right edge?
        sta Temp3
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
        clc                     ; without this, the next ball showed up
        adc #1                  ; early, wrapped around to the left edge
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
RowPut  ldy Temp3               ; shape number
RowPutY lda ShapeLo,y
        sec
        sbc KRowY,x
        sta WR+ShL,x
        jmp RowNext
RowOne  lda #1
        bne RowVis
RowFour lda PTab+17,y           ; fourth ball: missile copies 16 along
        sta WR+PosM,x
        lda #$33
        sta WR+Ctl,x
        lda #2
        sta WR+MOn,x
        bne RowPut
Hidden  lda #0
        jmp EmptyX

RowSpec beq RowBarJ
        cmp #K_CHO
        beq RowBarJ
        cmp #K_FAST
        beq RowFstJ
        cmp #K_DIVE
        beq RowDivJ
        cmp #K_MARCH
        beq RowMrcJ
        bcs RowNew
        jmp RowFly
RowNew  cmp #K_SPLIT
        beq RowSplJ
        bcs RowOutJ
        jmp RowForm
RowSplJ jmp RowSpl
RowFstJ jmp RowFast
RowDivJ jmp RowDive
RowMrcJ jmp RowMrch
RowOutJ jmp RowOut
; A chord's notes look the same: copy the last one if it came with this one.
RowBarJ lda Dist,x              ; at the paddle each is on its own
        bmi RowBar2
        bne RowBarT
        lda Kind,x
        bmi RowBar2
RowBarT ldy Shp
        bmi RowBar1
        lda Dist,x
        cmp Dist,y
        beq RowBarS
        ldy RD+ShNew            ; (or the one before that)
        bmi RowBar1
        cmp Dist,y
        bne RowBar1
RowBarS lda Kind,x
        eor Kind,y
        and #$30                ; same length?
        bne RowBar1
        lda RD+PosP,y
        sta WR+PosP,x
        lda RD+PosM,y
        sta WR+PosM,x
        lda RD+Ctl,y
        sta WR+Ctl,x
        lda RD+MOn,y
        sta WR+MOn,x
        lda KRowY,x             ; same shape, some lines lower
        sec
        sbc KRowY,y
        sta Temp
        lda RD+ShL,y
        sec
        sbc Temp
        sta WR+ShL,x
        jmp RowNext
RowBar1 lda Shp
        sta WR+ShNew
        stx Shp
RowBar2 jmp RowBar
RowKilJ jmp RowKill

; --- twice the speed: x = HIT_X + 32*Dist - 2*Sub ---------------------
RowFast lda Dist,x
        bmi RowLate
        cmp #6
        bcs RowHide
        asl
        asl
        asl
        asl
        asl
        clc
        adc Base
        sec
        sbc Sub
        beq RowKilJ
        tay
RowX    cpy #160                ; one block at x = Y
        bcs RowHide
        lda Clip,y
        sta Temp3
        jsr PutSolo
        jmp RowNext
RowHide lda #0
        jmp EmptyX

; --- blocks with a motion of their own: a table gives x for every pixel
;     of the music clock. Missed ones go on at normal speed. ----------
RowDive jsr RowClk              ; glides in, all but stops, then dives
        lda DiveTab,y
        tay
        bne RowX
RowMrch jsr RowClk              ; a surge on every beat
        lda MarTab,y
        tay
        bne RowX
RowClk  lda Dist,x
        beq RowClk0
        bmi RowClk0
        cmp #LEAD+1
        bcs RowClkH
        asl
        asl
        asl
        asl
        sec
        sbc Sub
        tay
        rts
RowClk0 pla                     ; due or late: not back to the caller
        pla
RowLate jsr X16
        beq RowKilJ
        cmp #$C0
        bcs RowKilJ
        tay
        bcc RowX
RowClkH pla
        pla
        jmp RowHide

; --- formation: all four keep their distances ------------------------
RowForm lda Dist,x
        sec
        sbc FormG
        asl
        asl
        asl
        asl
        clc
        adc FormX
        bcs RowHide             ; not on screen yet
        tay
        bcc RowX

X16     lda Dist,x
        asl
        asl
        asl
        asl
        clc
        adc Base
        rts

; --- part of a split block: goes out until it meets the path of a ball
;     that is due at its time, then comes back on that path ------------
RowOut  ldy OutX
        lda Dist,x
        cmp #LEAD
        bcs OutPut              ; its path is still off the screen
        jsr X16
        cmp OutX
        bcs OutPut
        ldy #1
        sty Kind,x
        tay
OutPut  jmp RowX

; --- wide block, 16 or 32 pixels: splits when hit ---------------------
RowSpl  jsr X16
        sta Temp2
        lda #0                  ; no end cap
        sta Temp4
        lda Kind,x
        bmi RowSpl3
        lda #4                  ; columns of 4 pixels
        bne RowSplW
RowSpl3 lda #8
RowSplW sta Temp3
        asl
        asl
        tay
        dey                     ; its last pixel
        tya
        ldy Dist,x
        beq RowSplF
        bpl BarInJ
RowSplF ldy #1
        jmp BarLate
BarInJ  jmp BarIn

PutSolo lda PTab,y
        sta WR+PosP,x
        lda #$30
        sta WR+Ctl,x
        lda #0
        sta WR+MOn,x
        ldy Temp3
        cpy #8                  ; mostly the whole ball
        bne PutClip
        lda BallLo,x
        sta WR+ShL,x
        rts
PutClip lda ShapeLo,y
        sec
        sbc KRowY,x
        sta WR+ShL,x
        rts

; --- long note: a player of up to 32 pixels in 8 columns, and 8 pixels
;     of missile that mark the end. The longer ones have a gap there. --
RowBar  jsr BarGet
        ldy Dist,x
        beq BarHere
        bmi BarHere
        jmp BarIn
BarGet  jsr X16
        sta Temp2               ; x, negative when it is far past the paddle
        lda Kind,x
        and #$30
        tay
        lda BarCols,y
        sta Temp3
        lda BarCap,y
        sta Temp4
        lda BarEnd,y
        rts
BarIn   lda Temp2               ; --- still coming: cut it off at the right
        cmp #160
        bcs BarHid
        tay
        eor #$FF                ; columns up to the edge: (160 - x) / 4
        sec
        adc #160
        lsr
        lsr
        cmp Temp3
        bcs BarInP
        sta Temp3
BarInP  jmp BarPut
BarHid  lda #0
        jmp EmptyX
BarHere pha                     ; --- at the paddle, and nobody has hit it yet
        lda Kind,x
        bmi BarTst
        lda Dist,x
        bne BarTst
        beq BarFree             ; in its first step the game does all that
BarTst  lda RD+Two              ; two of them: they take turns
        beq BarTst1
        lda Frame
        lsr
        bcs BarTst2
BarTst1 lda #0
        sta Shp+1
        lda PadH
        sta Temp5
        lda PadTop
        jsr Covers
        bcs BarOn
        bcc BarFree
BarTst2 lda #$40
        sta Shp+1
        lda PadH2
        sta Temp5
        lda RD+PadTop2
        jsr Covers
        bcc BarFree
BarOn   pla                     ; a paddle is there: off it goes
        pha
        clc
        adc Temp2
        bmi BarHeld
        cmp #HIT_X
        bcc BarHeld             ; too late, it is behind the paddle
        lda Kind,x
        and #$30
        ora #K_FLY|LONGFLY
        sta Kind,x
        txa
        ora Shp+1
        sta WR+LateR            ; the game plays the note
BarHeld ldy #HIT_X
        bne BarCov
BarFree ldy #1
BarCov  pla
BarLate clc                     ; A = its last pixel, Y = where it is cut off
        adc Temp2
        bmi BarGone
        sty Temp
        cmp Temp
        bcc BarGone
        lda Temp2
        bmi BarCut
        cmp Temp
        bcs BarPutT
BarCut  lda Temp3               ; columns that are left, rounded up; the end
        asl                     ; mark hides the rest
        asl
        clc
        adc Temp2
        sec
        sbc Temp
        beq BarNoC
        bmi BarNoC
        clc
        adc #3
        lsr
        lsr
        sta Temp3
        lda Temp
BarPutT tay
BarPut  lda PTab-1,y            ; wide players sit one pixel right
        sta WR+PosP,x
        bne BarTail
BarNoC  lda #0
        sta Temp3
BarTail lda #$37
        sta WR+Ctl,x
        lda Temp4
        beq BarNoM
        clc
        adc Temp2
        cmp #153
        bcs BarNoM
        ldy Dist,x
        beq BarMLim
        bpl BarMOn
BarMLim cmp Temp
        bcc BarNoM
BarMOn  tay
        lda PTab+1,y
        sta WR+PosM,x
        lda #2
        bne BarM
BarNoM  lda #0
BarM    sta WR+MOn,x
        jmp RowPut
BarGone lda Kind,x              ; the tail is gone too
        and #$8F
        cmp #K_FLY|LONGFLY
        bne BarGon1
        lda #1                  ; (the first part of a bending block)
        sta Dec0
BarGon1 lda #0
        sta Kind,x
        jmp EmptyX

; --- a long note that was hit: the paddle takes it in. What is left in its
;     last step is one block, and that bounces off. So it does when the
;     paddle goes away before that. ------------------------------------
RowHeld jsr BarGet
        pha
        lda Dist,x
        beq HeldCk
        cmp BarLast,y
        beq HeldEnd
        bcc HeldEnd
        cmp #-1
        beq HeldCk
        lda Dec0                ; the gap before the end mark: the sound
        bne HeldOn              ; fades, so that the end is heard as a note
        lda #6
        sta Dec0
HeldOn  jmp BarHeld
HeldCk  jsr BendNx              ; it bends: goes on in another row
        bcs HeldCk1
        lda Sub                 ; so it does just before the end of the
        cmp #11                 ; shorter ones
        bcc HeldCk1
        lda Dist,x
        clc
        adc #-1
        cmp BarLast,y
        bne HeldCk1
        lda Dec0
        bne HeldCk1
        lda #6
        sta Dec0
HeldCk1 jsr NearPad
        bcs HeldOn
        lda Dec0
        bne HeldFly
        lda #3
        sta Dec0
        bne HeldFly
HeldEnd jsr BendNx
        bcs HeldOn
        jsr NearPad
        bcc HeldMis
        txa
        ora Shp+1
        sta WR+LateR            ; the game plays it once more
HeldFly pla
        lda #K_FLY
        sta Kind,x
        lda #HIT_X
        sta Dist,x
        jmp RowFly1
HeldMis lda Kind,x              ; nobody there: it goes on
        and #$30
        ora #K_BAR|LOOSE
        sta Kind,x
        jmp BarFree
; does the long note in row X go on in the next row, up to three steps
; from now? Carry: yes
BendNx  bit RD+Two              ; (none with two scores)
        bmi BendNo
        cpx #ROWS-1
        bcs BendDn
        lda Kind+1,x
        and #15
        cmp #K_BAR
        bne BendDn
        lda Dist+1,x
        cmp #4
        bcs BendDn
        bcc BendYes             ; always
BendDn  txa
        beq BendNo
        lda Kind-1,x
        and #15
        cmp #K_BAR
        bne BendNo
        lda Dist-1,x
        cmp #4
        bcs BendNo
BendYes sec
        rts
BendNo  clc
        rts
; is a paddle at row X, or up to 8 lines away? Carry: yes, Shp+1: who
NearPad lda #0
        sta Shp+1
        lda PadH
        clc
        adc #16
        sta Temp5
        lda PadTop
        sec
        sbc #8
        bcs NearP1
        lda #0
NearP1  jsr Covers
        bcs NearX
        lda RD+Two
        beq NearOff
        lda #$40
        sta Shp+1
        lda PadH2
        clc
        adc #16
        sta Temp5
        lda RD+PadTop2
        sec
        sbc #8
        bcs NearP2
        lda #0
NearP2  jmp Covers
NearOff clc
NearX   rts

; does a paddle Temp5 lines high, with its top at line A, touch row X?
; Carry: yes. Keeps X
Covers  sta Temp
        lda KRowY,x
        clc
        adc #BLOCK_H-1
        cmp Temp
        bcc CoversX
        lda Temp
        clc
        adc Temp5
        bcs CoversX
        sbc #0
        cmp KRowY,x
CoversX rts
BarCols .byte 8                 ; for each length, 16 bytes apart: columns, place
BarCap  .byte 32                ; of the end mark, last pixel, and Dist in the
BarEnd  .byte 39                ; last step
BarLast .byte -2
        ds 12
        .byte 4,16,23,-1
        ds 12
        .byte 8,48,55,-3
        ds 12
        .byte 8,64,71,-4

RowFly  lda Kind,x              ; hit: flies off to the right
        bpl RowFly1
        jmp RowHeld
RowFly1 lda Dist,x
        tay
        clc
        adc #FLY
        cmp #160
        bcc FlyOn
        jmp RowKill
FlyOn   sta Dist,x
        lda Kind,x
        and #WIDE
        bne RowWidX
        jmp RowX
; an accent: one block of 16 pixels
RowWide jsr X16
        beq RowWidK
        cmp #$C0
        bcs RowWidK             ; missed, and off the left edge
        tay
        cpy #160
        bcs RowWidH
RowWidX lda #0
        sta WR+MOn,x
        lda #$35
        sta WR+Ctl,x
        dey                     ; (a wide one shows up a pixel later)
        lda PTab,y
        sta WR+PosP,x
        cpy #144                ; coming in over the right edge?
        bcs RowWidC
        lda BallLo,x
        sta WR+ShL,x
        jmp RowNext
RowWidC sty Temp                ; carry is set
        lda #159
        sbc Temp
        lsr
        tay                     ; its columns that show, 7 to 0
        jmp RowPutY
RowWidH lda #0
        jmp EmptyX
RowWidK jmp RowKill

; ======================================================================
; The white ball. At 45 degrees it moves 2 lines per pixel, which looks
; right because Atari pixels are about twice as wide as they are tall.
; It bounces off the walls and always ends at the height of its note.
; ======================================================================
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
Copies  .byte $30,$30,$31,$33           ; for 0 to 3 balls
; shape of a ball at each position: cut off at the right edge
Clip    ds 153,8
        .byte 7,6,5,4,3,2,1
        ds 6,0
; Shapes, 11 lines each. 0 to 8: that many columns, from the left.
ShapeLo
.M      set 0
        repeat 9
        .byte <(ShapeTb+.M*11)
.M      set .M+1
        repend
NoneLo
.M      set ROWS-1
        repeat ROWS
        .byte <(ShapeTb-.M*ROW_H-BLOCK_Y)
.M      set .M-1
        repend
BallLo                          ; the same for a whole ball
.M      set ROWS-1
        repeat ROWS
        .byte <(ShapeTb+8*11-.M*ROW_H-BLOCK_Y)
.M      set .M-1
        repend
; Walls get shorter as energy (Meter/2, 0 to 8) runs down. At 0 a bit is left:
; the next miss is the last. 9 (Meter = LOST) is empty: out of the game. The
; first byte of the next table is the last one of Wall2 and Wall0
Wall2   .byte $F0,$FC,$FF,$FF,$FF,$FF,$FF,$FF,$FF
Wall0   .byte $00,$00,$00,$00,$00,$00,$00,$C0,$F0
Wall1   .byte $00,$00,$00,$03,$0F,$3F,$FF,$FF,$FF,$00

; x of blocks with a motion of their own, for each pixel of the music clock
; that is left until they are due
DiveTab
        .byte 20,22,24,26,28,30,32,34,36,38,40,42,44,46,48,50
        .byte 52,54,56,58,60,62,64,66,68,70,72,74,76,78,80,82
        .byte 84,86,88,90,92,94,96,98,100,102,104,106,108,110,111,113
        .byte 114,116,117,118,119,120,121,122,123,124,124,125,126,126,127,127
        .byte 127,128,128,128,128,129,129,129,129,130,130,130,130,130,131,131
        .byte 131,131,132,132,132,132,132,132,133,133,133,133,133,134,134,134
        .byte 134,135,135,135,135,135,136,136,136,136,137,137,137,137,138,138
        .byte 138,139,139,140,140,141,141,142,143,143,144,145,146,147,147,148
        .byte 149,150,151,152,154,155,156,157,158,160,161,162,164,165,167,168
        .byte 170
MarTab
        .byte 20,22,24,26,27,29,31,33,34,36,37,39,40,42,43,44
        .byte 45,46,47,48,48,49,49,50,50,51,51,51,51,52,52,52
        .byte 52,52,52,52,53,53,53,53,54,54,55,55,56,56,57,58
        .byte 59,60,61,62,64,65,67,68,70,71,73,75,77,78,80,82
        .byte 84,86,88,90,91,93,95,97,98,100,101,103,104,106,107,108
        .byte 109,110,111,112,112,113,113,114,114,115,115,115,115,116,116,116
        .byte 116,116,116,116,117,117,117,117,118,118,119,119,120,120,121,122
        .byte 123,124,125,126,128,129,131,132,134,135,137,139,141,142,144,146
        .byte 148,150,152,154,155,157,159,161,162,164,165,167,168,170,171,172
        .byte 173
; the same for the first block of a formation, until step 2
FormTab
        .byte 52,53,54,55,56,57,58,59,59,60,61,62,62,63,63,64
        .byte 64,64,64,64,64,64,63,63,63,62,62,61,61,60,59,59
        .byte 58,57,57,56,55,55,54,54,53,53,53,52,52,52,52,52
        .byte 52,52,53,53,53,54,54,55,56,56,57,58,59,60,61,62
        .byte 63,64,66,67,68,70,71,73,74,76,78,79,81,83,85,87
        .byte 88,90,92,94,96,99,101,103,105,107,110,112,114,116,119,121
        .byte 124,126,128,131,133,136,138,141,143,146,148,151,154,156,159,161
        .byte 164

; The end of a long note is played, too: 1 to 4 steps after its start (length $10,
; 0, $20, $30). It has to be on a beat or halfway between two. The composer does not
; see to that: the length is put right here in the note's first step, while its end
; is still off the screen, when there is time (BarLook). This comes several times, with the same result. Keeps X
BarLok0 lda Phase               ; just after the composer: long notes?
        cmp #3
        bcc BarLokX
        cmp #6
        bcs BarLokX
        jmp BarLok1
BarLokX lda EchoS
        cmp #NONE
        beq EchDonJ
        cmp #ECHASK
        bcc EchDonJ
        jmp EchLook
EchDonJ jmp EchDone
BarLok1 lda INTIM
        cmp #14
        bcc BarLokJ
        cmp #40
        bcs BarLokJ
        ldx #ROWS-1
BarLook lda Dist,x
        cmp #LEAD
        bne BarLokN
        lda Kind,x
        beq BarLokN
        and #$8F
        cmp #K_CHO
        beq BarLokY
        cmp #K_BAR
        bne BarLokN
BarLokY lda INTIM
        cmp #14
        bcc BarLokJ
        jsr BarEndO
BarLokN dex
        bpl BarLook
BarLokJ jmp BarLokX
BarEndO bit Sects               ; (not in the closing bars)
        bpl *+3
        rts
        ldy RD+Style
        lda BarTab0,y
        sta Temp3
        lda BeatTab,y
        sta Temp4               ; steps in a beat
        lda BStep               ; where does it start?
        clc
        adc #LEAD
        cmp #16                 ; (the count-in has 16 steps)
        bcc BarEn1
        sbc #16
        ldy BBar
        bmi BarEn2
        adc #16-1               ; carry is set
BarEn1  cmp Temp3
        bcc BarEn2
        sbc Temp3
BarEn2  sta Temp
        ldy #0
BarEn3  cmp Temp4               ; its place in the beat
        bcc BarEn4
        sbc Temp4
        bcs BarEn3              ; always
BarEn4  tay
        lda Temp                ; the last beat: not into the next bar, which has
        clc                     ; another chord
        adc Temp4
        cmp Temp3
        tya
        bcc *+4
        ora #16
        tay
        lda Kind,x              ; a chord?
        and #CHORD|15
        cmp #K_BAR
        bne BarEnCh
        cpx #ROWS-1             ; goes on in another row after 3 steps?
        bcs BarEn6
        inx
        jsr BarBnd
        dex
        bcs BarEnB
BarEn6  txa
        beq BarEn7
        dex
        jsr BarBnd
        inx
        bcs BarEnB
BarEn7  lda Wait                ; is there time until the next note?
        cmp #7
        tya
        bcc *+4
        ora #4
        ldy Temp4
        cpy #4
        beq *+4
        ora #8
        tay
        lda BarEnds,y
        .byte $2C
BarEnB  lda Temp2
BarEnP  sta Temp
        lda Kind,x
        and #$CF
        ora Temp
        sta Kind,x
BarEnX  rts
BarEnCh lda Kind,x
        and #$30
        cmp #$10                ; (one that joins in late and leaves early)
        beq BarEnX
        cpy #16
        bcs BarEnC0
        ldy Temp4
        cpy #3
        beq BarEnC3
        cmp #0
        beq BarEnX
        lda #$30
        bne BarEnP
BarEnC3 lda #$20
        bne BarEnP
BarEnC0 lda #0
        beq BarEnP
; does a long note go on in row X? Not in the last beat of a bar: carry clear. If it
; does, that is after 4 steps now, or 3 where that is a beat; Temp2 = the length of
; the first part. Y = the place in the beat, + 16 in the last one
BarBnd  lda Kind,x
        and #15
        cmp #K_BAR
        bne BarBnN
        lda Dist,x
        cmp #LEAD+3
        bcc BarBnX
        cpy #16
        bcs BarBnC
        tya
        lsr
        lda #0                  ; off the beat by 1 or 3 steps: 3 more
        sta Temp2
        lda #LEAD+3
        bcs BarBnS
        ldy Temp4
        cpy #3
        beq BarBnS
        ldy #$20
        sty Temp2
        lda #LEAD+4
BarBnS  sta Dist,x
        sec
        rts
BarBnC  lda #0
        sta Kind,x
BarBnN  clc
BarBnX  rts
; the length, by the place in the beat; the second four when there is time
BarEnds .byte 0,$10,0,$10, $30,$20,0,$20
        .byte $20,0,$10,0, $20,0,$30,0          ; three steps to a beat
        .byte 0,$10,0,$10, 0,$10,0,$10          ; the last beat of a bar
        .byte 0,$10,$10,0, 0,$10,$10,0
BarTab0 .byte 16,16,16,12,16,16,12,16,12,16
BeatTab .byte 4,4,4,4,4,4,3,4,3,4
; Can the note that was just hit echo? Is it free for 4 steps, or 3 where a
; phrase ends? This waits for a frame with time for it: the next one, mostly
EchLook ldy Dec0                ; (a low note has not begun yet)
        bmi EchLkX
        ldy Playing
        cpy #S_PLAY
        bne EchLkX
        ldy INTIM
        cpy #8
        bcc EchLkX
        cpy #40
        bcs EchLkX
        and #15
        tay
        lda BBar
        and #1
        eor #5
        sta Temp4
        ldx #ROWS-1             ; (a block that flies away has its position in
EchLp   lda Kind,x              ; Dist, 20 or more)
        beq EchNx
        lda Dist,x
        beq EchNx
        cmp Temp4
        bcc EchNo
EchNx   dex
        bpl EchLp
        lda DiagD               ; while a diagonal block is out, player 0 has no
        cmp #$80                ; time for the one that hops: sound only
        beq EchHops
        tax
        beq EchSnd
        bmi EchSnd
        cmp Temp4
        bcc EchNo
EchSnd  lda RD+Two              ; (one player: missile 0 has)
        beq EchHops
EchSnd2 ldy #ECHONLY
        bne EchYes              ; always
EchNo   ldy #NONE
        bne EchSet              ; always
EchHops lda Kind,y              ; the block that hops takes over from the one
        and #15                 ; that flies away
        cmp #K_FLY
        bne EchSnd2
        lda #0
        sta Kind,y
EchYes  lda #2
        sta Dec0
EchSet  sty EchoS
EchLkX  jmp EchDone
; Low notes, so that a set of them does not run together: silent for one frame
; (XNote made Vol0 0 and Dec0 the volume, negative, and Sound turns that round),
; then a clear start that fades fast, and a soft rest that rings. The bass
; under it makes room. This runs in the vertical sync, where time is free.
VShape  sta WR+BtnOld
        lda Dec0
        bpl VShRest
        lda Vol0                ; (Sound had no time yet)
        beq VShOk
        clc                     ; (63 at most)
        adc #3
        sta Vol0
        lda #PLUCK
        sta Dec0
        lsr Vol1
VShOk   jmp VShapeX
VShRest cmp #PLUCK
        bne VShOk
        lda Vol0
        cmp #32
        bcs VShOk
        lda #1
        sta Dec0
        bne VShOk               ; always
        echo "Bank 0 left:", STUBS0-*
        BANK_ENDS 0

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
        lda RD+Two
        bpl GameCo
        jsr VJudge              ; two players, each on their own
        jmp JudgeOk
GameCo  jsr Judge
        lda RD+Pend2            ; a second note due at the same time? The
        beq JudgeOk             ; first frames of a step are full
        lda Phase               ; (so both are heard)
        cmp #3
        bcc JudgeOk
JudgeTw lda Pend
        sta WR+JudgeS
        lda PendRow
        sta WR+JudgeS+1
        lda RD+Pend2
        sta Pend
        lda RD+PendRow2
        sta PendRow
        jsr Judge
        lda Pend
        sta WR+Pend2
        lda RD+JudgeS
        sta Pend
        lda RD+JudgeS+1
        sta PendRow
JudgeOk lda RD+LateR
        bmi JudgeWh
        jsr LateIn
JudgeWh lda INTIM               ; two hits in one frame may leave no time: then
        cmp #8                  ; the sound stays as it is until the next frame
        bcs SndTime
        cmp #5                  ; hardly any: nothing else either
        bcs SndSkip
SndNone jmp GameX
SndTime cmp #60
        bcs SndNone             ; (it has run out)
        jsr Sound
SndSkip
        jsr Fliers
        lda INTIM               ; (nothing left)
        cmp #2
        bcc GameX
        lda BBar                ; the frame that starts a song is full
        bpl GameRob
        lda BStep
        cmp #15-LEAD
        beq GameX
GameRob lda Phase               ; once a step, a computer looks what to do
        cmp #6                  ; (bank 0 finds the time, see VbDone)
        bne GameDsp
        lda RD+RobE
        ora #$80
        sta WR+RobE
GameDsp lda Playing             ; the score display: first the digits, then the
        cmp #S_OVER             ; (lost: they do not change any more)
        beq GameCol
        cmp #S_PLAY             ; picture, all at once so that it never shows a
        bne GameDig             ; mix. During a song in the two frames of a step
        lda Phase               ; that have most time.
        cmp #6
        bne GameNoD
        lda INTIM               ; (none left: in the next step)
        cmp #10
        bcc GameNoD
        cmp #40
        bcs GameNoD
GameDig ldy #0
        jsr CallDg1
GameNoD lda Phase               ; the composer's frame has no time for this
        ldx RD+Two
        bpl GameNo1
        cmp #0                  ; frame 1 to 3 are full, and so is 4 when a
        beq GameCol             ; second note is due
        cmp #4
        bcc GameNo2
        bne GameCol
        lda RD+PendRow2
        bmi GameCol
        bpl GameNo2
GameNo1 cmp #2                  ; nor does the one with the hits
        bcs GameCol
GameNo2
        lda Playing
        cmp #S_PLAY
        beq GameX
GameCol lda INTIM               ; no time: the colours can wait a frame
        cmp #11
        bcc GameX
        cmp #60
        bcs GameX
        ldy #4
        jsr CallDg1
GameX   jmp GoGamDn

; ======================================================================
; Console switches, button and paddle
; ======================================================================
ReadInput
        lda SWCHB
        lsr
        bcs NoReset
        if REWARD
        lsr                     ; RESET with SELECT held down: listen to one,
        bcs RstNew              ; by the level that is set
        inc Rand
        ldy #22
        jsr CallX
        jsr ShowOn
RstNew
        endif
        jsr NewGame
NoReset lda RD+BtnOld           ; bit 7: first paddle's button, 6: the second
        and #$C0                ; one's; read in bank 0, see BtnAny
        sta Temp3
        if RATE
        lda SWCHB               ; and bit 1 = SELECT, just pressed
        and #2
        tax
        eor RD+SelOld
        and RD+SelOld
        ora Temp3
        sta Temp3
        txa
        sta WR+SelOld
        endif
        lda Playing
        beq InTitle
        if RATE = 0
        cmp #S_SONG
        beq InSong
        cmp #S_FINAL            ; final score: a press after 2 seconds, or
        beq InFinal             ; SELECT
        endif
        if RATE = 0
        bit RD+Comp
        bmi InDem
        bvs InListn
        lda Temp3               ; a button during a song: bank 4
        beq ReadPadJ
        lda Phase               ; (not now, see BtnPort)
        cmp #4
        bcs *+7
        lda RD+Two
        bne ReadPadJ
        ldy #15
        jsr CallX
        jmp ReadPad
InDem   lda Playing             ; the demo: one song with its bonus notes, or
        cmp #S_HOLD             ; until a button
        beq InDemB
        cmp #S_CARD
        bcs InDemX
InDemB  lda Temp3
        beq ReadPadJ
InDemX  jsr NewGame
ReadPadJ jmp ReadPad
InSong  ldy #2                  ; bank 6 has the song's code
        jsr CallM
        tax
        beq ReadPadJ
        bmi InGo1
        dex                     ; the digit has changed: its row's note
        jsr PlayNote
        jmp ReadPad
InGo1   jmp StartSong
InListn lda Temp3               ; listening to a song: a press ends it
        beq ReadPadJ
InShow  jsr ClearRows
        ldy #3
        bne InShow1             ; always
InCode  ldy #4
InShow1 jsr CallM
        jmp ReadPad
InFinal lda SWCHB
        and #2
        beq InShow
        lda Temp3
        beq ReadPadJ
        lda Timer
        cmp #225
        bcs ReadPadJ
        jmp InDemX
        else
        ldy #2                  ; bank 6 knows what to do
        jsr CallM
        tax
        beq ReadPadJ
        bmi InRate
        jmp StartSong
InRate  ldy #13             ; all rated: show it
        jsr CallX
ReadPadJ jmp ReadPad
        endif
InTitle ldy #12                 ; bank 4 looks at the switches
        jsr CallX
        beq ReadPad
        if RATE = 0
        bmi InCode
        else
        lda #S_FINAL            ; a moment for bank 6 to make the songs
        sta Playing
        lda #30
        sta SpT
        jmp ReadPad
        endif
        if RATE
        jmp StartSong
        else
        bpl InGo1               ; always; enough work for this frame
        endif
ReadPad lda RD+Two              ; bank 6 moves the paddles. With two scores
        bpl ReadPd              ; bank 0 sees to it during a song
        lda Playing
        cmp #S_PLAY
        beq ReadPdX
ReadPd  ldy #5
        jmp CallM
ReadPdX rts


; ======================================================================
; New game: the title until the button is pressed
; ======================================================================
ClearRows ldy #7                ; leaves A = 0
        jmp CallX

NewGame ldy #11                 ; these three are in bank 4
        jmp CallX
StartSong ldy #1                ; bank 6: which song is it?
        jsr CallM
        ldy #2
        jmp CallX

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
        ldx RD+Two              ; two players, each on their own: more to do,
        bpl ClkBack             ; so the backing track has the next frame,
        ldx BStep               ; and the notes sound together with it
        inx
        txa
        bpl ClkTmp
ClkBack jsr Backing
        lda BStep               ; this step's share of the beat
ClkTmp
        and #3
        tax
        lda RD+TempoB
        clc
        adc StepTab,x
        lsr
        lsr
        sta Tempo
        jmp ClkSub
ClkNew  ldx RD+Two
        bpl ClkNewC
        cmp #2                  ; everything one frame later
        bcs ClkVs2
        jsr Backing
        jmp ClkSub
ClkVs2  cmp #3
        bne ClkVs3
        lda RD+MidQ             ; is there anything to launch late?
        eor #NONE
        ora RD+WaveQ
        sta WR+VBusy
        beq ClkSub
        lda #3
ClkVs3  sec
        sbc #1
        cmp #3
        beq ClkCmp
        cmp #6                  ; (two scores: in frame 7, see GrvPick)
        beq ClkGrv
ClkNewC cmp #4
        bne ClkNew2
ClkGrv  ldy #7                  ; the song's speed
        jsr CallM
        jmp ClkSub
ClkNew2 cmp #3                  ; compose one frame later, to share the load,
        bcc ClkCmp              ; and the slowest parts on the one after
        bne ClkWave
        lda RD+Two              ; then the extra notes for two players
        beq ClkSub
ClkCmp  jsr CallCmp
        jmp ClkSub
ClkWave lda RD+WaveQ            ; a new song: the first wave
        beq ClkSub
        lda Phase
        pha
        lda #NONE
        sta Phase
        jsr CallCmp
        pla
        sta Phase
ClkSub  ldx Tempo
        lda SubRow-7,x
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
Between lda Playing
        cmp #S_FINAL
        bne BtSong
        if RATE
        lda Timer               ; (rating: the results stay)
        beq RtStay
        dec Timer
RtStay  rts
        endif
        lda Frame               ; the final score stays for 17 seconds
        and #3
        bne BtX
        dec Timer
        bne BtX
        jmp NewGame             ; back to the title; the score stays
BtSong                          ; the code of the song you just finished stays
        cmp #S_CARD             ; as long as you hold SELECT
        bne BtSong1
        lda SWCHB
        and #2
        beq BtX
BtSong1 lda Timer
        beq BtNow
        dec Timer
        ldx Playing             ; lost: the rows light up from the top down, with
        cpx #S_OVER             ; their notes
        bne BtX
        lsr
        bcs BtX
        lsr
        bcs BtX
        lsr
        bcs BtX
        sbc #LOSTHOLD           ; (carry is clear: 1 more) all of them are lit:
        tax                     ; that picture stays for a while
        bmi BtX
        jmp LightRow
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
        ldy #13                 ; on to the final score, drawn by bank 2
        jmp CallX
NextSong jmp StartSong

; Light one row for every mistake you did not make, bottom to top. Each
; lit row plays its note and is worth 10 points. All 11: 100 more.
Tally   ldx Note
        txa
        clc
        adc Misses
        cmp #ROWS
        bcs TallyEnd
        jsr LightRow
        inc Note
        lda #9
        sta Timer
        lda #$10
        bne AddAll
TallyEnd lda #S_HOLD
        sta Playing
        lda #100
        sta Timer
        lda Misses
        bne BtX
        lda #60                 ; perfect: long flash
        sta FlashH
        lda #$99
        jsr AddAll
        lda #1
; add A to the score of everyone who made it to the end
AddAll  ldx RD+Two
        bpl AddScore
        tay
        lda RD+Alive
        lsr
        bcc AddAll2
        tya
        jsr AddScore
AddAll2 lda RD+Alive
        and #2
        beq AddAllX
        tya
        ldx #3
        bne AddScoX
AddAllX rts

ToCard  bit RD+Comp             ; only listening: back to its code
        bvc *+5
        if RATE
        jmp StartSong           ; (rating: play it again)
        else
        jmp InShow
        endif
        if REWARD
        ldy #21                 ; a song to listen to after some levels
        jsr CallX
        bmi ToCard1
        jsr ShowOn
ToCard1
        endif
        lda #18
        bne EndSon1             ; always
        if REWARD
ShowOn  ldy #8                  ; see ShTune in bank 3
        jsr CallM
        jsr CallSeq
        jsr CallCmp
        ldy #20
        jsr CallX
        lda ShBar
        cmp #SHEND+2
        bne ShowOn
        jmp ClearRows
        endif
EndSong lda #19                 ; the last note has rung out
EndSon1 pha
        jsr ClearRows
        pla
        tay
        jmp CallX

; add A (decimal) to the score
AddScore
        ldx #0
AddScoX bit RD+Comp             ; X = 0: player 1, 3: player 2. Keeps Y
        bvs AddScoR             ; (listening: no points)
        sed
        clc
        adc Score,x
        sta Score,x
        lda Score+1,x
        adc #0
        sta Score+1,x
        lda Score+2,x
        adc #0
        sta Score+2,x
        cld
AddScoR rts

; --- every ball is one step closer; is one due now? -------------------
Advance ldx RD+WideT
        beq AdvThin
        dex
        stx WR+WideT
AdvThin lda FormG
        beq AdvForm
        dec FormG
AdvForm ldx #ROWS-1
AdvLp   lda Kind,x
        bne AdvSome
AdvNo   dex
        bpl AdvLp
        jmp AdvDia
AdvSome and #15
        tay
        cpy #K_FLY
        bne AdvGo
        lda Kind,x              ; a long note that sounds goes on too
        bpl AdvNo
        dec Dist,x
        jmp AdvNo
AdvGo   dec Dist,x
        cpy #K_FORM
        bne AdvNorm
        lda FormG               ; the formation breaks up
        cmp #3
        bcs AdvNo
        lda Kind,x
        and #OWN2
        ora #1
        sta Kind,x
        ldy #1
        bne AdvLate
AdvNorm lda Dist,x
        bne AdvLate
        cpy #K_BAR
        bne AdvLate
        jsr CallX               ; (Y = 5) a chord?
        ldy #K_BAR
AdvLate lda Notes,y
        bpl AdvStp
        jsr Steps4
AdvStp  clc
        adc Dist,x              ; due if 0 >= Dist > -notes
        beq AdvNo
        bmi AdvNo
        lda Dist,x
        beq AdvDue
        bpl AdvNo
AdvDue  lda Pend
        bne AdvDue2
        sty Pend
        stx PendRow
        beq AdvNo
AdvDue2 tya                     ; the second one in this step
        sta WR+Pend2
        txa
        sta WR+PendRow2
        jmp AdvNo
AdvDia  lda DiagD
        cmp #$80
        beq AdvEnd
        dec DiagD
        beq AdvDia1
        bpl AdvEnd
        lda RD+DiagS            ; the others of a set follow a step apart
        and #3
        clc
        adc DiagD
        bmi AdvEnd
AdvDia1 lda DiagRow
        and #15
        tax
        lda #K_DIAG
        ldy Pend
        bne AdvDia2
        sta Pend
        stx PendRow
        rts
AdvDia2 sta WR+Pend2
        txa
        sta WR+PendRow2
AdvEnd  rts

; steps that the block in row X takes at the paddle
Steps4  lda Kind,x              ; a split block: 1, the double width one 2
Steps4b asl
        lda #1
        adc #0
Step4X  rts

; ======================================================================
; Hit or miss
; ======================================================================
Judge   lda Pend
        beq Step4X
        sta Temp3
        cmp #K_BAR              ; long notes in the second frame: the first one
        bne JudgeOn             ; is full
        lda Phase
        beq JudgeX2
        lda INTIM               ; and not when the composer took long
        ldy RD+Two
        bmi JudgeVs
        cmp #19
        bcc JudgeX2
JudgeVs cmp #16
        bcc JudgeX2
JudgeOn ldx PendRow
        lda #0
        sta WR+HitBy
        jsr Owner
        cmp #2
        beq NotOne
        lda PadH
        sta Temp4
        lda PadTop
        jsr Touch
        bcc NotOne
        jmp Hit
NotOne  lda RD+Two
        beq NoTouch
        jsr Owner
        cmp #1
        beq NoTouch
        lda PadH2
        sta Temp4
        lda RD+PadTop2
        jsr Touch
        bcc NoTouch
        lda #1
        sta WR+HitBy
        jmp Hit
NoTouch lda Pend
        cmp #K_SPLIT
        beq NoTSpl
        cmp #K_DIAG
        beq NoTSpl
        cmp #K_BAR
        beq NoTSpl
        lda Phase
        cmp #GRACE
        bcc JudgeX
NoTMis  jmp Miss
NoTSpl  ldy Phase               ; the wide block still splits as long as it is
        iny                     ; at the paddle: one step, or two. A long note
        cpy Tempo               ; has a whole step too
        bcc JudgeX
        cmp #K_SPLIT
        bne NoTMis
        lda Kind,x
        bpl NoTMis
        lda Dist,x
        bne NoTMis
        sta Pend
JudgeX  rts
JudgeX2 rts
; In a two-colour level: who has to hit the block in row X, of kind Temp3?
; A = 0: anyone, 1 or 2. Keeps X, Y
Owner   lda RD+ColL
        beq OwnerX
        lda Timer               ; a shield takes them all, too
        bne OwnerAn
        lda RD+Alive            ; the only one left takes them all
        cmp #3
        bne OwnerAn
        lda Temp3
        cmp #K_BAR              ; (the last note of a song)
        beq OwnerAn
        lda Kind,x
        asl
        jmp Steps4b             ; (OWN2)
OwnerAn lda #0
OwnerX  rts
; does a paddle Temp4 lines high, with its top at line A, touch the ball in
; row X? Carry: yes. For a chord, one of its notes is enough. Temp3 = kind
Touch   cmp #FIELD_H            ; (not in the game any more)
        bcs TouchNo
        sta Temp
        lda Temp4
        clc
        adc #BLOCK_H-1
        sta Temp2
        ldy Temp3
        cpy #K_DIAG             ; this one does not stay at that line: XTouch
        beq TouchDi
        lda RowY,x
        sec
        sbc Temp
        clc
        adc #BLOCK_H-1
        cmp Temp2
        bcc TouchY
        cpx RD+ChRow
        bne TouchNo
        cpy #K_BAR
        bne TouchNo
        tay
        lda RD+ChMask
        lsr
        sta Temp5
        tya
TouchLp sec                     ; the next row up
        sbc #ROW_H
        lsr Temp5
        bcc TouchNx
        cmp Temp2
        bcc TouchY
TouchNx ldy Temp5
        bne TouchLp
TouchNo clc
        rts
TouchY  sec
        rts
TouchDi ldy #14
        jmp CallX

; play the note of row X
PlayNote lda RD+Arp            ; nothing to slide from after a chord
        bmi PlayN1
        lda #0
        sta WR+ArpI
PlayN1  lda #NONE
        sta WR+Arp
        lda RD+DrumL
        bne PlayDrm
        lda RD+ColL             ; two colours: player 2's blocks are drums
        beq PlayMel
        lda Kind,x
        and #OWN2
        bne PlayTwo
PlayMel jsr SetNote
        ldy #6                  ; bank 4 does the rest: loudness and slides
        jmp CallX
PlayTwo ldy #17                 ; (both in bank 4)
        bne PlayDr1
PlayDrm ldy #16
PlayDr1 jmp CallX
SetNote txa                     ; pitch of row X in this level's scale
        clc
        adc RD+ScOfs
        tay
        lda ScaleF,y            ; the chip ignores the high bits
        sta WR+Drum0            ; (for XNote)
        sta AUDF0
        asl
        rol
        rol
        and #3
        tay
        lda VoiTab,y
SetVoic sta AUDC0
        rts

Hit     jsr PlayNote
        ldy Pend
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
DiagHit lda ArcMode
        bne DiagLst
        ldy #8                  ; diagonal: bank 4 sees to it
        bne HitCall             ; always
DiagLst lda #0                  ; an arc ball bounces away: like a diagonal one
        sta ArcMode
        lda #$10
        sta WR+DiagS
        txa
        cpx #6
        bcc *+4
        ora #$80                ; from the upper rows downwards
        sta DiagRow
        jmp HitCnt

HitRow  cpy #K_BAR
        bne HitRun
        ldy #4
HitCall jsr CallX
        jmp HitCnt
HitRun  cpy #K_SPLIT
        bne HitRunA
        ldy #0
        beq HitCall
HitRunA
        cpy #K_FAST             ; all the single ones
        bcs HitFly
HitRun1 inc Dist,x              ; take the ball that was hit, and any
        dec Kind,x              ; missed one before it, off the group
        lda Kind,x
        and #15
        beq HitFly
        lda Dist,x
        beq HitRun1
        bmi HitRun1
        jsr AddFly              ; more to come: it bounces off on its own
        jmp HitCnt
HitFly  lda Kind,x              ; the last one: the row itself flies away
        and #OWN2|WIDE
        ora #K_FLY
        sta Kind,x
        lda #HIT_X
        sta Dist,x
HitCnt  lda #0
        sta Pend
        ldx RD+Two              ; each on their own: VJudge sees to that
        bmi HitX
        tax
; player X (0 or 1) has caught a note
Credit  lda RD+MisAt
        and #$80
        ora Misses
        sta WR+MisAt
        lda PadH,x              ; the shield did it: no energy, no points
        cmp #SHIELD
        beq HitX
        lda Meter,x
        cmp #ENERGY
        bcs HitFull
        inc Meter,x
HitFull inc Streak,x            ; 8 in a row: one more point per note
        lda Streak,x
        and #7
        bne HitPts
        lda Mult,x
        cmp #4
        bcs HitPts
        inc Mult,x
HitPts  lda Mult,x
        cpx #0
        beq AddScoJ
        ldx #3
AddScoJ jmp AddScoX
HitX    rts

; ======================================================================
; Two players, each on their own. One of them has to catch each note; both may.
; When one gets away from both, Settle in bank 2 says who pays. Two notes that
; are due at once are judged one after the other, in frames 1-3 and 4-5 of the
; step; a single one has frames 1-4 (the composer may need 2 and 3). In frame 6
; somebody pays.
; ======================================================================
VJudge  lda Playing
        cmp #S_PLAY
        bne HitX
        ldy Phase               ; (frame 0 is full)
        beq HitX
        dey
        beq VNew
        cpy #2
        bcc HitX                ; frame 2 and maybe 3 are the composer's
        bne VJud3
        lda RD+VBusy
        bne HitX
        beq VWin
VJud3   cpy #3
        beq VThird
        cpy #5
        bcc VLate
        bne HitX
        jsr VClose              ; (no VLate here: the stack has no room for it)
        jmp VSettle
VLate   lda RD+PendRow2         ; the last frames: only if there is a second
        bpl VWin                ; one, or a wide block
        lda RD+VKind
        cmp #K_SPLIT
        beq VWin
        cmp #K_DIAG
        beq VWin
        rts
VThird  lda RD+Pend2
        bne VSecond
        lda #NONE
        sta WR+PendRow2
        bne VWin
VSecond jsr VClose              ; the first one's time is up
        ldy RD+Pend2
        ldx RD+PendRow2
        lda #0
        sta WR+Pend2
        beq VLoad
VNew    lda #0
        sta WR+VGot
        sta WR+VStep
        ldy Pend
        ldx PendRow
        sta Pend
; note in row X, kind Y; A = 0
VLoad
        sta WR+VThis
        tya
        sta WR+VKind
        beq HitX
        txa
        sta WR+VRow
; is a paddle there now?
VWin    lda RD+VKind
        bne *+3
VWinNo  rts
        sta Temp3
        and #15                 ; a split takes long: not in a full frame, the
        cmp #K_SPLIT            ; next one will do. Nor does a chord start in a
        beq VWinT               ; full first frame, nor an arc ball
        cmp #K_DIAG
        beq *+4
        cmp #K_BAR
        bne VWinOk
        ldy Phase
        dey
        bne VWinOk
VWinT   lda INTIM
        cmp #20
        bcc VWinNo
VWinOk
        lda RD+VThis
        lsr
        bcs VWin2
        ldx RD+VRow
        lda RD+ColL
        beq VWin1
        jsr Owner
        cmp #2
        beq VWin2
VWin1
        lda PadH
        sta Temp4
        lda PadTop
        jsr Touch
        bcc VWin2
        lda #1
        jsr VCatch
        lda RD+VKind            ; a chord is work enough for one frame
        cmp #K_BAR
        bne VWin2
        rts
VWin2   lda RD+VThis
        and #2
        bne VWinX
        lda RD+VKind
        sta Temp3
        ldx RD+VRow
        lda RD+ColL
        beq VWin3
        jsr Owner
        cmp #1
        beq VWinX
VWin3
        lda PadH2
        sta Temp4
        lda RD+PadTop2
        jsr Touch
        bcc VWinX
        lda #2
VCatch  tay                     ; player with bit A has it
VCatNo  ldx RD+VThis
        ora RD+VThis
        sta WR+VThis
        sta WR+HitBy
        tya
        pha
        txa
        bne VCat2               ; the other one was first
        lda RD+VKind
        sta Pend
        ldx RD+VRow
        jsr Hit
        jmp VCatPts
VCat2   lda RD+VKind            ; of a chord there may be something left
        cmp #K_BAR
        bne VCatPts
        ldx RD+VRow
        ldy #4
        jsr CallX
VCatPts pla
        lsr
        tax
        jmp Credit
VWinX   rts

; the time of this note is over
VClose  lda RD+VKind
        beq VWinX
        lda RD+VThis
        bne VClosed
        ldx RD+VRow             ; nobody was there
        lda RD+VKind
        cmp #K_SPLIT
        bne VCloseM
        lda Kind,x              ; a wide block may still be there in the next
        bpl VCloseN             ; step
        lda Dist,x
        bne VCloseN
VStoreK sta WR+VKind
        rts
VCloseN lda #K_SPLIT
VCloseM sta Pend
        sta Temp3
        ldx RD+VRow
        jsr Owner
        beq VAwayA
        asl                     ; only one has to pay: bit 4 or 5
        asl
        asl
        asl
        bne VAwayO
VAwayA  lda RD+VStep            ; for both: bit 0, a second one: bit 1
        lsr
        lda #2
        bcs VAwayO
        lda RD+VRow             ; the first one's row, for Settle
        asl
        asl
        asl
        asl
        ora RD+VGot
        sta WR+VGot
        lda #1
VAwayO  ora RD+VStep
        sta WR+VStep
VAwayB  jsr Miss
VAwayC  lda #0
        jmp VStoreK
VClosed ora RD+VGot
        sta WR+VGot
        jmp VAwayC

VSettle lda RD+VStep            ; did anything get away?
        beq VSetR
        ldy #5
        jsr CallDg1
        lda RD+Alive
        beq VOver
VSetR   rts
VOver   jmp GameOver            ; both are out

; The wide block splits. Its parts are due 8, 12 (and 16) steps from now, one
; row up, one down (and one in the same row), or in the nearest free rows.
; a long note bounced off a paddle later than it was due: play it too
LateIn  ldx #NONE
        stx WR+LateR
        tay
        ldx #0                  ; who was it?
        cpy #$40
        bcc LateP1
        lda RD+Two
        bpl LateP1
        inx
LateP1  txa
        pha
        tya
        and #15
        tax
        lda RD+Arp              ; one more of the chord that is sounding?
        bmi LateNew
        txa
        sec
        sbc RD+Arp
        cmp #7
        bcs LateNew
        tay
        lda ArpBit1,y
        ora RD+ArpM
        sta WR+ArpM
        lda #12*4+3
        bit RD+GrvNow
        bpl *+4
        lda #8*4+3
        sta Vol0
        bne LateDec
LateNew jsr PlayOn
LateDec lda Kind,x              ; its end rings out; until then it is held
        asl
        lda #1
        bcc LateRng
        lda #0
LateRng sta Dec0
        pla
        tax
        jmp Credit

Miss    lda Pend
        cmp #K_DIAG
        bne MisBar
        lda #0
        sta ArcN                ; a missed arc ball does not come back
        beq MisCnt
MisBar  cmp #K_BAR
        bne MisRow
        lda Kind,x              ; it stays there, and bounces off whoever
        ora #LOOSE              ; comes too late
        sta Kind,x
MisRow
MisCnt  lda #0
        sta Pend
        bit RD+Comp             ; (listening: it does not matter)
        bvs MisCntX
        ldx RD+Two              ; each on their own: VSettle does the rest
        bmi MisCntX
        sta Streak
        ldy #1
        sty Mult
        inc Misses
        lda FlashM              ; right after another miss: costs 1
        bne MisBrst
        iny
        lda Level               ; else 2, from level 51 on 3
        cmp #COSTLY
        bcc MisBrst
        iny
MisBrst lda #BURST
        sta FlashM
MisCost dec Meter
        bmi GameOver
        dey
        bne MisCost
MisCntX rts

GameOver
        ldy #10
        jsr CallX
        ldx #0                  ; one long low note
        jsr PlayOn
        jmp BkRing

; For notes that get their own Dec0: undo the gap before a low one, see VShape
PlayOn  jsr PlayNote
        lda Dec0
        bpl PlayOnX
        eor #$FF
        sta Vol0
PlayOnX rts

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

; send the arc ball from row X to its next row
StartArc ldy #9
        jmp CallX

; ======================================================================
; Backing track: drums and bass share the second voice
; ======================================================================
Backing inc BStep
        lda BStep
        ldx BBar                ; the count-in and the closing bars have 16
        cpx #8                  ; steps, the others what the groove wants
        lda #16
        bcs BkLen
        ldx RD+Style
        lda BarTab1,x
BkLen   cmp BStep
        bne BkBar
        lda #0
        sta BStep
        inc BBar
        lda BBar
        cmp #9
        beq BkBar
        and #7
        sta BBar
        and #3
        bne BkBar
        lda Prog
        sta BProg
        lda BBar
        bne BkBar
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
BkCount lda #cKick-DrCV
        sta Drum1
        rts
BkPlay  cmp #8
        bcs BkClose
        jmp BkSong
BkClose
        tay
        ldx RD+EndTyp           ; closing bars: most endings slow down on
        cpx #E_COLD             ; every step, or every second one
        beq BkSame
        lda BStep
        and RitTab,x
        bne BkSame
        lda RD+TempoB
        cmp #60
        bcs BkSame
        adc #1                  ; carry is clear
        sta WR+TempoB
BkSame  cpy #9
        beq BkFinal
        lda BStep
        tax
        lda OutBeat,x
        jmp BkCode
; Last bar: C in the bass under the last note. Then a run up or down, and a ball
; flies off for every note.
BkFinal lda BStep
        beq BkLow
        ldx RD+EndTyp
        cmp EndLen,x
        bcc BkFin2
        jmp EndSong
BkFin2  dex
        bmi BkLong              ; E_LONG
        dex
        bmi BkCold              ; E_COLD
        bne BkLong              ; E_CHORD
        beq BkRunDn             ; E_RUN
BkCold  cmp #8                  ; at once: step 2 to 7
        bcs BkFinX
        sbc #2-1                ; carry is clear
        bcc BkFinX
        bcs BkRun
BkFinX  rts
BkLowJ  jmp BkLow
BkRunDn cmp #11
        beq BkLowJ
        bcs BkFinX
        sbc #5-1                ; carry is clear: step 5 to 10
        bcc BkFinX
        eor #7                  ; 0 to 5 turned round
        sec
        sbc #2
        jmp BkRun
BkLong  cmp #7
        bcc BkFinX
        beq BkLowJ
        cmp #14
        bcs BkFinX
        sbc #8-1                ; step 8 to 13
BkRun   tax                     ; note 0 to 5 of the run; the blocks are stairs
        asl                     ; from the bottom to the top, or down
        tay
        lda #K_FLY
        sta Kind,y
        lda #HIT_X
        sta Dist,y
        txa
        clc
        adc RD+ScOfs
        tax
        lda FinRow,x
        tax
        jsr PlayOn
        lda BStep
        cmp #13
        beq BkRing
        cmp #10
        bne BkFinX
        lda RD+EndTyp
        cmp #E_RUN
        bne BkFinX
BkRing  lda #1                  ; the last note rings
        sta Dec0
        rts
BkLow   lda RD+DrumL
        beq BkLow1
        jmp BkCount
BkLow1  sta Drum1
        ldy #4                  ; low C
        jsr BkNote
        lda #10*4+3
        sta Vol1
        rts
BkSong  ldy #0                  ; bank 6 has the grooves
        jsr CallM
        lda Temp
        beq BkSong1
        sta Drum1
BkSong1 lda Temp2
        beq BkX
        sta Bass
        lda Temp4               ; how loud
        bne BkVol               ; always
BkCode  tay                     ; bit 7: a bass note, the rest: a drum
        and #$7F
        beq BkNoDr
        sta Drum1
BkNoDr  tya
        bmi BkBass
BkX     rts
BkBass  ldy #3                  ; the first closing bar leads back
BkNote  lda RD+DrumL
        bne BkX
        tya
        clc
        adc RD+ScOfs
        tay
        lda BassF,y
BkNote1 sta Bass
        lda #7*4+3
        bit RD+GrvNow
        bpl *+4
        lda #5*4+3
BkVol   sta Vol1
        lda Drum1               ; under a drum it stays silent until that ends
        bne BkX
SetBass lda Bass
        sta AUDF1
        asl
        rol
        rol
        and #3
        tay
        lda VoiTab,y
BkVoice sta AUDC1
        rts

Sound   lda RD+Arp              ; a chord: run through its notes
        bmi SndNote
        lda RD+ArpI             ; bit 0-2: note, 3: downwards, 4-7: time left
        sec
        sbc #$10
        bcs SndArp
        lda RD+Two              ; the next note; two players: not in the first
        beq SndNext             ; frames of a step, they are full
        lda Phase
        cmp #4
        bcc SndMelJ
        lda INTIM               ; nor when a new groove has taken the time
        cmp #11
        bcc SndMelJ
SndNext ldy #3
        jsr CallX
        lda RD+ArpI
SndArp  sta WR+ArpI
        and #7
        clc
        adc RD+Arp
        tax
        jsr SetNote
        lda #0
        sta WR+Drum0
SndMelJ jmp SndMel
; Drums are lists of waveform, volume and pitch, one place a frame. On voice 1
; a drum hides the bass, which goes on fading and is back when the drum ends.
SndNote ldx RD+Drum0
        beq SndMel
        bit RD+DrumL
        bvs SndDrm0
        lda Frame               ; not a drum: the note slides, by one every
        lsr                     ; second frame
        bcs SndSld
        dex
        bpl *+4
        inx                     ; from below 0 upwards
        inx
        txa
        sta WR+Drum0
SndSld  txa
        clc
        adc RD+ArpI
        sta AUDF0
        jmp SndMel
SndDrm0
        lda DrCV,x
        beq SndEnd0
        sta AUDV0               ; the chip uses only the low four bits
        lsr
        lsr
        lsr
        lsr
        sta AUDC0
        lda DrF,x
        sta AUDF0
        inx
        txa
        sta WR+Drum0
        bne SndBack             ; always
SndEnd0 sta WR+Drum0
SndMel  lda Vol0
        lsr
        lsr
        sta AUDV0
        lda Vol0
        sec
        sbc Dec0                ; (Dec0 can be negative, see VShape)
        bpl Snd0
        lda #0
Snd0    sta Vol0
SndBack ldx Drum1
        beq SndBass
        lda DrCV,x
        beq SndEnd1
        bit RD+DrumL
        bvc SndFull
        bmi SndFull
        and #$0F                ; the drum level: much softer than what you hit
        lsr
        lsr
        bpl SndSoft             ; always
SndFull and #$0F                ; softer than the notes you hit, see LoudV:
        sta Temp                ; $00 three quarters, $40 half, $80 three
        lsr                     ; eighths, $C0 a quarter
        bit RD+DrumL            ; when you miss notes: a quarter, until you hit
        bvs SndLoud             ; four in a row. Not on the drum levels, where
        bit RD+MisAt            ; you may have to listen to it
        bmi SndQuar
SndLoud bit RD+GrvNow
        bvc SndMed
        bpl SndSoft
SndQuar lsr
        bpl SndSoft             ; always
SndMed  bmi *+4
        lda Temp
        sta Temp
        lsr
        lsr
        eor #$FF
        sec
        adc Temp
SndSoft sta AUDV1
        lda DrCV,x
        lsr
        lsr
        lsr
        lsr
        sta AUDC1
        lda DrF,x
        sta AUDF1
        inc Drum1
        lda Vol1
        beq SndX
        dec Vol1
        rts
SndEnd1 sta Drum1
        jsr SetBass
SndBass lda Vol1
        lsr
        lsr
        sta AUDV1
        lda Vol1
        beq SndX
        dec Vol1
SndX    rts


; ======================================================================
; Balls that bounce away. The hardware ball shows them, one after another.
; ======================================================================
Fliers  lda FlyX                ; none at all?
        and FlyX+1
        and FlyX+2
        cmp #NONE
        bne FliAny
        ldx BlRow
        bmi FliRts
FliAny  ldy #6                  ; bank 6 moves them
        jmp CallM
FliRts  rts

; ======================================================================


; ======================================================================
; Tables for bank 1
; ======================================================================


; Per level: frames per step, 8-bar sections
StepTab .byte 2,0,3,1           ; spreads the frames of a beat over its 4 steps
; Half pixels moved after each frame of a step, for 7 to 15 frames a step
SubRow  .byte 0,7,15,24,34,45,57,70,84
SubTab
        .byte 0,5,9,14,18,23,27
        .byte 0,4,8,12,16,20,24,28
        .byte 0,4,7,11,14,18,21,25,28
        .byte 0,3,6,10,13,16,19,22,26,29
        .byte 0,3,6,9,12,15,17,20,23,26,29
        .byte 0,3,5,8,11,13,16,19,21,24,27,29
        .byte 0,2,5,7,10,12,15,17,20,22,25,27,30
        .byte 0,2,5,7,9,11,14,16,18,21,23,25,27,30
        .byte 0,2,4,6,9,11,13,15,17,19,21,23,26,28,30
;             -  run of 1-4  bar 45 arc fly fast dive march chord form split out
Notes   .byte 0, 1,2,3,4,    1,  0, 0,  0,  1,   1,   1,    0,    1, $80,    1 ; steps
ArpBit1 .byte 1,2,4,8,16,32,64

; The scales: the pitch of each row, low notes at the bottom and high ones at
; the top. Bits 6 and 7 are the voice (VoiTab): voice 12 is 5240/(F+1) Hz, voice
; 1 2096/(F+1) Hz, 4 15720/(F+1) Hz and 6 1014/(F+1) Hz. All are notes that the
; chip can play close to in tune; that is why some steps are left out. Rows 1
; and 5 are the key note, except where that is out of tune (always row 5).
;
; The first ten and the second ten are the same scales on another keyboard: low,
; middle, high, or split into a low and a high part, see SplT. music.py makes
; these tables.
SCALES  = 20                    ; 10 scales, each with two keyboards
ScaleF
; C major, 5 notes, split in the middle: A2 C3 D3 E3 G3 | C5 D5 E5 G5 A5 C6
        .byte $52,$4F,$C6,$1F,$1A,$9D,$9A,$97,$93,$91,$8E
; A minor, low: A2 C3 D3 E3 G3 A3 B3 C4 D4 E4 A4
        .byte $52,$4F,$C6,$1F,$1A,$17,$14,$13,$11,$0F,$0B
; E phrygian, high: E4 A4 B4 C5 D5 E5 G5 A5 B5 C6 E6
        .byte $0F,$0B,$9F,$9D,$9A,$97,$93,$91,$8F,$8E,$8B
; C major with B, split in the middle: A2 B2 C3 E3 G3 | C5 D5 E5 G5 B5 C6
        .byte $52,$50,$4F,$1F,$1A,$9D,$9A,$97,$93,$8F,$8E
; A harmonic minor, split in the middle: F2 A2 B2 C3 E3 | A4 B4 C5 E5 G#5 A5
        .byte $57,$52,$50,$4F,$1F,$0B,$9F,$9D,$97,$92,$91
; A minor, 5 notes, middle: G3 A3 C4 D4 E4 A4 C5 D5 E5 G5 A5
        .byte $1A,$17,$13,$11,$0F,$0B,$9D,$9A,$97,$93,$91
; G major, high: B3 D4 E4 B4 D5 G5 A5 B5 C6 E6 G6
        .byte $14,$11,$0F,$9F,$9A,$93,$91,$8F,$8E,$8B,$89
; E minor, 5 notes, split in the middle: A2 B2 D3 E3 G3 | E4 A4 B4 D5 E5 G5
        .byte $52,$50,$C6,$1F,$1A,$0F,$0B,$9F,$9A,$97,$93
; E mixolydian, high: E4 A4 B4 C#5 D5 E5 F#5 G#5 A5 B5 C#6
        .byte $0F,$0B,$9F,$9B,$9A,$97,$94,$92,$91,$8F,$8D
; A minor, eastern, split in the middle: A2 B2 C3 E3 G#3 | A4 B4 C5 Eb5 E5 G#5
        .byte $52,$50,$4F,$1F,$18,$0B,$9F,$9D,$98,$97,$92
; C major, 5 notes, high: A3 C4 D4 E4 A4 C5 D5 E5 G5 A5 C6
        .byte $17,$13,$11,$0F,$0B,$9D,$9A,$97,$93,$91,$8E
; A minor, split in the middle: F2 A2 C3 E3 G3 | A4 B4 C5 E5 G5 A5
        .byte $57,$52,$4F,$1F,$1A,$0B,$9F,$9D,$97,$93,$91
; E phrygian, split in the middle: A2 B2 D3 E3 G3 | E5 G5 A5 B5 C6 E6
        .byte $52,$50,$C6,$1F,$1A,$97,$93,$91,$8F,$8E,$8B
; C major with B, high: A3 C4 D4 E4 B4 C5 D5 E5 G5 B5 C6
        .byte $17,$13,$11,$0F,$9F,$9D,$9A,$97,$93,$8F,$8E
; A harmonic minor, middle: G#3 A3 B3 C4 E4 A4 B4 C5 D5 E5 G#5
        .byte $18,$17,$14,$13,$0F,$0B,$9F,$9D,$9A,$97,$92
; A minor, 5 notes, split in the middle: A2 C3 D3 E3 G3 | A4 C5 D5 E5 G5 A5
        .byte $52,$4F,$C6,$1F,$1A,$0B,$9D,$9A,$97,$93,$91
; G major, split near the bottom: B2 D3 E3 G3 | D5 G5 A5 B5 C6 E6 G6
        .byte $50,$C6,$1F,$1A,$9A,$93,$91,$8F,$8E,$8B,$89
; E minor, 5 notes, high: D4 E4 A4 B4 D5 E5 G5 A5 B5 E6 G6
        .byte $11,$0F,$0B,$9F,$9A,$97,$93,$91,$8F,$8B,$89
; E mixolydian, split near the top: G#3 A3 B3 C#4 D4 E4 F#4 A4 | E5 G#5 B5
        .byte $18,$17,$14,$12,$11,$0F,$0D,$0B,$97,$92,$8F
; A minor, eastern, middle: G#3 A3 C4 Eb4 E4 A4 B4 C5 Eb5 E5 G#5
        .byte $18,$17,$13,$10,$0F,$0B,$9F,$9D,$98,$97,$92
VoiTab  .byte 12,1,4,6
RowCol  ROW_COLOURS
; The drums. DrCV: waveform and volume for each frame, 0 = end; DrF: pitch.
; The backing track can use those in the first 127 places
DrCV    .byte 0
cKick2  .byte $8E,$6F,$6F,$6C,0
cSnar2  .byte $8F,$CD,$8B,$88,$84,0
cHat    .byte $88,$83,0
cKick   .byte $8F,$6F,$6F,$6E,$6C,$6A,$67,$64,$62,0
cSnare  .byte $8F,$CE,$8C,$8B,$89,$87,$85,$83,$82,$81,0
cOpen   .byte $8F,$8D,$8B,$8A,$89,$87,$86,$85,$84,$83,$82,$81,0
cHit    .byte $8F,$8C,$87,$83,0         ; a louder hat, for the player
cClap   .byte $8C,$80,$8C,$80,$8D,$8A,$87,$85,$83,$82,$81,0
cRim    .byte $4D,$87,$43,0
cTomH   .byte $8C,$CE,$CD,$CC,$CA,$C8,$C6,$C5,$C3,$C2,$C1,0
cTomM   .byte $8C,$CE,$CE,$CC,$CB,$C9,$C7,$C5,$C4,$C2,$C1,0
cTomL   .byte $8C,$6E,$6E,$6D,$6B,$69,$67,$66,$64,$63,$61,0
cBell   .byte $4C,$4C,$4A,$4A,$48,$48,$46,$46,$44,$44,$43,$43,$42,$42,$41,$41,0
cCrash  .byte $8D,$8C,$8B,$8A,$89,$88,$88,$87,$87,$86,$86,$85,$85,$84,$84,$84,$83,$83,$83,$82,$82,$82,$81,$81,$81,0
cCongaL .byte $89,$CD,$CD,$CB,$C9,$C7,$C4,$C2,0
cCongaH .byte $89,$CD,$CC,$C9,$C6,$C3,0
cSlap   .byte $8E,$CC,$88,$84,0
cZapK   .byte $CF,$CF,$CF,$CE,$CC,$C9,$C5,0
cZapT   .byte $4D,$4D,$4C,$4B,$49,$46,$43,0
cBuzz   .byte $8E,$7C,$8C,$7A,$87,$74,0
cTick   .byte $F9,$F4,0
DrF     .byte 0
        .byte 5,3,6,10,0
        .byte 5,20,6,7,8,0
        .byte 0,0,0
        .byte 4,2,5,8,11,14,17,21,25,0
        .byte 4,20,5,6,6,7,7,8,8,8,0
        .byte 0,0,0,0,0,0,0,0,0,0,0,0,0
        .byte 0,0,0,0,0
        .byte 3,3,3,3,3,3,4,4,4,4,4,0
        .byte 8,2,8,0
        .byte 5,15,16,17,18,19,20,21,22,22,23,0
        .byte 7,21,22,23,25,26,27,28,29,30,31,0
        .byte 9,5,5,6,6,7,7,8,8,9,9,0
        .byte 27,18,27,18,27,18,27,18,27,18,27,18,27,18,27,18,0
        .byte 1,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,1,2,0
        .byte 6,22,22,22,23,23,23,24,0
        .byte 4,15,15,15,16,16,0
        .byte 2,11,5,6,0
        .byte 2,6,10,14,18,22,26,0
        .byte 6,9,12,15,18,21,24,0
        .byte 3,6,4,7,5,8,0
        .byte 2,2,0

RowY    ROW_LINES

; For each scale: the bass notes of chords 0 to 3 (0 is the home chord, 2 and 3
; lead back to it) and one for the end, as in ScaleF; and the six rows
; of the run at the end, up or down, all in one part of a split keyboard
BassF
        .byte $4F,$52,$57,$50,$4F, 5,6,7,8,9,10 ; C major, 5 notes
        .byte $52,$4F,$57,$50,$52, 0,3,5,7,9,10 ; A minor
        .byte $1F,$4F,$52,$C6,$1F, 5,6,7,8,9,10 ; E phrygian
        .byte $4F,$52,$57,$50,$4F, 5,6,7,8,9,10 ; C major with B
        .byte $52,$C6,$57,$50,$52, 5,6,7,8,9,10 ; A harmonic minor
        .byte $52,$4F,$C6,$1F,$52, 1,2,4,5,8,10 ; A minor, 5 notes
        .byte $1A,$1F,$4F,$C6,$1A, 5,6,7,8,9,10 ; G major
        .byte $1F,$1A,$52,$50,$1F, 5,6,7,8,9,9 ; E minor, 5 notes
        .byte $1F,$4E,$52,$C6,$1F, 5,6,7,8,9,10 ; E mixolydian
        .byte $52,$4F,$57,$50,$52, 5,6,7,8,9,5 ; A minor, eastern
        .byte $4F,$52,$57,$50,$4F, 1,3,5,7,8,10 ; C major, 5 notes
        .byte $52,$4F,$57,$50,$52, 5,6,7,8,9,10 ; A minor
        .byte $1F,$4F,$52,$C6,$1F, 5,6,7,8,9,10 ; E phrygian
        .byte $4F,$52,$57,$50,$4F, 1,3,5,7,8,10 ; C major with B
        .byte $52,$C6,$57,$50,$52, 1,2,3,4,5,5 ; A harmonic minor
        .byte $52,$4F,$C6,$1F,$52, 5,6,7,8,9,10 ; A minor, 5 notes
        .byte $1A,$1F,$4F,$C6,$1A, 5,6,7,8,9,10 ; G major
        .byte $1F,$1A,$52,$50,$1F, 5,6,7,8,9,9 ; E minor, 5 notes
        .byte $1F,$4E,$52,$C6,$1F, 0,1,2,3,4,5 ; E mixolydian
        .byte $52,$4F,$57,$50,$52, 1,2,3,4,5,5 ; A minor, eastern
        .byte 0,0,0,0,0, 1,3,5,7,8,10 ; drums
FinRow  = BassF+5
KICK2   = cKick2-DrCV
SNAR2   = cSnar2-DrCV
SNARE   = cSnare-DrCV
HAT     = cHat-DrCV
CLAP    = cClap-DrCV
TOMH    = cTomH-DrCV
TOMM    = cTomM-DrCV
TOML    = cTomL-DrCV
BarTab1 .byte 16,16,16,12,16,16,12,16,12,16 ; as BarTab
RitTab  .byte 0,$FF,1,0         ; for each ending: slow down when these are 0
EndLen  .byte 15,10,15,15        ; steps in the last bar
OutBeat .byte KICK2|$80,0,$80,0,SNAR2,0,$80,0
        .byte KICK2|$80,0,$80,0,SNARE,TOMH,TOMM,TOML
        echo "Bank 1 left:", STUBS1-*
        BANK_ENDS 1

; ======================================================================
; BANK 2: the title. Blocks fly in and the paddle plays a tune with them;
; every hit adds a letter. Extra RAM 0 to 65 holds the picture: 6 playfield
; bytes for each of 11 rows (5 for each word, an empty one between).
; ======================================================================
        org $3000
        rorg $F000
        ds 256,$FF              ; the extra RAM sits here
SP_LINES = 124                  ; lines for the two words
SP_STRIP = 44                   ; lines for the paddle and blocks

Splash  lda INTIM               ; (see the timer note in bank 0)
        lda #219                ; the rest of the picture
        sta TIM64T
        lda Playing
        beq SpTitle
        lda #0                  ; final score: no paddle
        sta COLUP0
        if RATE = 0
        beq SpNoHlp
        endif
SpTitle
        if RATE = 0
        lda SWCHB               ; the help screen: after 8 seconds, or when a
        and #$C8                ; switch changes
        ldx SpL
        beq SpHlpIn
        bmi SpNoHlp
        cmp HelpSw
        beq SpHlpSm
        sta HelpSw
        lda #10
        sta SpL
        lda #5
        sta SpRow
        lda #$80
        sta SpY
        sta SpT
SpHlpSm lda SpL
        cmp #10
        bne SpNoHlp
        lda SpT
        bpl SpNoHlp
        jmp GoHelp
SpHlpIn sta HelpSw
SpNoHlp
        endif
        lda #0
        sta CTRLPF
        sta ENAM0
        sta ENAM1
        sta ENABL
        sta GRP1
        sta GRP0
        ldx #8
SpTop   sta WSYNC
        dex
        bne SpTop
        ldy #0
        ldx #0
        clc
        jmp SpLine

; The signature: which of the five bits (Dist, by picture row) this line takes to
; the next one. Two lines for each bit, see XSign in bank 4
SpBit
.L      set 0
        repeat SP_LINES
        if .L < 55
.M      set .L%11
        else
        if .L < 69
.M      set 10
        else
.M      set (.L-69)%11
        endif
        endif
        if .M = 10
        .byte 0
        else
        .byte 1<<(.M/2)
        endif
.L      set .L+1
        repend
        align 256
SpLine  sta WSYNC
        sta COLUPF
        lda RD,x
        sta PF0
        lda RD+11,x
        sta PF1
        lda RD+22,x
        sta PF2
        lda SpBit,y             ; carry: a bit of the signature
        and Dist,x
        cmp #1
        lda RD+33,x             ; right half
        sta PF0
        lda RD+44,x
        sta PF1
        lda RD+55,x
        sta PF2
        ldx SpRows,y
        tya
        adc Frame               ; rainbow rolls, one line on if the carry is set
        ora #$04
        iny
        cpy #SP_LINES
        bcc SpLine
        sta WSYNC
        lda #0
        sta PF0
        sta PF1
        sta PF2

        ; --- place the row of blocks and the one that was hit ---
        lda SpX
        ldx #1
        jsr SpSetX
        ldx #4
        lda SpBX
        clc
        adc #1
        jsr SpSetX
        sta WSYNC
        sta HMOVE
        lda SpCol
        sta COLUP1
        lda #$1C
        sta COLUPF
        lda #%00110000
        sta CTRLPF
        ; how many of the three copies: letters left, and room on screen
        lda #10
        sec
        sbc SpL
        cmp #4
        bcc SpCnt
        lda #3
SpCnt   tay
        lda SpX
        cmp #153-64
        bcc SpCntOk
        cpy #3
        bcc SpCnt2
        ldy #2
SpCnt2  cmp #153-32
        bcc SpCntOk
        cpy #2
        bcc SpCntOk
        ldy #1
SpCntOk lda SpCopy,y
        sta NUSIZ1
        lda SpShow,y            ; 0 if there is none
        sta Temp
        sta HMCLR

        ldx #0
        ldy #SP_STRIP
SpStrLp sta WSYNC
        stx ENABL
        lda SpPad,y
        sta GRP0                ; also shows the shape of the line before
        lda SpBlk,y
        and Temp
        sta GRP1
        tya
        sec
        sbc SpY
        cmp #8
        lda #0
        bcs SpNoBl
        lda #2
SpNoBl  tax
        dey
        bne SpStrLp
        sta WSYNC
        sty GRP1
        sty GRP0
        sty ENABL
        lda #$30
        sta NUSIZ1

        ; --- what happens next ---
        lda Playing
        beq SpOn
        jmp SpEnd
SpOn    ldx SpRow               ; draw one row of the newest letter
        cpx #5
        bcs SpMove
        inc SpRow
        ldy SpL
        dey
        cpy #6
        bcc SpDraw
        txa
        clc
        adc #6                  ; second word
        tax
SpDraw
        lda SpBits+11*0,x
        and SpMask+10*0,y
        ora RD+11*0,x
        sta WR+11*0,x
        lda SpBits+11*1,x
        and SpMask+10*1,y
        ora RD+11*1,x
        sta WR+11*1,x
        lda SpBits+11*2,x
        and SpMask+10*2,y
        ora RD+11*2,x
        sta WR+11*2,x
        lda SpBits+11*3,x
        and SpMask+10*3,y
        ora RD+11*3,x
        sta WR+11*3,x
        lda SpBits+11*4,x
        and SpMask+10*4,y
        ora RD+11*4,x
        sta WR+11*4,x
        lda SpBits+11*5,x
        and SpMask+10*5,y
        ora RD+11*5,x
        sta WR+11*5,x

SpMove  lda SpY                 ; the block that was hit flies up and right
        bmi SpIn
        clc
        adc #2
        cmp #SP_STRIP-8
        bcc SpUp
        lda #$80                ; gone
SpUp    sta SpY
        lda SpBX
        adc #4
        sta SpBX
SpIn    lda SpL
        cmp #10
        bcs SpWait
        dec SpX
        dec SpX
        lda SpX
        cmp #PAD_X+4
        bne SpEnd
        adc #31                 ; hit: the next block is 32 behind (carry set)
        sta SpX
        lda SpTune              ; its note
        asl
        asl
        asl
        adc SpTune
        adc SpTune
        adc SpL
        tax
        ldy SpTunes,x
        lda SpNoteF,y
        sta AUDF0
        lda SpNoteC,y
        sta AUDC0
        lda SpNoteP,y
        sta SpCol
        sta HitCol
        lda #6
        sta FlashH
        lda #12*4+3
        sta Vol0
        lda #2
        sta Dec0
        lda #0
        sta SpRow
        lda #17
        sta SpY
        lda #PAD_X+4
        sta SpBX
        inc SpL
        lda SpL
        cmp #10
        bne SpEnd
        lda #1                  ; the last note rings
        sta Dec0
        bne SpEnd
SpWait  lda Frame               ; wait 17 seconds (half of it: bank 7's help)
        and #3
        bne SpEnd
        inc SpT
        bne SpEnd
        lda #$FE                ; and then a demo
        sta SpL
SpEnd   lda INTIM
        bne SpEnd
        sta WSYNC
        jmp GoSplDn

; Final score: draws SCORE and the six digits under it, a row a frame and
; 8 frames each. Every one has a note.
FinEnd  rts
Final
        if RATE
        lda SpT                 ; a bar for each piece, 1 to 3 blocks high
        cmp #30
        bcc *+3
        rts
        jsr RtRead
        beq RtFin3
        sta Temp                ; so high
        lda SpT
        ldx #-4
        sec
RtFin1  inx                     ; 10 in a row, 4 lines for each row
        inx
        inx
        inx
        sbc #10
        bcs RtFin1
        adc #10
        asl
        asl
        sta Temp3               ; its first column
        inx
        inx                     ; its lowest line
        stx Temp2
RtFin2  ldy Temp3
        jsr RtPix
        iny
        jsr RtPix
        iny
        jsr RtPix
        dec Temp2
        dec Temp
        bne RtFin2
RtFin3  inc SpT
        rts
RtDigP
        ldx #5
        lda #11
RtDig   sta WR+Digs,x
        dex
        bpl RtDig
        ldy Playing
        beq RtDigX
        cpy #S_FINAL
        beq RtDigB
        lda BBar                ; while it counts you in, the number of the
        bmi RtDigN              ; song, 1 to 30, and then its code
        jmp DigCode
RtDigN  lda RD+StartLv
        clc
        adc #1
        ldx #-1
        sec
RtDig2  inx
        sbc #10
        bcs RtDig2
        adc #10
        sta WR+Digs+3
        txa
        sta WR+Digs+2
RtDigX  rts
RtDigB  lda RD+Batch            ; with the results: which batch it is
        ldx #1
        jsr Digit2
        lda RD+Batch2
        ldx #3
        jmp Digit2
RtCol   .byte $06,$44,$1A,$C8   ; no, fair, good: red, yellow, green
RtPix   lda FinByte,y
        clc
        adc Temp2
        tax
        lda RD,x
        ora FinMask,y
        sta WR,x
        rts
RtRead  pha                     ; the rating of piece A
        lsr
        lsr
        tax
        lda Score,x
        cpx #6
        bcc *+5
        lda RD+HiScore-6,x
        sta Temp
        pla
        and #3
        tay
        beq RtRead2
RtRead1 lsr Temp
        lsr Temp
        dey
        bne RtRead1
RtRead2 lda Temp
        and #3                  ; (0: not yet)
        rts
        else
        lda SpT                 ; 0 to 4 letters, 5 to 10 digits. Each on
        cmp #11                 ; their own: twice six digits
        bcc FinOn
        bne FinEnd
        bit RD+Two
        bpl FinEnd
FinOn
        ldx SpRow
        bne FinDraw
        ldy SpTune              ; its note
        beq FinTune
        ldy #11
FinTune tya
        clc
        adc SpT
        tay
        ldx FinTunes,y
        lda SpNoteF,x
        sta AUDF0
        lda SpNoteC,x
        sta AUDC0
        lda #12*4+3
        sta Vol0
        ldy SpT
        lda FinDec,y
        bne FinDecO
        lda #1
FinDecO sta Dec0
        ldx SpRow
FinDraw cpx #5
        bcc FinRowA
        jmp FinNext
FinRowA
        ldy SpT
        bit RD+Two
        bmi FinVs
        cpy #5
        bcs FinDig
        lda FinWord,y           ; letter: place in the font
        bne FinRow1
FinDig  tya                     ; digit 5 and 6 are in the highest byte
        sbc #5                  ; carry is set
        eor #7
        lsr                     ; 3, 3, 2, 2, 1, 1
        tay
        lda Score-1,y
        bcs FinHigh             ; the left one of the two
        and #15
        bpl FinDig2
FinHigh lsr
        lsr
        lsr
        lsr
FinDig2 sta Temp
        asl
        asl
        adc Temp
FinRow1 clc
        adc SpRow
        tay
        lda FinFont,y
        sta Temp                ; 5 pixels, from bit 7
        ldy SpT
        txa
        cpy #5
        bcc FinTop
        adc #5                  ; second line of the picture (carry is set)
FinTop  sta Temp2               ; row of the picture
        lda FinCol,y
FinPixG tay
FinPix  asl Temp
        bcc FinNo
        lda FinByte,y
        clc
        adc Temp2
        tax
        lda RD,x
        ora FinMask,y
        sta WR,x
FinNo   iny
        lda Temp
        bne FinPix
        beq FinNext
FinVs   tya                     ; digit 0 to 5 above, 6 to 11 below
        ldy #2
        cmp #6
        bcc FinVs1
        sbc #6
        ldy #5
FinVs1  sta Temp2               ; place in the line
        lsr
        sta Temp
        tya
        sec
        sbc Temp                ; the byte with this digit
        tay
        lda Temp2
        lsr
        lda Score,y
        bcs FinVs2
        lsr
        lsr
        lsr
        lsr
FinVs2  and #15
        clc
        sta Temp
        ldy SpRow               ; 3 pixels wide, to leave room for P1 and P2
        lda Font1Row,y
        adc Temp                ; (carry is clear)
        tay
        lda Font1H,y
        sta Temp
        lda Temp2
        asl
        asl
        adc #13
        tay
        lda SpT
        cmp #6
        txa
        bcc FinVs3
        adc #5                  ; (carry is set)
FinVs3  sta Temp2
        tya
        jmp FinPixG
FinNext inc SpRow
        lda SpRow
        cmp #8
        bcc FinRowX
        lda #0
        sta SpRow
        inc SpT
FinRowX rts
        endif

        align 16
SpSetX  clc                     ; as SetX in bank 0; X = 1 player 1, 4 ball
        adc #3
        sec
        sta WSYNC
SpDiv   sbc #15
        bcs SpDiv
        eor #7
        asl
        asl
        asl
        asl
        sta HMP0,x
        sta RESP0,x
        rts

        align 256
SpRows                          ; picture row of the next line
.L      set 1
        repeat SP_LINES
        if .L < 55
        .byte .L/11
        else
        if .L < 69
        .byte 5
        else
        if .L < 124
        .byte (.L-69)/11+6
        else
        .byte 5
        endif
        endif
        endif
.L      set .L+1
        repend
SpPad   ds 10,0
        ds 24,$F0
        ds 11,0
SpBlk   ds 18,0
        ds 11,$FF
        ds 16,0
SpCopy  .byte $30,$30,$32,$36   ; copies 32 pixels apart
SpShow  .byte 0,$FF,$FF,$FF
; the C major scale of level 1
SpNoteC .byte 12,12,12,12,12,4,4,4,4,4,4
SpNoteF .byte 23,19,17,15,11,29,26,23,19,17,14
SpNoteP ROW_COLOURS
SpTunes .byte 5,7,8,7,5,4,5,6,7,5       ; C E G E C A C D E C
        .byte 10,9,8,7,8,7,6,5,6,5      ; C A G E G E D C D C
        .byte 1,3,5,7,8,7,8,9,8,10      ; C E C E G E G A G C
        .byte 7,7,6,5,6,7,8,9,8,5       ; E E D C D E G A G C
; ======================================================================
; The score display. The game picks the digits (Digs) once a step; they are
; drawn straight from the font, two lines for each of the five rows.
; Y = 0: pick, 1: final score, 2: draw, 3: draw the second player's score
; ======================================================================
        mac DIG_ROW             ; row {1} from the top
.K      set {1}               ; (row of the first table)
FONT_1H set Fonts+.K*FONTW
FONT_1L set Fonts+((.K+5)/11)*256+((.K+5)%11)*FONTW
FONT_2L set Fonts+((.K+10)/11)*256+((.K+10)%11)*FONTW
FONT_2H set Fonts+((.K+15)/11)*256+((.K+15)%11)*FONTW
        ldy #1
.Line   sta WSYNC
        ldx Draw1
        lda FONT_1L,x
        sta PF1
        ldx Draw1+1
        lda FONT_2L,x
        ldx Draw1+2
        ora FONT_2H,x
        sta PF2
        ldx Draw1+3             ; right half
        lda FONT_2H,x
        sta PF0
        ldx Draw1+4
        lda FONT_1H,x
        ldx Draw1+5
        ora FONT_1L,x
        sta PF1                 ; cycle 54, the last moment
        lda #0
        sta PF2
        sta PF0
        dey
        bpl .Line
        endm

Digits  dey
        bpl DigNoP
        jmp DigPick
FinalJ  jmp Final
DigNoP  beq FinalJ
        dey
        beq DigOne
        dey
        beq DigTwoJ
        dey
        bne *+5
        jmp Colors
        jmp Settle
DigTwoJ jmp DigTwo
DigOne                          ; this takes until the next line, always
        lda #%10000000          ; beam on, paddle input still grounded
        sta VBLANK
.N      set 0
        repeat 6
        lda RD+Digs+.N
        sta Draw1+.N
.N      set .N+1
        repend
DigDraw DIG_ROW 0
        DIG_ROW 1
        DIG_ROW 2
        DIG_ROW 3
        DIG_ROW 4
        sta WSYNC
        lda #0
        sta PF1
        rts
DigTwo                          ; the wall is on; it stays for four lines
.N      set 0
        repeat 3
        lda Score+5-.N
        and #15
        sta Draw1+1+2*.N
        lda Score+5-.N
        lsr
        lsr
        lsr
        lsr
        sta Draw1+2*.N
.N      set .N+1
        repend
        sta WSYNC
        lda RD+Comp             ; or, for a moment, who that is
        and #SAYWHO
        beq DigTwo3
        ldx #12
        lda RD+Comp
        and #2
        bne *+4
        ldx #18
.N      set 0
        repeat 6
        lda Words+.N,x
        sta Draw1+.N
.N      set .N+1
        repend
DigTwo3 sta WSYNC
        sta WSYNC
        lda #0
        sta PF0
        sta PF1
        sta PF2
        sta CTRLPF
        lda RD+Comp             ; (no jsr: the digits are on the stack)
        and #2
        beq DigTwo2
        lda #COL_COMP^COL_PAD2
DigTwo2 eor #COL_PAD2
        sta COLUPF
        jmp DigDraw
ColTwo  lda RD+Comp             ; the second player's colour
        and #2
        ora RD+ColL
        beq ColTwo2
        lda #COL_COMP
        rts
ColTwo2 lda #COL_PAD2
        rts

; --- colours, once a frame. Y = 4 ------------------------------------
Colors  lda Frame
        and #$3F
        bne ColNoS
        lda RD+Comp
        and #SAYWHO
        beq ColNoS
        lda RD+Comp
        sec
        sbc #SAYWHO/3
        sta WR+Comp
ColNoS  lda #0
        sta COLUBK
        ldx #COL_PAD
        ldy Mult
        lda WallTab-1,y
        if RATE
        ldy Playing
        beq RtCol1
        cpy #S_FINAL
        beq RtCol1
        ldy RD+PadTop2
        lda RtCol,y
RtCol1
        else
        ldx RD+Two              ; the one-note bass (Groove, bank 6): the walls
        bmi ColWal              ; pulse with it. Not with two scores
        tay
        lda BBar
        cmp #4
        bcs ColWalY
        bit RD+WaveN            ; (no bass yet)
        bpl *+6
        cmp #2
        bcc ColWalY
        lda BProg
        and #4
        bne ColWalY
        lda RD+SongSd
        and #$10
        beq ColWalY
        ldx RD+Style
        lda WalSty,x
        beq ColWalY
        lda Playing
        cmp #S_PLAY
        bne ColWalY
        lda Vol1
        sec
        sbc #8
        bcc ColWalY
        lsr
        lsr
        and #$FE                ; 4 at most
        sta Temp
        tya
        clc
        adc Temp
        tay
ColWalY tya
ColWal  ldx #COL_PAD
        endif
        sta WallCol
        lda FlashH
        beq NoFlH
        dec FlashH
        ldx HitCol
NoFlH   lda FlashM
        beq NoFlM
        dec FlashM
        cmp #BURST-REDWALL+1
        bcc NoFlM
        lda #COL_MISS           ; a miss: red walls for a moment
        sta WallCol
        ldy Playing             ; lost: all of it dark red
        cpy #S_OVER
        bne NoFlM
        lda #$40
        sta COLUBK
NoFlM   lda RD+Two
        bne ColTwoP
        ldy Playing             ; one player: the paddle is the ball, but not
        beq ColOne              ; on the title
        cpy #S_FINAL
        beq ColOne
        stx BlCol
        ldx #COL_PAD
        lda DiagRow             ; the row where the white block is due, or the
        and #15                 ; short note that bounces off
        tay
        lda DiagY
        cmp #FIELD_H
        bcc ColRow
        lda EchoS               ; (or the one that hops away)
        bmi ColBl
        and #15
        cmp #ECHONLY
        beq ColBl
        tay
        bpl ColRow
ColBl   ldy BlRow
        bmi ColOne2
ColRow
        lda RD+ColR,y
        tax
        jmp ColOne2
ColTwoP bmi ColVs
        lda RD+HitBy            ; two players: who hit it flashes
        beq ColP1
        cpx #COL_PAD            ; flash over
        beq ColP1
        stx BlCol
        ldx #COL_PAD
        bne ColOne
ColP1   jsr ColTwo
        sta BlCol
ColOne  cpx #COL_PAD
        bne ColOne2
        lda RD+ColL
        beq ColOne2
        ldx #COL_ONE
ColOne2 stx COLUP0
        lda #$1C                ; score
ColScr
        ldy Playing
        bne ScFinal
        ldy Timer
        bne ScBlue
        ldy Frame               ; title: the high score in red
        bpl ScCol
        lda #$4C
        bne ScCol
ScGreen lda #$CA
        bne ScCol
ScFinal
        if RATE
        cpy #S_FINAL
        beq ScGreen
        ldy RD+PadTop2          ; in the colour of the rating
        lda RtCol,y
        bne ScCol
        endif
        cpy #S_SONG             ; a song's code in green
        beq ScGreen
        bit RD+Comp
        bvs ScGreen
        cpy #S_FINAL            ; high score in red, level in blue
        bne ScCard
        ldy Frame
        bmi ScBlue
        lda #$4C
        bne ScCol
ScCard  cpy #S_CARD
        bne ScCol
        lda Timer
        cmp #90
        bcs ScGreen
ScBlue  lda #$9C
ScCol   sta WR+ScoreCol
        if REWARD
        jmp ScEnd
ScShim
        endif
        if RATE = 0
        jmp ColShim
        else
        rts
        endif
ColVs   stx Temp                ; each on their own: both may flash
        ldy Mult+1
        lda WallTab-1,y
        sta WR+WallCol2
        jsr ColTwo
        tay
        lda RD+HitBy
        and #2
        beq ColVs2
        cpx #COL_PAD
        beq ColVs2
        ldy Temp
ColVs2  sty BlCol
        lda RD+HitBy
        lsr
        bcs ColVs1
        ldx #COL_PAD
ColVs1  cpx #COL_PAD
        bne ColVs3
        lda RD+ColL
        beq ColVs3
        ldx #COL_ONE
ColVs3  stx COLUP0
        lda RD+ColL             ; the first player's score
        beq ColVs4
        lda #COL_ONE^COL_PAD
ColVs4  eor #COL_PAD
        jmp ColScr
        if RATE = 0
ColShim lda Frame               ; a shield shimmers in every other frame, see Field2
        lsr
        bcc ColShX
        ldx #SHIELD
        cpx PadH2
        bne ColSh1
        lda Timer
        lsr
        lsr
        lsr
        lsr
        jsr ShCol
        sta BlCol
ColSh1  cpx PadH
        bne ColShX
        lda Timer
        and #15
        jsr ShCol
        ldy RD+Two
        beq ColSh2
        sta COLUP0
        rts
ColSh2  sta BlCol
ColShX  rts
; the colour of a shield with A steps to go. At the end it flashes, darker each time
ShCol   cmp #4
        bcs ShCol1
        asl
        ora #$A0
        tay
        lda Frame
        and #4
        beq ShCol2              ; (black: not to be seen)
        tya
ShCol2  rts
ShCol1  lda Frame
        lsr
        and #6
        ora #$A8
        rts
        endif
WallTab .byte $06,$94,$64,$26   ; wall colour for each multiplier
        if RATE = 0
WalSty  .byte 1,1,1,0,0,0,0,1,0,1 ; as OneSty
        endif

; Y = 5: the end of a step for two players, each on their own
; who has to pay for what got away? Of two players
; - who was busy with another note (hit one in this step, or holds a long one)
;   does not pay when the other one was not
; - if neither was, the one farther away from it pays (as far: both)
; - if both were, both pay
; A block of one colour is its owner's; who is alone pays for everything.
Settle  lda #0
        sta Temp3               ; 1 = someone did
        sta Temp5
        lda RD+VStep
        and #3
        beq SetPay
        lda #3
        sta Temp5
        cmp RD+Alive
        bne SetPay
        and RD+VGot
        sta Temp5
        ldy #ROWS-1             ; long notes that a paddle takes in
SetHeld lda Kind,y
        and #$8F
        cmp #K_FLY|LONGFLY
        bne SetHel3
        ldx #1
SetHel1 jsr Gap
        cmp #9
        bcs SetHel2
        lda Temp5
        ora VBit,x
        sta Temp5
SetHel2 dex
        bpl SetHel1
SetHel3 dey
        bpl SetHeld
        lda Temp5
        beq SetFar0
        eor #3                  ; the other one; both busy: both
        bne *+4
        lda #3
        sta Temp5
        bne SetPay
SetFar0 lda RD+VGot
        lsr
        lsr
        lsr
        lsr
        tay
SetFar  ldx #0
        jsr Gap
        sta Temp2
        inx
        jsr Gap
        ldx #3
        cmp Temp2
        beq SetFar1
        dex
        bcs SetFar1
        dex
SetFar1 txa
        ora Temp5
        sta Temp5
        lda RD+VStep            ; and the second one
        and #2
        beq SetPay
        eor RD+VStep
        sta WR+VStep
        ldy RD+VRow
        bpl SetFar              ; always
SetPay  lda RD+VStep            ; and the owners
        lsr
        lsr
        lsr
        lsr
        ora Temp5
        and RD+Alive
        sta Temp5
        ldx #1
VSetLp  lda Temp5
        and VBit,x
        beq VSetNo
        jsr VPay
VSetNo  dex
        bpl VSetLp
        lda Temp3
        beq VSetX
        lda #BURST-REDWALL      ; (no red walls here)
        sta FlashM
        inc Misses
VSetX   rts
; lines between the paddle of player X and row Y, 0 if they touch
Gap     lda PadTop
        cpx #0
        beq *+5
        lda RD+PadTop2
        sta Temp
        lda RowY2,y
        clc
        adc #BLOCK_H
        sec
        sbc Temp
        bcs GapBel
        eor #$FF                ; the paddle is below it
        adc #1
        rts
GapBel  sbc #BLOCK_H
        bcc Gap0
        sbc PadH,x
        bcs GapX
Gap0    lda #0
GapX    rts
RowY2   ROW_LINES
VBit    .byte 1,2

VPay    ldy #1
        sty Temp3
        sty Mult,x
        lda Streak,x            ; right after another miss: costs 1
        bne VPay1
        lda FlashM
        bne VPay2
VPay1   iny                     ; else 2, from level 51 on 3
        lda Level
        cmp #COSTLY
        bcc VPay2
        iny
VPay2   lda #0
        sta Streak,x
VPayLp  dec Meter,x
        bmi VPayOut
        dey
        bne VPayLp
        rts
VPayOut
        lda RD+Alive            ; out for the rest of this song
        eor VBit,x
        sta WR+Alive
        lda RD+ColL
        beq VPayOu3
        lda #COL_ONE            ; all blocks are for the other one now
        cpx #0
        bne *+4
        lda #COL_TWO
        ldy #ROWS-1
VPayOu2 sta WR+ColR,y
        dey
        bpl VPayOu2
VPayOu3
        lda #LOST
        sta Meter,x
        rts

CODETIME = 110                  ; frames for the code on the card between songs
; --- the code of a song: its level and four digits
DigCode lda SongNo
        clc
        adc #1
DigCod1 ldx #-1
        sec
DigCod2 inx
        sbc #10
        bcs DigCod2
        adc #10
        sta WR+Digs+1
        txa
        sta WR+Digs
        lda RD+SongSd
        ldx #2
        jsr Digit2
        lda RD+SongSd+1
        ldx #4
        jsr Digit2
        lda Playing
        cmp #S_SONG
        bne DigCodX
        lda Frame               ; the one you can change blinks
        and #$18
        bne DigCodX
        ldx CStep
        cpx #6
        bcs DigCodX
        lda #11
        sta WR+Digs,x
DigCodX rts

DigPick
        if RATE
        jmp RtDigP
        endif
        ldy Playing
        beq DigTit
        cpy #S_SONG
        beq DigCode
        bit RD+Comp             ; listening: which song is it?
        bvs DigCode
        cpy #S_CARD
        bne DigPic1
        lda Timer               ; first the code of the song that is over
        cmp #90
        bcc DigCard
        clc
        lda SongNo
        bcc DigCod1             ; always
DigPic1
        cpy #S_FINAL
        bne DigPic2
        lda Frame               ; final score: high score, then level
        bpl DigHi
        bmi DigCard
DigTit  ldy Timer               ; title: the level picked with SELECT
        bne DigCard
        lda Frame               ; or last score, then high score
        bmi DigHi
DigSc   lda Score+2
        ldx #0
        jsr Digit2
        lda Score+1
        ldx #2
        jsr Digit2
        lda Score
        ldx #4
        bne Digit2
DigHi   lda RD+HiScore+2
        ldx #0
        jsr Digit2
        lda RD+HiScore+1
        ldx #2
        jsr Digit2
        lda RD+HiScore
        ldx #4
        bne Digit2
DigCard lda #11                 ; blank, "L", blank, level number, blank
        sta WR+Digs+0
        sta WR+Digs+2
        sta WR+Digs+3
        sta WR+Digs+5
        lda #10
        sta WR+Digs+1
        ldx SongNo
        cpx #99                 ; (after level 99 it stays 99)
        beq *+3
        inx
        txa
        ldx #-1
DigTen  inx
        sec
        sbc #10
        bcs DigTen
        adc #10
        sta WR+Digs+4
        cpx #10
        bcs DigTenX
        txa
        beq DigTenX             ; no leading zero
        sta WR+Digs+3
DigTenX rts

Digit2  sta Temp
        lsr
        lsr
        lsr
        lsr
        sta WR+Digs,x
        lda Temp
        and #15
        sta WR+Digs+1,x
        rts

DigPic2 lda RD+Comp             ; two players, for a moment: what they chose
        and #SAYWHO
        beq DigScJ
        ldx #0
        cmp #SAYWHO             ; first: versus or team
        bne DigWho
        lda RD+Two
        bmi DigWord
        ldx #6
        bne DigWord
DigWho  lda RD+Two              ; then who plays the second paddle; with a
        bmi DigScJ              ; score each that is at the bottom
        ldx #12
        lda RD+Comp
        and #2
        bne DigWord
        ldx #18
DigWord ldy #0
DigWrd1 lda Words,x
        sta WR+Digs,y
        inx
        iny
        cpy #6
        bcc DigWrd1
        rts
DigScJ  jmp DigSc
Words   .byte 12,13,14,5,15,5
        .byte 11,16,13,17,18,11
        .byte 11,19,20,15,11,11
        .byte 21,15,18,17,22,11

; Digits 0-9, L, blank and the letters V E R U T A M C P H N: 5 rows of 23, top row first,
; one table for each place in the playfield bytes. No row crosses a page:
; 11 of them in each (FONT_AT).
FONTW   = 23
        align 256
Fonts
Font1H
        .byte $E0,$40,$E0,$E0,$A0,$E0,$E0,$E0,$E0,$E0,$80,$00
        .byte $A0,$E0,$C0,$A0,$E0,$40,$A0,$E0,$E0,$A0,$C0
        .byte $A0,$C0,$20,$20,$A0,$80,$80,$20,$A0,$A0,$80,$00
        .byte $A0,$80,$A0,$A0,$40,$A0,$E0,$80,$A0,$A0,$A0
        .byte $A0,$40,$E0,$E0,$E0,$E0,$E0,$20,$E0,$E0,$80,$00
        .byte $A0,$C0,$C0,$A0,$40,$E0,$E0,$80,$E0,$E0,$A0
        .byte $A0,$40,$80,$20,$20,$20,$A0,$20,$A0,$20,$80,$00
        .byte $A0,$80,$A0,$A0,$40,$A0,$A0,$80,$80,$A0,$A0
        .byte $E0,$E0,$E0,$E0,$20,$E0,$E0,$20,$E0,$E0,$E0,$00
        .byte $40,$E0,$A0,$E0,$40,$A0,$A0,$E0,$80,$A0,$A0
Font1L
        .byte $0E,$04,$0E,$0E,$0A,$0E,$0E,$0E,$0E,$0E,$08,$00
        .byte $0A,$0E,$0C,$0A,$0E,$04,$0A,$0E,$0E,$0A,$0C
        .byte $0A,$0C,$02,$02,$0A,$08,$08,$02,$0A,$0A,$08,$00
        .byte $0A,$08,$0A,$0A,$04,$0A,$0E,$08,$0A,$0A,$0A
        .byte $0A,$04,$0E,$0E,$0E,$0E,$0E,$02,$0E,$0E,$08,$00
        .byte $0A,$0C,$0C,$0A,$04,$0E,$0E,$08,$0E,$0E,$0A
        .byte $0A,$04,$08,$02,$02,$02,$0A,$02,$0A,$02,$08,$00
        .byte $0A,$08,$0A,$0A,$04,$0A,$0A,$08,$08,$0A,$0A
        .byte $0E,$0E,$0E,$0E,$02,$0E,$0E,$02,$0E,$0E,$0E,$00
        .byte $04,$0E,$0A,$0E,$04,$0A,$0A,$0E,$08,$0A,$0A
Font2L
        .byte $07,$02,$07,$07,$05,$07,$07,$07,$07,$07,$01,$00
        .byte $05,$07,$03,$05,$07,$02,$05,$07,$07,$05,$03
        ds 3,0
        .byte $05,$03,$04,$04,$05,$01,$01,$04,$05,$05,$01,$00
        .byte $05,$01,$05,$05,$02,$05,$07,$01,$05,$05,$05
        .byte $05,$02,$07,$07,$07,$07,$07,$04,$07,$07,$01,$00
        .byte $05,$03,$03,$05,$02,$07,$07,$01,$07,$07,$05
        .byte $05,$02,$01,$04,$04,$04,$05,$04,$05,$04,$01,$00
        .byte $05,$01,$05,$05,$02,$05,$05,$01,$01,$05,$05
        .byte $07,$07,$07,$07,$04,$07,$07,$04,$07,$07,$07,$00
        .byte $02,$07,$05,$07,$02,$05,$05,$07,$01,$05,$05
Font2H
        .byte $70,$20,$70,$70,$50,$70,$70,$70,$70,$70,$10,$00
        .byte $50,$70,$30,$50,$70,$20,$50,$70,$70,$50,$30
        .byte $50,$30,$40,$40,$50,$10,$10,$40,$50,$50,$10,$00
        .byte $50,$10,$50,$50,$20,$50,$70,$10,$50,$50,$50
        .byte $50,$20,$70,$70,$70,$70,$70,$40,$70,$70,$10,$00
        .byte $50,$30,$30,$50,$20,$70,$70,$10,$70,$70,$50
        .byte $50,$20,$10,$40,$40,$40,$50,$40,$50,$40,$10,$00
        .byte $50,$10,$50,$50,$20,$50,$50,$10,$10,$50,$50
        .byte $70,$70,$70,$70,$40,$70,$70,$40,$70,$70,$70,$00
        .byte $20,$70,$50,$70,$20,$50,$50,$70,$10,$50,$50

; final score: 0 to 9, S, C, O, R, E
FinFont
        .byte %01110000,%10001000,%10001000,%10001000,%01110000
        .byte %00100000,%01100000,%00100000,%00100000,%01110000
        .byte %11110000,%00001000,%01110000,%10000000,%11111000
        .byte %11110000,%00001000,%01110000,%00001000,%11110000
        .byte %10010000,%10010000,%11111000,%00010000,%00010000
        .byte %11111000,%10000000,%11110000,%00001000,%11110000
        .byte %01110000,%10000000,%11110000,%10001000,%01110000
        .byte %11111000,%00001000,%00010000,%00100000,%00100000
        .byte %01110000,%10001000,%01110000,%10001000,%01110000
        .byte %01110000,%10001000,%01111000,%00001000,%01110000
        .byte %01111000,%10000000,%01110000,%00001000,%11110000
        .byte %01111000,%10000000,%10000000,%10000000,%01111000
        .byte %01110000,%10001000,%10001000,%10001000,%01110000
        .byte %11110000,%10001000,%11110000,%10010000,%10001000
        .byte %11111000,%10000000,%11110000,%10000000,%11111000
FinWord .byte 50,55,60,65,70
FinCol  .byte 5,11,17,23,29, 2,8,14,20,26,32
Font1Row .byte 0,FONTW,2*FONTW,3*FONTW,4*FONTW
; tunes for the word and the digits: lost, and a new high score
FinTunes .byte 8,7,6,5,4,5,4,3,2,3,1
        .byte 1,2,3,5,6,5,7,8,7,8,10
FinDec  .byte 3,3,3,3,2,3,3,3,3,3,1
FinByte                         ; byte and bit of each playfield column
        .byte 0,0,0,0,11,11,11,11,11,11
        .byte 11,11,22,22,22,22,22,22,22,22
        .byte 33,33,33,33,44,44,44,44,44,44
        .byte 44,44,55,55,55,55,55,55,55,55
FinMask
        .byte 16,32,64,128,128,64,32,16,8,4
        .byte 2,1,1,2,4,8,16,32,64,128
        .byte 16,32,64,128,128,64,32,16,8,4
        .byte 2,1,1,2,4,8,16,32,64,128
; the picture: byte by byte, 11 rows each
SpBits
        .byte $C0,$40,$C0,$40,$40,$00,$00,$00,$00,$00,$00
        .byte $EF,$28,$EF,$08,$08,$00,$0F,$02,$02,$02,$02
        .byte $3D,$45,$45,$45,$3D,$00,$45,$44,$44,$44,$7C
        .byte $F0,$10,$10,$10,$F0,$00,$10,$30,$50,$90,$10
        .byte $20,$A0,$A0,$A0,$3E,$00,$BE,$A0,$BC,$A0,$BE
        .byte $1F,$01,$0F,$01,$1F,$00,$00,$00,$00,$00,$00
; the part of the picture that belongs to each of the 10 letters
SpMask
        .byte $C0,$00,$00,$00,$00,$00,$00,$00,$00,$00
        .byte $E0,$0F,$00,$00,$00,$00,$0F,$00,$00,$00
        .byte $00,$01,$7C,$00,$00,$00,$01,$7C,$00,$00
        .byte $00,$00,$00,$F0,$00,$00,$00,$00,$F0,$00
        .byte $00,$00,$00,$80,$3E,$00,$00,$00,$80,$3E
        .byte $00,$00,$00,$00,$00,$1F,$00,$00,$00,$00
        if REWARD
ScEnd   lda Playing             ; fade to black before a reward song
        cmp #S_HOLD
        beq *+5
ScShimJ jmp ScShim
        lda Timer
        cmp #15
        bcs ScShimJ
        ldx SongNo              ; (as in ShSet, bank 4)
        cpx #REW_1-1
        beq ScFade
        cpx #REW_2-1
        beq ScFade
        cpx #REW_3-1
        bne ScShimJ
ScFade  sta COLUP0              ; (paddles: grey)
        sta BlCol
        and #1                  ; (every second row in each frame)
        ora #8
        tax
        inx
ScFad1  lda RD+ColR,x
        jsr ScDim
        sta WR+ColR,x
        dex
        dex
        bpl ScFad1
        lda WallCol
        jsr ScDim
        sta WallCol
        lda RD+WallCol2
        jsr ScDim
        sta WR+WallCol2
        lda RD+ScoreCol
        jsr ScDim
        sta WR+ScoreCol
        rts
ScDim   sta Temp                ; colour A, not brighter than Timer
        and #15
        cmp Timer
        lda Temp
        bcc ScDimX
        and #$F0
        ora Timer
        ldy Timer
        bne ScDimX
        tya
ScDimX  rts
        endif
        echo "Bank 2 left:", STUBS2-*
        BANK_ENDS 2
; ======================================================================
; BANK 3: the composer. Called once a frame, on frame 1 and 2 of a step.
; ======================================================================
        org $4000
        rorg $F000
        ds 256,$FF              ; the extra RAM sits here

; ======================================================================
; Composer: runs once a step, LEAD steps ahead of the backing track
; ======================================================================
Cmp3    lda Phase
        bmi CmpLate
        ldx RD+Two              ; each on their own: a frame later
        bpl Cmp3On
        sec
        sbc #1
Cmp3On
        cmp #2
        bcs Cmp3Ge2
        jmp Compose
Cmp3Ge2 bne Extra
CmpLate
        if REWARD
        cmp #SHOW
        bne *+5
        jmp ShTune
        endif
        jmp Late
; Two players: single blocks off the beat, in the half of the field that
; the last note is not in, so that each player has something to do. Takes
; a free row whose note is in the chord.
Extra   lda Sects
        bmi ExtraY
        bne ExtraOn
        lda CBar                ; not when the song is about to close
        cmp #7
        bcs ExtraY
ExtraOn lda RD+Two              ; a second note is due in this frame: no time
        bpl ExtraO2
        lda RD+PendRow2
        bmi ExtraO2
        rts
ExtraO2 lda RD+WaveC
        cmp #W_CHORD*8
        beq ExtraY
        ldx Level
        lda RD+Two
        bpl ExtraCo
; Each on their own: now and then a block that is due together with the
; note that was launched just now, so that both players are needed.
        lda RD+DrumL
        bne ExtraY
        lda RD+Alive
        cmp #3
        bne ExtraY
        lda RD+VFull            ; no time to draw many more
        asl
        cmp #2*5
        bcs ExtraY
        ldy Note
        lda Kind,y
        beq ExtraY
        lda Dist,y
        cmp #LEAD
        bne ExtraY
        lda CStep
        cpx #9
        bcs ExtraV              ; from level 10 on any step, below on a beat,
        cpx #3
        bcs ExtraV2
        and #15                 ; at first only the first one of a bar
        bpl ExtraV1
ExtraV2 and #7
ExtraV1 cmp #1
        bne ExtraY
        beq ExtraAd
ExtraV  jsr RandAny
        and #1
        bne ExtraY
        beq ExtraAd
ExtraY  rts
ExtraCo lda RD+DrumL            ; (the beat is enough)
        bne ExtraY
        lda CStep               ; one step ahead already
        cpx #4                  ; from level 5 twice as often
        bcs ExtraM
        and #7
        bpl ExtraC
ExtraM  and #3
ExtraC  cmp #3
        bne ExtraX
ExtraAd lda Prog
        ldx CBar
        jsr Chord3
        lda ChordBit,y
        sta Temp2
        jsr RandAny
        and #3
        clc
        adc #1                  ; row 1 to 4
        ldx Note
        cpx #ROWS/2+1
        bcs ExtraLo
        adc #5                  ; or 6 to 9
ExtraLo sta Temp
        ldy #4
ExtraLp sty Temp3
        lda Temp
        clc
        adc Offs,y
        tax
        lda Kind,x
        bne ExtraNo
        txa
        clc
        adc RD+ScOfs
        tay
        lda ChordTab,y
        and Temp2
        beq ExtraNo
        ldy Note                ; (an accent, too)
        lda Kind,y
        and #WIDE|15
        cmp #WIDE|1
        beq *+4
        lda #1
        sta Kind,x
        lda #LEAD
        sta Dist,x
        ldy Note                ; two colours: not the one's who has that note
        lda Kind,y
        eor #OWN2
        jmp Own
ExtraX  rts
ExtraNo ldy Temp3
        dey
        bpl ExtraLp
        rts

; The tempo goes one frame per beat at a time to where it should be: the
; level's, a little quicker in each section, and a little slower or quicker
; with the kind of balls. Never under a long note or an arc ball.
; Two-colour levels: the block that was launched in row X belongs to player 1
; (bit 6 of A = 0) or 2. Keeps X
Own     ldy RD+ColL
        beq OwnX
        and #OWN2
        ldy RD+Alive
        cpy #3
        beq OwnBoth
        dey                     ; only one of them left: takes them all
        beq OwnBot1
        lda #OWN2
        bne OwnBoth
OwnBot1 tya
OwnBoth tay
        ora Kind,x
        sta Kind,x
        lda #COL_ONE
        cpy #0
        beq OwnSet
        lda #COL_TWO
OwnSet  sta WR+ColR,x
OwnX    rts
RandAny lda Rand                ; good enough, and quick
        eor Rnd
        eor SeedB
        rts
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
        bne SameSeJ
        dec Sects
        bmi CmpClos
SameSeJ jmp SameSec
CmpClos
        jsr RandMain            ; the song closes: pick a melody
        and #3
        asl
        asl
        asl
        tax
        ldy OutRow,x            ; its first row is taken? Then another one
        lda Kind,y
        beq *+6
        txa
        eor #8
        tax
        lda RD+DrumL
        beq *+4
        ldx #OutDrum-OutRow
        stx OutI
        lda Rand+1              ; and an ending, not the same as last time
        and #3
        cmp #3
        bcc OutEnd
        lda #0
OutEnd  sec
        adc RD+EndTyp
        and #3
        sta WR+EndTyp
        cmp #E_CHORD
        bne OutNow
        lda RD+ColL             ; (no chord in two colours, or for drums)
        ora RD+DrumL
        beq OutWide
        lda #E_LONG
        sta WR+EndTyp
        beq OutNow
OutWide
        lda #16+LEAD+6          ; the paddle grows as the melody starts
        sta WR+WideT
; Closing melody: four beats that walk to the key note, which comes on the first
; beat of the last bar.
OutNow  ldx OutI
        lda OutRow,x
        tay
        lda Kind,y              ; row still in use: take the nearest free one
        beq OutFree
        sty Temp
        jsr FindFree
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
        tya
        tax
        asl
        asl
        asl
        asl
        asl
        asl
        jmp Own
OutLast ldx #NONE
        stx OutI
        ldx RD+EndTyp
        lda OutKind,x
        beq OutChor
        sta Kind,y
        and #15
        cmp #K_BAR              ; two colours: a long one is for both
        beq OutLon
        tya
        tax
        lda Rnd
        jmp Own
OutLon  ldx RD+ColL
        beq OutLonX
        tya
        tax
        lda #COL_PAD
        sta WR+ColR,x
OutLonX rts
OutChor lda #3                  ; a chord around row 3
        sta WR+MidQ
        rts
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

CmpGo   lda ArcQ
        bne CmpArc
        dec Wait
        beq CmpNow
        jmp CmpEnd
; An arc ball is out: ArcQ counts the steps to its last return. Nothing else is
; due when it comes back, whatever the groove, and at most one note while it is
; away: 3 to 5 steps before the return, and near the row where that will be
CmpArc  dec ArcQ
        ldx ArcRow
        lda ArcTo3,x
        sta Note
        lda ArcQ
        and #7
        beq ArcBack
        cmp #6
        bcs CmpArcE
        cmp #3
        bcc CmpArcE
        lda #3                  ; (up to two rows away)
        sta Tight
        lda Event2
        bne CmpNow
CmpArcE jmp CmpEnd
ArcBack lda Note
        sta ArcRow
        lda #$41                ; (for the next time)
        ldx ArcQ
        bne *+4
        lda #0
        sta Event2
        ldy #4                  ; then 4 steps for the way to the next one, or
        lda RD+WaveC            ; more to a chord
        cmp #W_CHORD*8
        bne *+4
        ldy #8
        sty Wait
        lda #7
        sta Tight
        bne CmpArcE             ; always
CmpNow  ldx RD+Style
        lda CBar                ; the last steps of a part: nothing more, or you
        and #3                  ; could not reach the start of the next one
        cmp #3
        bne CmpNowA
        lda BarTab,x
        sbc CStep               ; (carry is set)
        cmp #4
        bcc CmpNowB
        bne CmpNowA
        lda Note                ; on the last beat: if it is not at the bottom
        cmp #5
        bcs CmpNowA
CmpNowB ldy #1
        sty Wait
        jmp CmpEnd
CmpNowA                         ; may anything be due on this step?
        lda Prog
        and #4
        beq CmpNow1
        lda Partner,x
        tax
CmpNow1 lda CStep
        and #7
        tay
        lda CStep
        cmp #8
        lda MaskLo,x
        bcc CmpNow2
        lda MaskHi,x
CmpNow2 ldx RD+WaveC
        cpx #W_THREES*8
        bne CmpNow4
        lda CBar                ; accents in threes: every second step, and a
        lsr                     ; rest at the end of every other bar
        lda #$55
        bcc CmpNow4
        ldx CStep
        cpx #8
        bcc CmpNow4
        lda #$15
CmpNow4 and MaskBit,y
        bne CmpNow3
        inc Wait                ; the next one, then
        jmp CmpEnd
CmpNow3 lda Event2
        ldx #0
        stx Event2
        cmp #0
        beq NoEv2
        jmp DoEvent
NoEv2
NewCell jsr RandBar             ; pick a rhythm cell from the wave's 8
        and #7
        ora RD+WaveC
        tax
        lda CellPick,x
        ldx CBar                ; the bar that leads to the chorus is plain,
        cpx #3                  ; and so is the last one before the end
        beq CellOne
        bcs CellCho
        bit RD+WaveN            ; just the beat: two blocks in the first bar,
        bpl CellVer             ; four in the second
        cpx #1
        beq CellOne
        bcs CellVer
        lda #C_HALF
        bne CellSet
CellVer
        cmp #C_RUN3             ; a verse has fewer notes
        beq CellRun
        cmp #C_RUN4
        bne CellSet
CellRun lda #C_RUN2
        bne CellSet
CellCho ldx Sects
        bne CellSet
        ldx CBar
        cpx #7
        bne CellSet
CellOne lda #C_ONE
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
        and #15
        beq CmpEndJ             ; a rest
        cmp #K_DIAG
        bcc EvOk
        cmp #K_SPLIT
        bne EvDiagQ
        ldx Sects               ; no time left for its parts?
        bne EvOk
        ldx CBar
        cpx #6
        bcc EvOk
        bcs EvPlain
EvDiagQ cmp #K_FLY
        bcs EvOk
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
CmpEndJ jmp CmpEnd
EvLaunch
        cmp #K_DIAG
        beq EvDiagJ
        cmp #K_ARC
        bne *+5
EvDiagJ jmp EvDiag
        cmp #K_CHO
        bne EvNoCho
        txa
        sta WR+MidQ
        jmp EvDone
EvNoCho cmp #K_FORM
        bne EvNoFrm
        txa
        ora #$40
        sta WR+MidQ
        jmp EvDone
EvNoFrm ldy Wait
        cmp #K_SPLIT
        bne EvBar
        cpy #12                 ; 8 steps: 2 parts, 12 steps: 3 parts
        bne EvSpl2
        lda #K_SPLIT|$80
        ldy #20                 ; the next ball comes after the last part
        bne EvSplW
EvSpl2  ldy #16
EvSplW  sty Wait
        bne EvOne
EvBar   cmp #K_BAR
        bne EvBar0
        cpy #8                  ; one with enough time may bend: it goes on in
        bcc EvBar0              ; the row above or below after 3 steps
        lda RD+Two              ; not with two scores or two colours
        bmi EvBar0
        lda RD+ColL
        bne EvBar0
        txa
        clc
        adc RD+ScOfs
        tay
        lda Rnd+1               ; up or down, where the pitch can slide
        bmi EvBarU
        lda ChordTab-1,y
        and #$10
        beq EvBarU
        txa
        tay
        dey
        bpl EvBarD              ; always
EvBarU  lda ChordTab,y
        and #$10
        beq EvBar00
        txa
        tay
        iny
EvBarD        cpy Shp                 ; not into the other part of a split keyboard
        bcc EvBar00
        cpy Shp+1
        bcs EvBar00
        tya                     ; free, and in the chord (Temp2, see Roomy)?
        tax
        jsr MidMem
        beq EvBar00
        txa
        tay
        ldx Note
        lda Wait                ; with 12 steps the second part is longer
        and #4                  ; (8 or 12)
        beq *+4
        lda #$30
        ora #K_BAR
        sta Kind,y
        lda #LEAD+3
        sta Dist,y
        sty Note
        lda #K_BAR
        jmp EvOne
EvBar00 ldx Note
        ldy Wait
EvBar0  lda Temp4
        cmp #K_BAR              ; long note: 4 steps make a short one, 8 one
        bne EvOne               ; of the middle two, 12 the longest
        cpy #8
        beq EvBar8
        bcc EvBar4
        lda #K_BAR|$30
        bne EvOne
EvBar4  lda #K_BAR|$10
        bne EvOne
EvBar8  lda Rnd
        and #$20
        ora #K_BAR
EvOne   cmp #1
        bne EvOne2
        ldy CBar                ; an accent?
        cpy #4
        bcc EvOne2
        ldy RD+WaveC
        cpy #W_THREES*8
        bne EvOne2
        ldy CStep
        beq EvOneA
        cpy #6
        beq EvOneA
        cpy #12
        bne EvOne2
EvOneA  lda #WIDE|1
EvOne2  sta Kind,x
        lda #LEAD
        sta Dist,x
        lda Rnd
        jsr Own
        jmp EvDone
EvDiag  lda #LEAD
        sta DiagD
        lda Rnd+1
        and #$80
        ora Note
        sta DiagRow
        lda #0
        sta ArcMode
        sta ArcN
        sta WR+DiagS
        lda Temp4
        cmp #K_ARC
        bne EvSet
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
        asl
        asl
        sta ArcQ                ; steps to keep in mind, see CmpArc
        lda #$41
        sta Event2
        lda Note
        sta ArcRow
        lda #4
        sta Wait
        bne EvDone
; Diagonal blocks mostly come in sets of 2, or with one player also of 3, one
; behind the other: they all hit the paddle at the same place.
EvSet   lda Rnd
        and #3
        tay
        lda SetTab,y
        beq EvDone
        cmp #2
        bcc EvSet2
        lda RD+Two
        cmp #1
        lda #1
        bcs EvSet2
        ldy Level
        cpy #3
        adc #0                  ; 3 of them from level 4 on
EvSet2  ldy RD+Two              ; two players: only where there is room for one
        beq EvSet3              ; that leaves next to one that comes
        ldy Note
        cpy #2
        bcc EvDone
        cpy #ROWS-2
        bcs EvDone
EvSet3  sta WR+DiagS
EvDone  ldx Temp4
        lda TightTab,x          ; how far may the next ball be?
        beq EvTigh0
        cpx #K_BAR              ; after a long note and a rest: anywhere, so
        bne EvTight             ; that the tune can leave the low part
        ldy Wait
        cpy #8
        bcc EvTight
        lda #7
        bne EvTight
EvTigh0
        ldx Wait
        lda #3                  ; after 2 steps: up to 2 rows
        cpx #2
        beq EvTight
        lda #7                  ; after 4: up to 3 rows
EvTight sta Tight

CmpEnd  inc CStep
        lda #16                 ; the closing bars have 16 steps
        ldx Sects
        bmi CmpLen
        ldx RD+Style
        lda BarTab,x
CmpLen  cmp CStep
        bne CmpX
        lda #0
        sta CStep
        inc CBar
        lda CBar
        and #7
        sta CBar
        and #3
        bne CmpX
        lda #1
        sta WR+WaveQ
CmpX    rts

Late    lda RD+WaveQ
        bne *+5
        jmp LateMid
        lda #0
        sta WR+WaveQ
; A song is a verse and a chorus of 4 bars each, 2 or 3 times. Each has its two
; bars, A and B, and its chord progression, which all come from the song's code.
; So the chorus comes back as it was, with the same kind of blocks. From level
; 7 on the third verse is a bridge, with a tune and a groove of its own.
        ldx #1                  ; the chorus
        lda CBar
        bne LatKey
        dex                     ; a verse
        ldy Level
        cpy #6
        bcc LatKey
        ldy Sects
        dey
        bne LatKey
        ldx #2                  ; the bridge
LatKey  stx Shp
        lda RD+SongSd
        eor KeyLo,x
        sta Rand
        lda RD+SongSd+1
        eor SongNo
        eor KeyHi,x
        sta Rand+1
        ora Rand
        bne *+4
        dec Rand
        jsr RandMain
        sta SeedA
        eor SongNo
        sta SeedB+1
        jsr RandMain
        sta SeedA+1
        eor SeedB+1
        sta SeedB
        eor Rand
        and #3
        ldx Shp
        cpx #2
        bne *+8
        ldy RD+ScOfs            ; a bridge: the related groove, and maybe a
        ora SplT+5,y            ; darker home note
        sta Prog
        lda SeedA
        ora #1
        sta SeedA
        lda SeedB
        ora #1
        sta SeedB
        jsr NewWave
        ldy #7
        ldx Shp
        dex
        beq LatBeg
        bit RD+WaveN
        bvc LateWav
        ldx RD+ScOfs            ; upside down: as far from the top as the first
        ldy SplT+4,x            ; verse was from the bottom
LatBeg  ldx ArcQ                ; the chorus starts on the first beat, and
        bne LateWav             ; always from the same row
        stx Event2
        sty Note
        ldy #3                  ; (near that row)
        sty Tight
        ldy Wait
        cpy #5
        bcs LateWav
        ldy #1
        sty Wait
LateWav cmp #W_CHORD*8          ; chords: a rest first, and the paddle grows
        bne LateMid             ; at once, so you see them coming
        lda Wait
        clc
        adc #8
        sta Wait
        lda #8+LEAD+4
        sta WR+WideT
LateMid ldx RD+MidQ
        bmi LateX
        txa
        and #15
        tax
        cmp RD+MidQ
        bne LateFrm
        jsr FindMid
LateOne sta Kind,x
        lda #LEAD
        sta Dist,x
        lda #NONE
        sta WR+MidQ
LateX   rts

; --- formation: four blocks two steps apart in four rows next to each
;     other, in one of 8 orders. Looks for free rows near the composed
;     note. Without any, it is a single block. ------------------------
LateFrm stx Temp
        lda #NONE
        sta WR+MidQ
        lda Rnd
        and #7
        asl
        asl
        sta Temp2
        ldy #0
FrmTry  sty Temp3
        lda Temp
        clc
        adc Offs,y
        sta Temp4               ; lowest row
        ldx RD+ScOfs            ; all in the same part of a split keyboard
        lda SplT,x
        beq FrmSpl
        sec
        sbc Temp4
        beq FrmSpl
        cmp #4
        bcc FrmNoJ
FrmSpl  ldy Temp2
FrmChk  lda Temp4
        clc
        adc Forms,y
        cmp #ROWS
        bcs FrmNo
        tax
        lda Kind,x
        bne FrmNo
        iny
        tya
        and #3
        bne FrmChk
        ldy Temp2
        lda INTIM               ; enough time to place them?
        cmp #10
        bcc FrmOne
FrmPut  lda Temp4
        clc
        adc Forms,y
        tax
        lda #K_FORM
        sta Kind,x
        tya
        and #3
        asl
        adc #LEAD               ; carry is clear
        sta Dist,x
        sty Temp3
        tya                     ; two colours: they take turns
        eor Rnd
        lsr
        ror
        ror
        jsr Own
        ldy Temp3
        iny
        tya
        and #3
        bne FrmPut
        stx Note
        lda #LEAD
        sta FormG
        rts
FrmNoJ
FrmNo   ldy Temp3
        iny
        lda INTIM               ; no time to look any further?
        cmp #13
        bcc FrmOne
        cpy #7
        bcc FrmTry
FrmOne
        ldx Temp
        lda #1
        sta Kind,x
        lda Rnd
        jsr Own
        lda Kind,x
        jmp LateOne
Forms   .byte 0,1,2,3, 3,2,1,0, 0,2,1,3, 3,1,2,0
        .byte 1,0,2,3, 2,3,1,0, 1,3,2,0, 2,0,1,3

; --- chord: 2 to 4 long notes that are in the chord of this bar, near the
;     composed note and at most 6 rows apart. Sometimes the inner ones are
;     shorter: they join in a step later and leave earlier. Without any,
;     it is a single long note. Gives row X and its kind A. -------------
FindMid cpx #7                  ; the lowest row, so start well down
        bcc MidLow
        txa
        sbc #4
        tax
MidLow  stx Temp
        lda Rnd+1
        eor Rnd
        sta Shp                 ; what kind of chord
        lda Prog
        ldx CBar
        jsr Chord3
        lda ChordBit,y
        ldx Sects
        bpl MidBit1
        lda #1                  ; at the end of a song C, from row 1
        sta Temp
        ldx #1                  ; three notes
        stx Shp
MidBit1
        ldx RD+VFull            ; another long one on the screen?
        bpl MidBit2
MidFew  ora #$80
MidBit2 sta Temp2
        ldy #0
MidLp   sty Temp3
        lda Temp
        clc
        adc Offs,y
        cmp #ROWS-1
        bcs MidNo
        tax
        jsr MidMem
        beq MidNo
        stx Note                ; look for others above it
        lda Shp
        and #3
        tay
        lda RD+Two
        sta Temp4
        lda MidNum,y
        bit Temp2               ; (bit 7: a crowded screen)
        bpl MidMany             ; then three are enough, and two for two
        lda #2                  ; players, each on their own
        bit Temp4
        bpl MidMany
        lda #1
MidMany sta Shp+1               ; how many
        lda #0
        sta WR+ShNew
        ldy #0
MidUp   inx
        iny
        cpx #ROWS
        bcs MidEnd
        cpy #7
        bcs MidEnd
        sty Temp4
        jsr MidMem
        beq MidUpNo
        ldy Temp4
        lda RD+ShNew
        ora MidBits,y
        sta WR+ShNew
        dec Shp+1
        beq MidEnd
MidUpNo ldy Temp4
        lda INTIM               ; (time to look any further?)
        cmp #12
        bcs MidUp
        cmp #5
        bcc MidEnd
        bit RD+Two              ; (two scores: there is more to do after this)
        bpl MidUp
        bmi MidEnd
MidNo   lda INTIM               ; no time to look any further?
        cmp #13
        bcc MidNone
        cmp #60
        bcs MidNone
        ldy Temp3
        iny
        cpy #7                  ; (0 to 3 rows away)
        bcc MidLp
MidNone ldx RD+MidQ             ; none: the row that was asked for
        stx Note
        lda RD+Two              ; two on their own, and other long notes are on
        and RD+VFull            ; the screen: a short one
        bpl MidOne
        lda Sects
        bmi MidOne              ; (but not at the end of the song)
        lda #1
        rts
MidOne  bit RD+VFull            ; just one long note: the paddle needs not be
        bmi MidOne1             ; wide, unless another chord is on its way
        lda #0
        sta WR+WideT
MidOne1 lda #K_BAR
        rts
MidEnd  lda RD+ShNew            ; two notes: at most 3 rows apart, three: 5
        beq MidNo
        cmp #$10
        bcc MidEnd1
        sec
        sbc #1
        and RD+ShNew
        beq MidNo
        sta Temp4
        lda RD+ShNew
        cmp #$40
        bcc MidEnd1
        lda Temp4
        sec
        sbc #1
        and Temp4
        beq MidNo
MidEnd1
        lda #LEAD+6
        sta WR+WideT
        lda Shp                 ; 3 or 4 steps long
        and #$20
        sta Temp4
        bit Temp2
        bmi MidPut
        lda Shp
        and #$08
        bne MidPut              ; half of them with latecomers
        lda RD+ShNew
        ora #1
        sta WR+ShNew
        lda #$20
        sta Temp4
        lda Wait                ; and time to admire it
        cmp #9
        bcs MidPut
        adc #8
        sta Wait
MidPut  ldx Note                ; from the highest note down
        lda RD+ShNew
        sta Temp3               ; bit 0 = inner notes are late
        lsr
        sta Temp2
        ldy #0                  ; 0 = the next one is the last
MidPtLp inx
        lsr Temp2
        bcc MidPtNo
        lda Temp2
        bne MidInn
MidOut  lda Temp4               ; the top one
        ora #K_CHO
        sta Kind,x
        lda #LEAD
        bne MidDst
MidInn  lda Temp3
        lsr
        bcc MidOut
        lda #K_CHO|$10
        sta Kind,x
        lda #LEAD+1
MidDst  sta Dist,x
MidPtNo lda Temp2
        bne MidPtLp
        ldx Note
        lda Temp4
        ora #K_BAR|CHORD
        rts
; is row X free and in chord Temp2? Not 0: yes
MidMem  lda Kind,x
        bne MidMem0
        txa
        clc
        adc RD+ScOfs
        tay
        lda ChordTab,y
        and Temp2
        rts
MidMem0 lda #0
        rts
MidBits .byte 1,2,4,8,16,32,64

; --- choose the next row: a small step, then the nearest chord note
;     in a row that has no ball in it ----------------------------------
NextNote
; Few notes: only four rows, just above where the keyboard is split, or in the middle
        ldy RD+WaveC
        cpy #W_FEW*8
        bne NxtAll
        ldy RD+ScOfs
        lda SplT,y
        bne *+4
        lda #4
        sta Shp
        clc
        adc #4
        sta Shp+1
        sbc #0                  ; (carry is clear: the top one of them)
        cmp Note
        bcs *+4
        sta Note
        jmp HandNot
NxtAll
        lda #0                  ; the rows to choose from: Shp to Shp+1 - 1
        sta Shp
        lda #ROWS
        sta Shp+1
        ldy RD+ScOfs
        lda SplT,y
        bne *+5
        jmp HandNot             ; not split
        sta Temp
        lda Tight
        cmp #7                  ; no time to change to the other part?
        bne HandSta
        lda CStep
        cmp #8
        lda SplT+1,y
        bcc HandMsk
        ldx RD+Style            ; bars of 12 steps have only one bass note
        lda BarTab,x
        cmp #13
        lda SplT+3,y
        beq HandHi
        lda #0
        bcc HandMsk
HandHi  lda SplT+2,y
HandMsk sta Temp2
        lda CStep
        and #7
        tax
        lda Temp2
        and MaskBit,x
        bne *+5
        jmp HandR
        lda Temp                ; the low part
        sta Shp+1
        lda SplT+3,y
        beq HandL2
        lda Temp4               ; bass: single notes, with time to ring, the
        cmp #5                  ; lowest one of the chord or one a bit higher
        bcs HandL1
        lda #1
        sta Temp4
        lda #0
        sta Event2
        lda Wait
        cmp #4
        bcs HandL1
        lda #4
        sta Wait
HandL1  lda #4                  ; (not too far from a high one)
        ldx Note
        cpx #7
        bcs HandL3
        lda CStep
        lsr
        lsr
        and #2
HandL3  jmp NoteOk
HandL2  lda Note
        cmp Shp+1
        bcc HandGo
        lda Rnd+1               ; coming down: near the top there
        lsr
        lda Shp+1
        sbc #1
        jmp NoteOk
HandSta lda Note
        cmp Temp
        bcs HandR
        lda Temp
        sta Shp+1
        bcc HandNot             ; always
HandR   lda Temp
        sta Shp
        lda Note
        cmp Shp
        bcs HandGo
        lda Rnd+1               ; coming up: near the bottom there
        lsr
        lda Shp
        adc #0
        jmp NoteOk
HandNot lda Note
HandGo  sta FreeRow
        jsr RandBar
        and Tight               ; 1, 3 or 7
        bit RD+WaveN
        bvc *+4                 ; upside down: up becomes down
        eor #1
        tax
        lda FreeRow
        clc
        adc Steps,x
        bmi NoteLow
        cmp Shp
        bcs NotLow
NoteLow sta Temp                ; too low or too high: turn round
        lda Shp
        asl
        sec
        sbc Temp
NotLow  cmp Shp+1
        bcc NoteOk
        sta Temp
        lda Shp+1
        asl
        sec
        sbc #2
        sbc Temp
        bmi NoteFix
        cmp Shp
        bcs NoteOk
NoteFix lda Shp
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
        bmi NoRoom
        cmp Shp+1
        bcs NoRoom
        cmp Shp
        bcc NoRoom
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
        jsr Chord3
        lda ChordBit,y
        sta Temp2
        ldy #NONE
        sty FreeRow
        iny
Near    sty Temp3
        lda Temp                ; up to two rows away, chord notes only
        clc
        adc Offs,y
        bmi NearNo
        cmp Shp+1
        bcs NearNo
        cmp Shp
        bcc NearNo
        tax
        lda Kind,x
        bne NearNo
        txa
        clc
        adc RD+ScOfs
        tay
        lda ChordTab,y
        and Temp2
        bne Found
        bit FreeRow             ; free, but not in the chord: keep it in mind
        bpl NearNo
        stx FreeRow
NearNo  ldy Temp3
        iny
        cpy #5
        bcc Near
        ldx FreeRow
        bpl Found
        ldx RD+WaveC            ; few notes: a rest
        cpx #W_FEW*8
        beq NoRoom
        bne Far                 ; look further away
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

Chord3  CHORD_SUB 3

; --- pick the wave for part Shp of the song: from the level's list, or by the
;     song's code. WaveN = 0: the first verse. A = the wave * 8 ----------
NewWave ldx Shp
        lda RD+WaveN
        and #$BF                ; not mirrored
        ldy WavePl,x
        bne WaveSto             ; the chorus: 1, the bridge: 3
        tax
        and #2
        beq WaveFst             ; the first verse: 0
        txa
        and #$10
        beq WaveTwo             ; the other ones: 2
        txa                     ; or the same as the first, upside down
        ora #$40
        tax
WaveFst txa
        ora #2
        sta WR+WaveN
        and #$20
        beq WaveIdx
        lda #W_FEW
        bne WaveSe3             ; always
WaveTwo ldy #2
        txa
WaveSto sta WR+WaveN
WaveIdx tya
WaveNth sta Shp+1
        lda Level
        cmp #LISTED
        bcc WaveLst
        lda Rand                ; (not the same for every verse)
        eor Shp+1
        sta Rand
        jsr RandMain
        ldx Shp
        dex
        bne WaveVer
        and #3                  ; the chorus: one with many notes
        tax
        lda WaveCho,x
        bne WaveSet             ; always
WaveVer and #15
        cmp #WAVES-2
        bcc WaveAny
        sbc #WAVES-2
WaveAny clc
        adc #2
        bcc WaveSet             ; always
WaveLst asl
        asl
        adc Shp+1
        tax
        lda WaveTab,x
WaveSet bit RD+DrumL            ; drums: no long notes, no chords
        bvc WaveSe1
        lda #W_ONES             ; (bank 7 makes the blocks, see Drm)
WaveSe1 ldx RD+ColL
        beq WaveSe2
        tax                     ; two colours: only single blocks
        lda WaveCol,x
; Accents in threes in the chorus (XStart, bank 4): a steady run of notes two steps
; apart, and the ones on step 0, 6 and 12 are loud and wide
WaveSe2 ldx Shp
        dex
        bne WaveSe3
        tay
        lda RD+WaveN
        and #8
        beq *+4
        ldy #W_THREES
        tya
WaveSe3 asl
        asl
        asl
        sta WR+WaveC
        rts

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
; Tables for bank 3
; ======================================================================
; steps up and down the scale; the first two are for tight spots
Steps   .byte 1,-1,2,-2,1,-1,3,-3
Offs    .byte 0,1,-1,2,-2,3,-3,4,-4,5,-5,6,-6,7,-7,8,-8,9,-9,10,-10
OFFS    = *-Offs

TightTab .byte 0,0,1,0,1,    3,  0, 0,  0,  0,   0,   0,    0,    0,   0,    0
ArcTo3  ARC_TO
; Which chords each row belongs to: 1, 2, 4, 8 for chord 0, 1, 2, 3
; (+16: a note can slide from this row to the next one up)
ChordTab
        .byte 22,7,8,19,9,23,24,19,25,22,7
        .byte 21,7,0,27,26,21,24,23,16,27,5
        .byte 23,4,25,22,24,23,19,20,25,22,7
        .byte 22,24,7,19,9,23,24,19,25,24,7
        .byte 22,23,24,5,9,7,24,21,25,24,7
        .byte 26,21,19,20,27,5,19,20,27,26,5
        .byte 19,25,6,19,25,23,24,19,28,22,7
        .byte 20,11,10,21,3,21,4,27,26,21,3
        .byte 23,4,25,22,24,23,24,19,20,25,6
        .byte 21,24,7,27,10,5,24,23,20,27,10
        .byte 22,23,24,19,6,23,24,19,25,22,7
        .byte 20,21,7,27,10,5,24,23,27,26,5
        .byte 20,9,8,23,3,23,19,20,25,22,7
        .byte 22,23,24,3,24,23,24,19,25,24,7
        .byte 24,23,24,21,25,7,24,21,18,25,8
        .byte 21,3,4,27,10,5,19,20,27,26,5
        .byte 3,9,22,7,25,23,24,19,28,22,7
        .byte 26,21,4,27,26,21,19,20,27,21,3
        .byte 19,20,25,22,24,23,24,4,23,19,9
        .byte 26,21,23,20,27,5,24,23,20,27,10
        .byte 1,9,5,10,10,2,12,5,12,6,1      ; the drums, see Chord3

; The chord progressions, see CHORD_SUB. Number 11 has to be 44 bytes after the
; first: it is in SplT
Progs3   .byte 0,1,2,3           ; in C: C  Am F  G
        .byte 1,2,0,3           ;       Am F  C  G
        .byte 0,3,1,2           ;       C  G  Am F
        .byte 2,3,1,0           ;       F  G  Am C
; Is the keyboard split? For each one, as in ChordTab: the first row of the high
; part, or 0; the steps of a bar where the low part plays (as in MaskLo); 1: it
; plays bass notes, 0: a tune of its own; a bridge: 4, or $0F: with a darker home
; note, that of chord 1 (A minor in C major). The minor scales are dark as they are
SplT
        .byte 5,$01,$01,1,10,$0F
KeyLo   .byte 0,$E7,$3E,0,0
        .byte 0,$00,$00,0,5,4
WavePl  .byte 0,1,3,0,0
        .byte 0,$00,$00,0,5,4
        if * != Progs3+44
        err
        endif
        .byte 1,2,1,3,0         ;       Am F  Am G
        .byte 5,$01,$01,1,10,$0F
WaveCho .byte W_RUNS,W_FORM,W_DIAG,W_FAST,0
        .byte 5,$01,$01,1,10,4
KeyHi   .byte 0,$39,$71,0,0
        .byte 0,$00,$00,0,5,4
MidNum  .byte 1,2,3,2,0
        .byte 0,$00,$00,0,5,$0F
ChordBit .byte 1,2,4,8,0
        .byte 5,$00,$3F,0,10,4
SetTab  .byte 1,2,0,2,0
        .byte 0,$00,$00,0,5,$0F
OutKind .byte K_BAR|$30,1,4,0,0
        .byte 5,$01,$01,1,10,4,0,0,0,0,0
        .byte 0,$00,$00,0,5,$0F,0,0,0,0,0
        .byte 5,$00,$3F,0,10,4,0,0,0,0,0
        .byte 5,$00,$3F,0,10,4,0,0,0,0,0
        .byte 0,$00,$00,0,5,$0F,0,0,0,0,0
        .byte 0,$00,$00,0,5,4,0,0,0,0,0
        .byte 5,$01,$01,1,10,4,0,0,0,0,0
        .byte 4,$01,$01,1,10,$0F,0,0,0,0,0
        .byte 0,$00,$00,0,5,4,0,0,0,0,0
        .byte 8,$3F,$F0,0,10,$0F,0,0,0,0,0
        .byte 0,$00,$00,0,5,4,0,0,0,0,0
        .byte 0,0,0,0,0,4,0,0,0,0,0

; The groove decides on which steps of a bar a block may be due, and how long
; the bar is. The tables are in the order of those in bank 6
MaskLo  .byte $FF,$49,$51,$55,$59,$49,$69,$55,$49,$49 
MaskHi  .byte $FF,$49,$51,$05,$59,$24,$0A,$55,$0A,$49 
MaskBit .byte 1,2,4,8,16,32,64,128
BarTab  .byte 16,16,16,12,16,16,12,16,12,16 
Partner .byte 2,5,7,3,9,1,8,2,6,4 

; Rhythm cells of 4 steps, or 8 and 12. Each event is (steps << 4) | kind.
; A long note is followed by a rest, so that you have time to move on.
C_ONE   = 0             ; quarter note
C_TWO   = 1             ; two eighths
C_RUN2  = 2             ; two sixteenths and an eighth
C_RUN3  = 3
C_RUN4  = 4
C_BAR   = 5
C_DIAG  = 6
C_OFF   = 7             ; off the beat
C_ARC   = 8             ; comes back once
C_ARC2  = 9             ; comes back twice
C_HALF  = 10
C_FAST  = 11
C_FAST2 = 12
C_DIVE  = 13
C_DIVE2 = 14
C_MARCH = 15
C_MARCH2  = 16
C_CHORD = 17
C_FORM  = 18            ; 4 blocks, 2 steps apart
C_FORM2 = 19            ; and a rest
C_SPL2  = 20            ; the 2 or 3 parts come back, see EvSpl2
C_SPL3  = 21
C_BARS  = 22            ; a short one and a quarter note
C_BARL  = 23            ; the longest
C_CHOR2 = 24            ; the same as C_CHORD, and a longer rest
Cell1   .byte $41,$21,$22,$43,$44,$85,$46,$20,$87,$C7,$81
        .byte $49,$29,$4A,$2A,$4B,$2B,$8C,$8D,$CD,$8E,$CE
        .byte $45,$C5,$CC
Cell2   .byte $00,$21,$21,$00,$00,$00,$00,$21,$00,$00,$00
        .byte $00,$29,$00,$2A,$00,$2B,$00,$00,$00,$00,$00
        .byte $41,$00,$40

; The waves: each draws its cells from 8 choices.
CellPick
        .byte C_HALF,C_ONE,C_HALF,C_ONE,C_HALF,C_ONE,C_HALF,C_ONE
        .byte C_ONE,C_ONE,C_TWO,C_ONE,C_HALF,C_TWO,C_ONE,C_ONE
        .byte C_RUN2,C_RUN3,C_ONE,C_RUN4,C_RUN3,C_RUN2,C_ONE,C_RUN3
        .byte C_BAR,C_BARS,C_BAR,C_BARL,C_BAR,C_BARS,C_HALF,C_BARL
        .byte C_DIAG,C_DIAG,C_DIAG,C_TWO,C_DIAG,C_DIAG,C_ONE,C_DIAG
        .byte C_ARC,C_ARC2,C_ARC,C_ONE,C_ARC,C_ARC2,C_ARC,C_ONE
        .byte C_FAST,C_FAST2,C_FAST,C_FAST,C_FAST2,C_FAST,C_ONE,C_FAST
        .byte C_DIVE,C_DIVE2,C_DIVE,C_DIVE,C_DIVE2,C_DIVE,C_DIVE2,C_DIVE
        .byte C_MARCH,C_MARCH2,C_MARCH,C_MARCH,C_MARCH2,C_MARCH,C_MARCH2,C_MARCH
        .byte C_CHORD,C_CHOR2,C_CHORD,C_CHOR2,C_CHORD,C_CHOR2,C_CHORD,C_CHORD
        .byte C_FORM,C_FORM2,C_FORM,C_FORM,C_FORM2,C_FORM,C_FORM2,C_FORM
        .byte C_SPL2,C_SPL3,C_SPL2,C_SPL3,C_SPL2,C_SPL3,C_ONE,C_SPL3
        .byte C_ONE,C_TWO,C_RUN2,C_BAR,C_MARCH,C_DIAG,C_RUN3,C_SPL2
        .byte C_TWO,C_RUN3,C_DIVE,C_FAST,C_FORM,C_MARCH2,C_ARC,C_SPL3
        .byte C_TWO,C_TWO,C_TWO,C_TWO,C_TWO,C_TWO,C_TWO,C_TWO
        .byte C_RUN2,C_OFF,C_TWO,C_ONE,C_RUN2,C_OFF,C_TWO,C_RUN2
; The waves of each level: first verse, chorus, the other verse, bridge. The
; levels after these take any.
WaveTab .byte W_CALM,W_ONES,W_LONG,0
        .byte W_ONES,W_MARCH,W_LONG,0
        .byte W_LONG,W_RUNS,W_FORM,0
        .byte W_SPLIT,W_DIAG,W_MIX1,0
        .byte W_ARC,W_RUNS,W_MIX1,0
        .byte W_DIVE,W_FORM,W_SPLIT,0
        .byte W_ARC,W_DIAG,W_CHORD,W_MARCH
        .byte W_FAST,W_RUNS,W_SPLIT,W_LONG
        .byte W_ARC,W_FORM,W_LONG,W_CHORD
        .byte W_SPLIT,W_FAST,W_DIAG,W_CHORD

; what they become in a two-colour level
WaveCol .byte W_ONES,W_ONES,W_RUNS,W_RUNS,W_FAST,W_MARCH,W_FAST,W_DIVE
        .byte W_MARCH,W_FORM,W_FORM,W_DIVE,W_RUNS,W_FORM
; and in a drum level
; Closing melodies: four beats and the last note. Five different rows, as a row is
; only free again after 12 steps or more; all in the high part of a split keyboard
OutRow  .byte 9,8,7,6,5,0,0,0
        .byte 8,9,7,6,5,0,0,0
        .byte 7,8,9,6,5,0,0,0
        .byte 10,8,7,6,5,0,0,0
OutDrum .byte 6,4,1,0,3
        if REWARD
; ======================================================================
; The reward: after level 20, 50 and 99 the game plays a song by itself, about 3
; minutes long, that nobody could play. ShSet (bank 4) starts it. Then ShowOn (bank 1)
; calls, in every frame, ShFrame (bank 6: the blocks move, light and dark), ShSeq (bank
; 5: what comes in this step), ShTune (here: how it sounds) and ShowPic (bank 4: picture
; and sound). Each note starts a block in its row that moves across.
; ======================================================================
; The reward songs. The variables are those of the rows and the blocks
ShGlow  = Dist                  ; how bright each row is
ShN     = Kind                  ; which song, 0 to 2
ShBar   = Kind+1                ; 28 or 0 to 111, SHEND = the end, then a pause
ShStp   = Kind+2                ; 32 in a bar; minus = the pause before
ShFr    = Kind+3                ; frame in the step
ShFade  = Kind+4                ; 0 = as bright as can be, 15 = black
ShV     = Kind+5                ; volume * 2 of both voices
ShDc    = Kind+7                ; and how fast they fade
ShDr    = Kind+9                ; the drum, and its pitch, which goes down
ShF1    = Kind+10
ShPic   = Shp                   ; 3 * 11: the left half of the picture
ShLd    = Note                  ; the tune's note (bits 4 to 7), 0 = goes on
ShCh    = FreeRow               ; chord * 8
ShTx    = Event2                ; how to play these 4 bars, see MaskOn
ShBr    = OutI                  ; bit 7: the bridge
ShAr    = Wait                  ; the chord's note, 0 to 7, and its sound
ShAf    = CStep
ShEv    = Tight                 ; drum: 0 none, 1 bass, 2 kick, 3 snare, 4 hat, 5 high
SHEND   = 112                   ; bass, 6 tom, 7 open hat
ShTune  lda ShFr
        bne ShRts
        ldy ShStp
        bmi ShRts
        lda ShBar
        cmp #SHEND
        bcc ShPlay
        bne ShRts
        tya                     ; the end: once up through all eight notes
        lsr
        bcs ShRts
        cmp #8
        bcs ShRts
        ldx #1
        stx ShDc                ; (they ring)
        eor #7
        bne *+4
        stx ShEv                ; (and a bass note)
        ldy #30
        bne ShChord             ; always
ShRts   rts
ShPlay  tya
        and #3
        tay
        lda ShTx
        lsr
        lsr
        lsr
        lsr
        lsr
        tax
        cpx #1                  ; the tune's echo: in some parts a note of the
        bne ShTune2             ; chord answers it
        lda ShBar
        and Rand
        and #%00001100
        beq ShTune2
        ldx #7
ShTune2 jsr ShLong
        lda ShTex,x
        and ShBit,y
        beq ShDrum
        cmp #16
        and #15
        beq ShArp
        lda ShLd                ; the tune
        lsr
        lsr
        lsr
        lsr
        beq ShArp0
        tax
        lsr
        sta Temp2
        lda ShMel-1,x
        cpy #1                  ; softer the second time
        ldy #30
        bcc ShNote
        ldy #17
        bne ShNote              ; always
ShArp0  bcc ShDrum
ShArp   ldy ShArV,x             ; the chord
ShChord lda ShAr
        sta Temp2
        lda ShAf
; note A * 8, bit 2 = waveform 4, volume Y, place Temp2, 0 to 7
ShNote  lsr
        lsr
        lsr
        ldx #0                  ; silent for one frame, so that each note has a
        stx AUDV0               ; clean start (ShSound)
        sta AUDF0
        lda #12
        bcc *+4
        lda #4
        sta AUDC0
        sty ShV
        ldx Temp2               ; its place
        inx
        inx
        inx
        jsr ShBlock
ShDrum  lda ShEv                ; bits 2, 3 and 0
        and #%00001101
        lsr
        adc #0
        beq ShRts
        tax
        stx ShDr
        ldy ShDrV-1,x
        sty ShV+1
        lda ShDrD-1,x
        sta ShDc+1
        lda #0                  ; (no new pitch as loud as the old one was)
        sta AUDV1
        lda ShDrC-1,x
        sta AUDC1
        lda ShDrF-1,x
        bpl ShDrum2
        lda ShCh
        lsr
        lsr
        lsr
        cpx #5
        bcc *+4
        adc #5                  ; (carry is set: + 6)
        tay
        lda ShBass,y
ShDrum2 sta AUDF1
        sta ShF1
        lda ShDrR-1,x           ; its row
        tax
        jmp ShBlock
; the chords' bass notes
ShBass  .byte 18,23,15,16,23,24         ; and their bass, low
        .byte 23,29,19,20,17,15         ; and high (waveform 12)
ShMel   .byte 208,184,160,152,136,120,112,88,252,236,212,188,156,140,116
; when the tune plays (bits 0 to 3: step 0 to 3 of four) and when the chord does
; (bits 4 to 7, also where the tune has no new note)
ShTex   .byte $01,$05,$F1,$F0,$F5,$50,$00,$41
ShArV   .byte 16,16,18,27,20,18,16,18 ; how loud the chord is
ShBit   .byte $11,$22,$44,$88       ; (then bit 4 must be set, see ShLong)
ShDrV   .byte 20,28,25,12,17,26,14
ShDrD   .byte 1,4,5,4,1,3,1
ShDrC   .byte 1,6,8,8,12,6,8
ShDrF   .byte NONE,3,7,0,NONE,8,1
ShDrR   .byte 2,0,1,1,2,0,1
        endif
        echo "Bank 3 left:", STUBS3-*
        BANK_ENDS 3
; ======================================================================
; BANK 4: what the game does not need in every frame. Y = what
; ======================================================================
        org $5000
        rorg $F000
        ds 256,$FF              ; the extra RAM sits here

Extras  cpy #14                 ; (first: two scores have little time)
        beq XTouch
        if RATE = 0
        bcc *+5
        jmp XShld
        else
        bcc *+7
        cpy #16
        jmp XDrums
        endif
        dey
        bpl *+5
        jmp XSplit
        bne ExtNo1
        jmp XInit
ExtNo1
        dey
        bne *+5
        jmp XStart
        dey
        bne *+5
        jmp XArp
        dey
        bne *+5
        jmp XHit
        dey
        bne *+5
        jmp XCho
        dey
        bne *+5
        jmp XNote
        dey
        bne *+5
        jmp ClearX
        dey
        bne *+5
        jmp XNxt
        dey
        bne *+5
        jmp XArc
        dey
        bne *+5
        jmp XOver
        dey
        bne *+5
        jmp XNew
        dey
        bne *+5
        jmp XTitle
        dey
        bne *+5
        jmp XFinal
; A 45 degree or arc ball: does the paddle (Temp, Temp2: see Touch) touch it where
; it is now? Its row counts only in the first two frames; after that every touch
; that shows, and no other, until it has passed the paddle. Carry: yes. Keeps X
; With two players both have the reach of the thick paddle
XTouch  lda Phase
        cmp #2
        bcs XTouLat
        lda RowYX,x
        sec
        sbc Temp
        clc
        adc #BLOCK_H-1
        cmp Temp2
        bcs XTouLat
        sec
        rts
XTouLat ldy #PAD_X-8+1          ; its x has to be so much
        lda RD+Two
        beq *+4
        ldy #PAD_X-8-4+1
        sty Temp4
        lda ArcMode
        beq XTouSub
        lda DiagX               ; (an arc ball is faster than the others)
        cmp Temp4
        bcc XTouNo
        bcs XTouArc             ; always
XTouSub lda #HIT_X+2            ; (the picture is a frame behind)
        sec
        sbc Sub
        cmp Temp4
        bcc XTouNo
        lda Sub
        asl
        sta Temp4               ; so many lines from its row
        lda RowYX,x
        bit DiagRow
        bmi XTouDn
        sec
        sbc Temp4
        bcc XTouUp
        cmp #BLOCK_Y
        bcs XTouCmp
XTouUp  eor #$FF                ; back from the wall
        clc
        adc #1+2*BLOCK_Y
        bne XTouCmp             ; always
XTouDn  clc
        adc Temp4
        cmp #160+BLOCK_Y+1
        bcc XTouCmp
        eor #$FF
        clc
        adc #<[1+2*[160+BLOCK_Y]]
        bcc XTouCmp             ; always
XTouArc lda DiagY
XTouCmp sec
        sbc Temp
        clc
        adc #BLOCK_H-1
        cmp Temp2
        bcs XTouNo
        sec
        rts
XTouNo  clc
        rts
        if RATE = 0
; The buttons during a song: a shield for SH_COST energy, if there is more than that.
; When the second player is a computer, the second button takes over (and SELECT
; gives it back: ShUp6, bank 6)
ShX     rts
XShld   cpy #16
        bcc *+5
        jmp XDrums
        lda Playing
        cmp #S_PLAY
        bne ShX
ShBtn   lda BBar                ; (not while it counts you in)
        bmi ShTwo
        bit RD+BtnOld
        bpl ShTwo
        lda Timer
        and #15
        bne ShTwo
        lda RD+Alive
        lsr
        bcc ShTwo
        lda #SH_LEN
        ldx #0
        jsr ShPay
ShTwo   lda RD+Two
        beq ShUp
        bit RD+BtnOld
        bvc ShUp
        lda RD+Comp
        and #2
        beq ShTwo2
        lda RD+Comp
        eor #2
        ora #SAYWHO*2/3         ; and say so
        sta WR+Comp
        rts
ShTwo2  lda BBar
        bmi ShUp
        lda RD+Alive
        and #2
        beq ShUp
        lda Timer
        cmp #$10
        bcs ShUp
        ldx #0                  ; whose energy?
        lda RD+Two
        bpl *+3
        inx
        lda #SH_LEN*16
        jsr ShPay
ShUp    rts
ShPay   tay
        lda Meter,x
        sec
        sbc #SH_COST
        beq ShUp
        bcc ShUp
        sta Meter,x
        tya
        ora Timer
        sta Timer
        rts
        endif
; send the arc ball from row X to its next row
XArc
        lda #M_BOUNCE
        sta ArcMode
        lda #ARC_STEPS
        sta DiagD
        lda ArcDir,x
        sta ArcUp
        lda RowYX,x
        sta ArcB
        lda ArcTo1,x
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
        ldx RD+TempoB
ArcMul  lda ArcDY+1
        clc
        adc ArcRise-BEAT_MIN,x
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
        adc ArcLo0-BEAT_MIN,x
        sta ArcT+1
        lda ArcT
        adc ArcHi0-BEAT_MIN,x
        sta ArcT
        dey
        bne ArcLate
ArcSX   rts

; the next block of a diagonal set is the one to wait for. Temp4: 0 = the
; first one was hit, $80 = missed, it flies on ahead
; a diagonal block was hit
XNxt    lda #0
        sec
        sbc DiagD
        tax
        lda HitBit,x
        ora RD+DiagS
        sta WR+DiagS
        rts
HitBit  .byte $10,$20,$40,$40,$40

; The long note in row X was hit. In a chord, only the notes that this
; paddle touches fly away; the others can still be caught. Temp = its top,
; Temp4 = its height
XHit    stx Temp2
        cpx RD+ChRow
        beq XHitCh
        jsr XFly
        jmp XHitEnd
XHitCh  lda Temp4
        clc
        adc #BLOCK_H-1
        sta Temp3
        lda RD+Arp              ; the other player has some of it?
        cmp Temp2
        beq XHitMor
        lda #0
        sta WR+ArpM
XHitMor ldy #0
        lda RD+ShCur            ; where its notes are; the lowest is one too
        ora #1
        sta Temp5
XHitLp  lsr Temp5
        bcc XHitNo
        lda Kind,x
        and #15
        cmp #K_CHO
        beq XHitYes
        cmp #K_BAR
        bne XHitNo
XHitYes lda Dist,x
        beq XHitIs
        cmp #1                  ; joins in a step later
        bne XHitNo
        beq XHitOff
XHitIs  lda RowYX,x
        sec
        sbc Temp
        clc
        adc #BLOCK_H-1
        cmp Temp3
        bcs XHitOff
        jsr XFly1
        lda RD+ArpM
        ora ArpBits,y
        sta WR+ArpM
        bne XHitNo
XHitOff lda Kind,x
        ora #LOOSE
        sta Kind,x
XHitNo  inx
        iny
        lda Temp5
        bne XHitLp
XHitArp lda Temp2
        sta WR+Arp
        lda RD+ArpM             ; the lowest one first
        ldy #$1F
XHitLow iny
        lsr
        bcc XHitLow
        tya
        sta WR+ArpI
XHitEnd lda #0                  ; held for as long as the block is
        sta Dec0
        ldx #0                  ; and gives two more points of energy
        lda RD+Two
        bpl XHitP1
        lda Temp2               ; (no time for that with their chords)
        cmp RD+ChRow
        beq XHitR
        lda RD+HitBy
        and #2
        beq XHitP1
        inx
XHitP1  lda PadH,x
        cmp #SHIELD
        beq XHitR
        lda Meter,x
        clc
        adc #2
        cmp #ENERGY
        bcc XHitP2
        lda #ENERGY
XHitP2  sta Meter,x
XHitR   ldx Temp2
        rts
; the paddle starts to take in long note X
XFly    lda Kind,x
        and #15
        cmp #K_FLY
        beq XFlyR
XFly1   lda Kind,x
        and #$30
        ora #K_FLY|LONGFLY
        sta Kind,x
XFlyR   rts

; The chord whose lowest note, in row X, has just reached the paddle
XCho    lda Kind,x
        and #CHORD
        bne XChoYes
        cpx RD+ChRow            ; the row of the last chord?
        bne XChoR
        lda #NONE
        sta WR+ChRow
XChoR   rts
XChoYes txa
        sta WR+ChRow
        sta Temp
        lda #0
        sta Temp2               ; the notes above it
        sta Temp3               ; 1: some are late
        ldy #1
        sty Temp4               ; those that are not
XChoLp  inx
        cpx #ROWS
        bcs XChoEnd
        lda Kind,x
        and #15
        cmp #K_CHO
        bne XChoNo
        lda Dist,x
        beq XChoOn
        cmp #1
        bne XChoNo
        sta Temp3
        bne XChoSet
XChoOn  lda ArpBits,y           ; it is there right away
        ora Temp4
        sta Temp4
XChoSet lda ArpBits,y
        ora Temp2
        sta Temp2
XChoNo  iny
        cpy #7
        bcc XChoLp
XChoEnd lda Temp2
        ora Temp3
        sta WR+ShCur
        lda Temp4
        sta WR+ChMask
        ldx Temp
        rts
; The next note of the chord that sounds. The section's random numbers and
; the shape of the chord pick the way: up, down or both, and how fast.
XArp    lda SeedA
        eor RD+ShCur
        sta Temp
        lsr
        lsr
        and #3
        tay
        lda ArpRate,y
        sta Temp2
        lda RD+ArpI
        and #7
        sta Temp3               ; note now
        tax
        lda Temp
        and #3
        tay                     ; 0 up, 1 down, 2 and 3 both
        lda RD+ArpM
        beq ArpX
        cpy #1
        bcc ArpUp
        beq ArpDn
        lda RD+ArpI
        and #8
        bne ArpBk
ArpUp   inx                     ; next one up
        cpx #7
        bcs ArpTop
        lda ArpBits,x
        and RD+ArpM
        beq ArpUp
        lda #0
        beq ArpSet
ArpTop  ldx #NONE               ; past the highest: from the lowest
        cpy #0
        beq ArpUp
        ldx Temp3               ; or turn round
ArpBk   dex
        bmi ArpLow
        lda ArpBits,x
        and RD+ArpM
        beq ArpBk
        lda #8
        bne ArpSet
ArpLow  ldx Temp3               ; past the lowest: up again
        ldy #0
        beq ArpUp
ArpDn   dex
        bpl ArpDn1
        ldx #7                  ; from the lowest to the highest
        bne ArpDn
ArpDn1  lda ArpBits,x
        and RD+ArpM
        beq ArpDn
        lda #0
ArpSet  stx Temp3
        ora Temp3
        ora Temp2
        sta WR+ArpI
ArpX    rts
ArpBits .byte 1,2,4,8,16,32,64
ArpRate .byte $10,$20,$30,$50   ; frames per note, less one

; Once a step: what is due next, and who goes for it? The target is the line
; of the middle of the block.
ExtraVB
XScan   lda #$7F
        sta Temp                ; the first: time and row
        sta Temp3               ; the second
        lda #NONE
        sta Temp2
        sta Temp4
        ldx #ROWS-1
ScnLp   lda Kind,x
        beq ScnNo
        cmp #K_FLY|LONGFLY      ; a long note that sounds: stay there. The
        bcc ScnLp1              ; loose ones have bit 7 too
        and #15
        cmp #K_FLY
        bne ScnLp1
        lda Dist,x              ; but in its last step go on to where it bends
        cmp #-2                 ; (a wrong row above or below does no harm)
        bne ScnHeld
        lda Kind+1,x
        ldy Dist+1,x
        jsr ScnBend
        beq ScnNo
        lda Kind-1,x
        ldy Dist-1,x
        jsr ScnBend
        beq ScnNo
ScnHeld lda #0
        beq ScnPos
ScnBend dey
        bne ScnBenX
        and #15
        cmp #K_BAR
ScnBenX rts
ScnLp1  lda Kind,x
        and #15
        tay
        lda ScnStep,y
        beq ScnNo
        clc
        adc Dist,x              ; 1 or less: over after this step
        bmi ScnNo
        cmp #2
        bcc ScnNo
        lda Dist,x
        bpl ScnPos
        lda #0
ScnPos  ldy RD+ColL
        beq *+5
        jmp ScnCol
        jsr ScnPut
ScnNo   dex
        bpl ScnLp
        lda RD+DiagS
        and #3
        tay
        lda DiagD
        cmp #$80
        beq ScnDiaX
ScnDia1 cmp #1                  ; the next one of a set
        bpl ScnDia2
        dey
        bmi ScnDiaX
        clc
        adc #1
        jmp ScnDia1
ScnDia2 pha
        lda DiagRow
        and #15
        tax
        pla
        jsr ScnPut
ScnDiaX lda RD+ColL
        beq ScnGo
        ldy Temp2               ; two colours: each their own. Without one,
        bpl *+4                 ; the other's
        ldy Temp4
        ldx Temp4
        bpl *+4
        ldx Temp2
        tya
        bmi ScnRtsJ
        lda RowYX,y
        clc
        adc #BLOCK_H/2
        tay                     ; (a human's shield keeps something there)
        lda RD+Comp
        lsr
        bcc *+6
        tya
        sta WR+Rob1
        lda RowYX,x
        clc
        adc #BLOCK_H/2
        jmp ScnErr
ScnRtsJ rts
ScnGo   ldx Temp2
        bpl ScnAny
        rts                     ; nothing: stay
ScnAny
        lda RowYX,x
        clc
        adc #BLOCK_H/2
        sta Temp2
        ldy Temp4
        bmi ScnBoth
        lda RD+Two
        beq ScnBoth
        bpl ScnTwo              ; shared notes: one each
        lda RD+Alive
        cmp #3
        bne ScnBoth
        lda Temp                ; else only when they come together
        cmp Temp3
        bne ScnBoth
ScnTwo  lda RowYX,y
        clc
        adc #BLOCK_H/2
        sta Temp4
        lda PadH                ; who is nearer to the first?
        lsr
        clc
        adc PadTop
        jsr ScnFar
        sta Temp3
        lda PadH2
        lsr
        clc
        adc RD+PadTop2
        jsr ScnFar
        cmp Temp3
        bcs ScnSet
        lda Temp2               ; the second player is
        ldx Temp4
        sta Temp4
        stx Temp2
ScnSet  lda Temp2
        tay                     ; (a human's shield keeps something there)
        lda RD+Comp
        lsr
        bcc *+6
        tya
        sta WR+Rob1
        lda Temp4
        jmp ScnErr
ScnBoth lda Temp2
        tay                     ; (a human's shield keeps something there)
        lda RD+Comp
        lsr
        bcc *+6
        tya
        sta WR+Rob1
        lda Temp2
; The second one lets its mind wander now and then.
ScnErr  sta Temp
        lda RD+RobE
        and #$7F
        sta WR+RobE
        beq ScnFine
        sec
        sbc #1
        sta WR+RobE
        lda Temp
        cmp #FIELD_H/2
        bcc ScnErrD
        sbc #48
        bcs ScnOut
ScnErrD adc #48
        bcc ScnOut
ScnFine lda PadTop              ; (not Frame alone: it goes round with the beat)
        adc INTIM
        adc Kind+5
        adc Rand
        eor Frame
        and #31
        bne ScnFin2
        lda #5
        ldx RD+ColL             ; nobody else can help in two colours
        beq *+4
        lda #3
        sta WR+RobE
ScnFin2 lda Temp
ScnOut  sta WR+Rob2
ScnRts  rts
; the same in a two-colour level: the first one for each player
ScnCol  sta Temp5
        ldy #0
        lda Kind,x
        and #OWN2|15
        cmp #K_BAR
        beq ScnBth
        asl
        bpl ScnC1
        ldy #2
ScnC1   lda Temp5
        cmp Temp,y
        bcs ScnCX
        sta Temp,y
        txa
        sta Temp2,y
ScnCX   jmp ScnNo
ScnBth  lda Temp5               ; the last note of the song: for both
        sta Temp
        stx Temp2
        ldy #2
        bne ScnC1
; row X is due in A steps: one of the first two?
ScnPut  cmp Temp
        bcs ScnPut2
        ldy Temp
        sty Temp3
        ldy Temp2
        sty Temp4
        sta Temp
        stx Temp2
        rts
ScnPut2 cmp Temp3
        bcs ScnPutX
        sta Temp3
        stx Temp4
ScnPutX rts
ScnFar  sec                     ; distance from line A to the first
        sbc Temp2
        bcs ScnPutX
        eor #$FF
        adc #1
        rts
ScnStep .byte 0, 1,2,3,4,    1,  0, 0,  0,  1,   1,   1,    0,    1,   1,    1
RowYX   ROW_LINES

; Title: SELECT, and the buttons that start a game. A = 1: start
XTitle
        lda SpL                 ; title: start from the top?
        bpl SplGo
        if RATE = 0
        cmp #NONE
        bne InDemo              ; nobody there: show how it is played
        endif
        jsr XInit
SplGo
        if RATE = 0
        sed                     ; the moment you press picks the songs: these
        lda Rand                ; four digits go through all 10000 numbers, in
        clc                     ; 10000 frames, see XSeed
        adc #$83
        sta Rand
        lda Rand+1
        adc #$61
        sta Rand+1
        cld
        else
        lda Temp3
        and #$C0
        beq TitNo
        lda #$80                ; XSeed makes a new batch
        sta WR+StartLv
        lda #0
        sta WR+Two
        lda #1|LISTEN
        sta WR+Comp
        bne InGo
        endif
        lda SWCHB               ; SELECT picks the level to start at
        and #2
        bne NoSel
        lda Timer
        cmp #100                ; held down: the next one after a while
        bcs NoSel
        lda #125
        sta Timer
        lda RD+StartLv
        and #$1F
        clc
        adc #1
        cmp #STARTS
        bcc SelOk
        lda #0
SelOk   sta WR+StartLv
        sta SongNo
NoSel
        if AUTOPLAY
        lda SpL                 ; let the title tune finish
        cmp #10
        bne TitNo
        if AUTOPLAY = 2
        lda #3
        sta WR+Comp
        lda #$C0
        else
        lda #1
        sta WR+Comp
        lda #0
        endif
        sta WR+Two
        jmp InGo
        endif
        lda Temp3               ; with SELECT held down: enter a song's code
        beq TitNo
        lda SWCHB
        and #2
        bne TitGame
        jmp XEnter
TitGame lda Temp3               ; the button that was pressed tells the number
        beq TitNo            ; of players
        and #$40
        beq InOne
        sta Temp3
        lda SWCHB               ; switch on colour: each on their own, on
        and #8                  ; black and white: together
        beq InBoth
        lda #$80
InBoth  ora Temp3
        jmp InOne
TitNo   lda #0
        rts
InDemo  ldx #$83                ; two players, a score each, and one player
        lda RD+Two              ; take turns
        eor #$C0
        and #$C0
        bmi *+6
        ldx #$81
        lda #0
        sta WR+Two
        txa
        sta WR+Comp
        bne InGo
InOne   sta WR+Two
        cmp #1                  ; two players: the second one is a computer
        lda #0                  ; until somebody presses that button again
        rol
        rol
        beq *+4
        ora #SAYWHO
        sta WR+Comp
InGo
        if RATE = 0
        lda RD+Comp             ; XSeed makes a new code
        ora #NEWCODE
        sta WR+Comp
        endif
        if RATE
        lda Frame               ; the moment you press picks the songs
        eor PadRaw
        eor Rand+1
        sta Rand+1
        lda Frame
        ora #1
        sta Rand
        endif
        lda RD+StartLv
        if RATE = 0
        and #$1F
        sta WR+StartLv
        tax                     ; (the flags)
        bne InGoLv
        bit RD+Comp             ; a demo: levels 1, 5 and 9, the next time 2, 6
        bpl InGoLv              ; and 10, 3, 7 and 11, or 4, 8 and 12. Both for
        lda SongNo              ; two players and for one (see XNew)
        bit RD+Two
        bmi *+5
        clc
        adc #1
        and #3
InGoLv
        endif
        sta SongNo
        lda #0
.N      set 0
        repeat 6
        sta Score+.N
.N      set .N+1
        repend
        lda #1                  ; start
        rts

; The wide block splits
XSplit  lda Dist,x              ; hit a step late: -1
        clc
        adc #8
        sta Temp4
        lda #K_OUT              ; nothing may take this row yet
        ldy Kind,x
        sta Kind,x
        lda Dist,x
        clc
        adc #16
        sta Dist,x
        lda #HIT_X
        sta OutX
        sty Temp5               ; bit 7: three parts
        stx Temp
        lda SeedA               ; up or down first?
        eor BStep
        lsr
        lda #1
        bcc SplDir
        lda #-1
SplDir  sta Temp2
        lda Temp4
SplPart sta Temp3               ; one part, due in A steps, near row
        ldy #0                  ; Temp + Temp2. No jsr: the stack is full
SplTry  lda Temp
        clc
        adc Temp2
        adc Offs1,y             ; a carry only shifts the search a row
        cmp #ROWS
        bcs SplNo
        tax
        lda Kind,x
        bne SplNo
        lda #K_OUT
        sta Kind,x
        lda Temp3
        sta Dist,x
        bpl SplNxt              ; always
SplNo   iny
        cpy #7
        bcc SplTry
SplNxt  lda #0                  ; the second one on the other side
        sec
        sbc Temp2
        sta Temp2
        lda Temp3
        cmp Temp4
        bne SplEnd1
        clc
        adc #4
        bpl SplPart             ; always
SplEnd1 lda Temp5
        bmi SplRts
        ldx Temp
        lda #0
        sta Kind,x
SplRts  rts
Offs1   .byte 0,1,-1,2,-2,3,-3

; Off to the final score
XFinal  jsr ClearX
        ldx #65                 ; empty picture
SfClr   sta WR,x
        dex
        bpl SfClr
        sta SpT                 ; first letter, first row
        sta SpRow
        if RATE = 0
        bit RD+Two              ; a score each: P1 and P2 in front of them
        bpl SfNoP
        ldx #10
SfP     lda SfPTab,x
        sta WR+11,x
        dex
        bpl SfP
SfNoP
        endif
        lda #10                 ; none of the title's blocks
        sta SpL
        lda #100
        sta SpX
        sta SpBX
        lda #$80
        sta SpY
        lda #255
        sta Timer
        lda #S_FINAL
        sta Playing
; The signature: a picture of this screen tells which songs were played. The
; rainbow carries it, whatever frame it is: a 1 moves two lines on by one
; colour each. tester/signature.py reads it. Five bytes, four bits in each row
; of the picture, and a sum of them in the fifth bits: the code of the last
; song (2), its level - 1 (bit 7: two players), StartLv, and VERSION (bit 7: a
; score each).
XSign
        if RATE = 0
        lda RD+SongSd
        sta Kind
        lda RD+SongSd+1
        sta Kind+1
        lda RD+Two
        cmp #1
        lda SongNo
        bcc *+4
        ora #$80
        sta Kind+2
        lda RD+StartLv
        sta Kind+3
        lda RD+Two
        and #$80
        ora #VERSION
        sta Kind+4
        ldx #4
        lda #$5A
SignSum asl
        adc #0
        eor Kind,x
        clc
        adc #$1D
        dex
        bpl SignSum
        sta Temp
        ldx #4
        ldy #ROWS-1
SignLp  lda Kind,x
        jsr SignRow
        lda Kind,x
        lsr
        lsr
        lsr
        lsr
        jsr SignRow
        lda #0
        sta Kind,x
        dex
        bpl SignLp
        rts
SignRow and #15
        lsr Temp
        bcc *+4
        ora #16
        sta Dist,y
        dey
        cpy #5                  ; (the empty row)
        bne *+3
        dey
        rts
        else
        ldx #ROWS-1
        lda #0
SignLp  sta Dist,x
        dex
        bpl SignLp
        rts
        endif

        if RATE = 0
SfPTab  .byte $E4,$AC,$E4,$84,$8E,0,$EE,$A2,$EE,$88,$8E
        endif
XOver   jsr ClearX
        sta Sub
        sta SubH
        sta Vol1
        lda #LOST               ; the last bit of the bar goes, too
        sta Meter
        lda #S_OVER
        sta Playing
        lda #ROWS*8+7+LOSTHOLD*8
        sta Timer
        lda #ROWS*8+7+LOSTHOLD*8+BURST ; (red walls)
        sta FlashM
        lda #0
        sta SpTune              ; picks the tune of the final score
        tax
        lda RD+Comp
        bmi MisX                ; (not for the demo)
        jsr HiCheck
        lda RD+Comp             ; (nor for a computer)
        lsr
        lsr
        bcs MisX
        ldx RD+Two
        bpl MisX
        ldx #3
; is the score at X a new high score?
HiCheck lda RD+HiScore
        cmp Score,x
        lda RD+HiScore+1
        sbc Score+1,x
        lda RD+HiScore+2
        sbc Score+2,x
        bcs MisX
        lda Score,x
        sta WR+HiScore
        lda Score+1,x
        sta WR+HiScore+1
        lda Score+2,x
        sta WR+HiScore+2
        lda #1
        sta SpTune
MisX    rts


XEnter  jsr ClearX
        lda #$80                ; bank 6 does the rest
        rts

XNew
        if RATE = 0
        bit RD+Comp             ; a demo that has just finished a song?
        bpl XNew1
        lda Playing
        cmp #S_CARD
        bne XNew1
        lda Temp3               ; (no: a button, or RESET)
        bne XNew1
        lda SWCHB
        lsr
        bcc XNew1
        lda RD+Comp
        and #SOMEDONE
        beq XNewR               ; (it waits with the next level's code)
        eor RD+Comp
        sta WR+Comp
        dec SongNo              ; three songs, four levels apart
        lda SongNo
        cmp #8
        bcs XNew1
        adc #4                  ; carry is clear
        sta SongNo
XNewR   rts
XNew1
        endif
        jsr ClearX
        sta Playing             ; ClearRows leaves A = 0
        sta Level
        sta Phase
        sta Sub
        sta Vol0
        sta Vol1
        sta Drum1
        sta WR+Drum0
        sta WR+DrumL
        sta Pend
        sta FlashH
        sta FlashM
        sta Timer
        lda #44                 ; as in PadTab
        sta PadH
        sta PadH2
        lda #ENERGY
        sta Meter
        sta Meter+1
        lda #1
        sta Mult
        sta Mult+1
        lda #5                  ; no title letter half drawn
        sta SpRow
        lda #$80
        sta SpY
        lda #NONE
        sta SpL
        rts

XInit   ldx #65                 ; start: no letters
        lda #0
SpClr   sta WR,x
        dex
        bpl SpClr
        sta SpL
        sta SpT
        lda #$80
        sta SpY
        lda #5
        sta SpRow
        lda #152
        sta SpX
        lda #100
        sta SpBX
        lda Frame               ; one of four tunes
        lsr
        lsr
        and #3
        sta SpTune
        lda #$5A
        sta SpCol
        rts

ClearX
        lda #$80
        sta DiagD
        lda #NONE
        sta FlyX
        sta FlyX+1
        sta FlyX+2
        sta EchoS
        sta WR+Arp
        sta WR+LateR
        sta WR+ChRow
        sta WR+MidQ
        lda #0
        sta FormG
        sta WR+WideT
        sta WR+WaveQ
        sta WR+Pend2
        sta WR+VKind
        sta WR+DiagS
        lda #$86
        sta WR+ColR+0
        lda #$98
        sta WR+ColR+1
        lda #$A8
        sta WR+ColR+2
        lda #$B8
        sta WR+ColR+3
        lda #$C8
        sta WR+ColR+4
        lda #$D8
        sta WR+ColR+5
        lda #$1A
        sta WR+ColR+6
        lda #$2A
        sta WR+ColR+7
        lda #$3A
        sta WR+ColR+8
        lda #$4A
        sta WR+ColR+9
        lda #$5A
        sta WR+ColR+10
        ; (ROW_COLOURS; no loop: the first frame of a song is full)
        lda #0
.row    set 0
        repeat ROWS
        sta Kind+.row
.row    set .row+1
        repend
        rts
; The arc, for each tempo: movement along the tables, and height of one row
        ARC_SPEED 0
ArcRise
        .byte 73,71,68,66,64,62,60
        .byte 59,57,55,54,53,51,50
        .byte 49,48,47,46,45,44,43
        .byte 42,41,40,39,39,38
ArcTo1  ARC_TO
ArcDir  .byte 0,0,0,0,0,1,1,2,2,2,2      ; 0 high, 1 lower, 2 downwards

XStart
        lda #$44                ; the title used this memory. Any valid position
.pos    set 0                   ; (no loop: this frame is full)
        repeat ROWS
        sta WR+PosP+.pos
        sta WR+PosM+.pos
.pos    set .pos+1
        repend
        lda #80
        sta WR+P0X
        sta WR+M0X
        lda #3                  ; both players are in again
        sta WR+Alive
        lda SongNo              ; two players: every third song has two colours
        sec
StCol3  sbc #3
        bcs StCol3
        cmp #-1
        beq StColY
        lda #0
StColY  and RD+Two              ; (at least bit 6)
        sta WR+ColL
        jsr ClearX
        sta CStep
        sta CBar
        sta Event2
        sta ArcQ
        sta Misses
        sta WR+MisAt
        sta Streak
        sta Streak+1
        sta Timer               ; no shield
        sta WR+WaveN
        lda #ENERGY             ; every level starts with full energy
        sta Meter
        sta Meter+1
        lda SongNo
        lda SongNo              ; every fifth song is all drums
        sec
StDrum  sbc #5
        bcs StDrum
        ldx #0
        cmp #-1
        bne StDrumN
        lda #SCALES*ROWS
        sta WR+ScOfs
        ldx #-1                 ; level 5, 10, 15 ...: 0, 1, 2 ...
        lda SongNo
StDrumQ inx
        sbc #5                  ; (carry: see the loop)
        bcs StDrumQ
        txa
        and #3
        ora #$40
        tax
StDrumN txa
        sta WR+DrumL
; Accents in threes: in the choruses of songs with a pop, disco or house groove
; (AccSty), from level 3 on, if they do not echo (NewWave, bank 3). The first digit
; of the code decides: 0 to 4 accents, 5 to 9 echo (LenEcho)
        ora RD+ColL
        bne StAccN
        ldy SongNo
        cpy #2
        bcc StAccN
        ldx RD+Style
        lda AccSty,x
        beq StAccN
        lda RD+SongSd
        cmp #$50
        bcs StAccN
        lda #8
        sta WR+WaveN
StAccN  lda RD+DrumL
        if RATE = 0
; A slow opener: with a lively groove and an odd second digit in the code, a song
; starts with two bars of just the beat, and few blocks. Then the bass joins (Groove,
; bank 6). From level 2 on; not with two colours, and not when it is all drums
        ora RD+ColL
        bne StOpnN
        lda SongNo
        beq StOpnN
; The last digit of the code: 2, 3, 6 or 7: the first verse has few notes (NextNote,
; bank 3). 4 to 7: the second verse has the tune of the first one upside down
        lda RD+SongSd+1
        and #6
        asl
        asl
        asl                     ; 2 to $10, 4 to $20
        tax
        beq StTwo
        and #$10
        beq *+4
        lda #$20
        cpx #$20
        bcc *+4
        ora #$10
StTwo   ora RD+WaveN
        sta WR+WaveN
        lda RD+SongSd
        lsr
        bcc StOpnN
        ldx RD+Style
        lda OpnSty,x
        ora RD+WaveN
        sta WR+WaveN
StOpnN
        endif
        lda SongNo
        tax
        cmp #10
        bcc LevelOk
        ldx #9
LevelLp inx
        cmp LevFrom-10,x
        bcs LevelLp
LevelOk stx Level
        cpx #6                  ; how long: 2 or 3 sections
        lda #2
        adc #0
        sta Sects
        lda TempoTab,x
        ldy RD+Style
        sec
        adc StyTmp4,y
        sta WR+TempoB
        lsr
        lsr
        sta Tempo
        lda #7
        sta Tight
        lda #S_PLAY             ; = 1
        sta Playing
        sta Wait
        sta Mult
        sta Mult+1
        if RATE
        inc Mult                ; (the full beat comes sooner)
        endif
        lda #5
        sta Note
        lda #15-LEAD            ; the backing track runs LEAD steps behind,
        sta BStep               ; with two drum beats to count you in
        lda #$FF
        sta BBar
        sta WR+WaveQ            ; the composer picks a wave on the next frame
        ldx Tempo
        dex
        dex
        stx Phase               ; and on the one after, the first step begins
        rts

AccSty  .byte 1,0,1,0,0,0,0,1,0,0
        if RATE = 0
; pop, samba, disco, waltz, habanera, bossa, slow 12/8, house, ballad, dembow
OpnSty  .byte $80,$80,$80,0,$80,0,0,$80,0,$80
        endif
StyTmp4 .byte 0,0,0,0,1,0,1,-1,2,1 ; as StyTmp
; the levels (from 0) where step 11 of the difficulty begins, 12, 13 ...
LevFrom .byte 11,13,15,17,20,22,25,29,33,38,44,50,74,255
TempoTab .byte 45,44,43,42,41,40,39,38,37,36   ; frames per beat
        .byte 35,34,34,33,33,32,32,31,31,30,29,28,28,28
; The rest of PlayNote: how loud the note in row X is, and does it slide into
; its pitch, in Drum0? Drum0 is how far off it still is, and ArpI the pitch (as in
; ScaleF). In soft parts a note goes on from the last one, and so does the next
; part of a bending block; other long notes start low
XNote   ldy EchoS               ; an echo ends here, and nothing slides from it
        lda #NONE
        sta EchoS
        iny
        bne SlurNo
        lda Vol0                ; is the last one still there?
        cmp #8
        bcc SlurNo
        lda Kind,x
        and #15
        cmp #K_BAR
        beq SlurCk
        bit RD+GrvNow           ; other notes: only in soft parts, off the
        bpl SlurOff             ; beat, and never two in a row (bit 5)
        lda BStep
        and #3
        beq SlurOff
        ldy RD+Drum0            ; (low ones never: they would run together)
        lda LowTab,y
        bne SlurOff
        lda RD+ArpI
        and #$20
        bne SlurOff
SlurCk  lda RD+Drum0            ; in the same voice?
        eor RD+ArpI
        and #$C0
        bne SlurNo
        lda RD+ArpI             ; and not too far away
        and #$DF
        sec
        sbc RD+Drum0
        beq SlurOff             ; (the same note again: hit it anew)
        clc
        adc #8
        cmp #17
        bcs SlurNo
        sbc #8-1                ; carry is clear
        tay
        lda RD+Drum0
        ora #$20
        bne SlurSt2             ; always
SlurNo  lda Kind,x
        and #15
        cmp #K_BAR
        bne SlurOff
        lda BStep               ; and only on the first beat, in loud parts
        cmp #4
        bcs SlurOff
        bit RD+GrvNow
        bmi SlurOff
        lda RD+Drum0
        and #31
        cmp #29                 ; (no lower pitch than 31)
        bcs SlurOff
        lda #3
        bne SlurSet
SlurOff lda #0
SlurSet tay
        lda RD+Drum0
SlurSt2 sta WR+ArpI
        tya
        sta WR+Drum0
        lda BBar                ; how loud: by the place in the song
        asl
        ldy BStep
        cpy #8
        adc #0
        cmp #16
        bcc *+4
        lda #10                 ; (the end)
        tay
        lda BProg
        and #4                  ; a bridge: 1 softer
        eor #$FF
        sec
        adc LoudV,y
        ldy BStep               ; the first beat of a bar is louder
        cpy #2
        bcs *+4
        adc #4
        sta Vol0
        ldy BBar                ; a chorus with accents in threes? (NewWave)
        cpy #4
        bcc AccNo
        cpy #8
        bcs AccNo
        lda RD+WaveN
        and #8
        beq AccNo
        lda Kind,x
        and #15
        cmp #1
        bne AccNo
        ldy #60                 ; loud, and it rings
        lda Kind,x
        and #WIDE
        bne *+4
        ldy #46                 ; softer and shorter
        sty Vol0
        lsr                     ; (WIDE / 16 = 2)
        lsr
        lsr
        lsr
        tay
        bne *+4
        ldy #3
        sty Dec0                ; (low ones: see LenLow)
        ldy RD+ArpI
        lda LowTab,y
        bne LenLowJ
        jmp LenCol
LenLowJ jmp LenLow
AccNo
; How long does it sound? Dec0 is what it loses in each frame. Staccato is rare:
; the first half of one bar in eight (StacBar, by the song's code; one song in
; four has none), so that it comes back at the same place, and only in lively grooves (StacSty).
; There a note is clipped if another one is close behind it. So 1 to 4 clipped
; notes lead to one that rings.
        ldy Pend
        lda DecTab,y
        cmp #2
        bne LenSet
        lda RD+SongSd+1
        clc
        adc SongNo
        and #3
        tay
        lda BBar
        cmp StacBar,y
        beq *+5
        jmp LenEcho
        lda BStep
        cmp #8
        bcs LenSoft
        ldy RD+Style
        lda StacSty,y
        beq LenSoft
        ldy Pend                ; a set: are there more to come?
        cpy #K_DIAG
        beq LenDiag
        dey
        beq LenOne
        cpy #4
        bcc LenStac
LenOne  lda INTIM               ; is another note due in the next two steps?
        cmp #12                 ; (if there is time to look)
        bcc LenSoft
        lda DiagD
        beq LenLook
        cmp #3
        bcc LenStac
LenLook ldy #ROWS-1
LenLoop lda Kind,y
        beq LenNext
        and #15
        beq LenNext
        cmp #K_FLY
        beq LenNext
        cmp #K_OUT
        beq LenNext
        lda Dist,y
        beq LenNext
        cmp #3
        bcc LenStac
LenNext dey
        bpl LenLoop
LenSoft ldy RD+ArpI
        lda LowTab,y
        bne LenLow
        lda #2
        bit RD+GrvNow           ; soft parts ring longer, and so does
        bmi LenLong             ; voice 12
        bit RD+ArpI
        bmi LenSet
        bvc LenSet
LenLong lda #1
LenSet  sta Dec0
LenCol
        lda RD+ColR,x
        sta HitCol
        lda #6
        sta FlashH
        rts
LenLow  lda Vol0                ; a low note: see VShape, bank 0. (This is all
        eor #$FF                ; that there is time for with two scores)
        sta Dec0
        lda #0
        sta Vol0
        beq LenCol              ; always
LenDiag lda ArcMode
        bne LenSoft
        lda RD+DiagS
        and #3
        clc
        adc DiagD
        beq LenSoft
        bmi LenSoft
LenStac lda #STACC
        bne LenSet
; Is it a low pitch? As in ScaleF, bit 5 does not count
LowTab
        if REWARD
; 64 to 127 and 192 to 255 are all low: any byte but 0 will do there, so two
; parts of the reward songs' picture and sound are in them. No 0 in these!
PITCH   SET 0
        REPEAT 64
        .byte ((PITCH & $1F) >= LOWNOTE)
PITCH   SET PITCH+1
        REPEND
ShSound lda ShV,x               ; both voices fade
        lsr
        sta AUDV0,x
        lda ShV,x
        sec
        sbc ShDc,x
        bcc *+4
        sta ShV,x
        dex
        bmi ShKick
        ldy ShFr                ; a tune's note starts one frame later, after
        bne ShSound             ; the silence
ShKick  lda ShDr                ; the kick drum falls
        cmp #2
        bne ShPict
        lda ShF1
        adc #3
        sta ShF1
        sta AUDF1
ShPict  lda INTIM
        bne ShPict
        ldy #8
ShTop   sta WSYNC
        sta VBLANK              ; (A = 0)
        dey
        bne ShTop
        ldx #10
ShRow   sta WSYNC               ; two dark lines between the rows
        sty PF0                 ; (Y = 0)
        sty PF1
        sty PF2
        txa                     ; the colours roll through the rows
        asl
        jmp ShRow2
        ds LowTab+128-*,1
        ds 64,0
ShRow2  asl
        asl
        asl
        sta Temp
        lda Frame
        asl
        adc Temp
        eor ShTx                ; (each part has other colours, and each song)
        eor Rand+1
        and #$F0
        sta Temp
        lda ShGlow,x
        sec
        sbc ShFade
        beq ShHue2
        bcs ShHue
        tya
        beq ShHue2
ShHue   ora Temp
ShHue2  sta COLUPF
        ldy #14
        sta WSYNC
        lda ShPic,x
        sta PF0
        lda ShPic+11,x
        sta PF1
        lda ShPic+22,x
        sta PF2
ShLine  sta WSYNC
        dey
        bne ShLine
        dex
        bmi *+5
        jmp ShRow
        jmp ShPicX
        ds LowTab+256-*,1
        else
PITCH   SET 0
        REPEAT 256
        .byte (PITCH >= $C0) || ((PITCH < $80) && ((PITCH & $1F) >= LOWNOTE || PITCH >= $40))
PITCH   SET PITCH+1
        REPEND
        endif
StacBar .byte 2,4,6,NONE        ; third bar of the verse, first or third of the chorus
; pop, samba, disco, waltz, habanera, bossa, slow 12/8, house, ballad, dembow
StacSty .byte 1,1,1,1,1,0,0,1,0,1
; Echo: in the verses of half of the songs (first digit 5 to 9), a note with a gap after it
; comes back 3 and 6 steps later, much softer each time (EchoVol in bank
; 6). Its block hops away (ObEcho in bank 7)
LenEcho
        if RATE
        jmp LenSoft             ; (no room for it in bank 6)
        endif
        lda RD+SongSd           ; (the others may have accents: XStart)
        cmp #$50
        bcc LenEchX
        lda BBar
        cmp #4
        bcs LenEchX
        lda RD+ColL
        ora RD+DrumL
        bne LenEchX
        ldy Pend                ; single ones, and the last one of a set
        cpy #K_DIAG
        bne LenEch0
        lda ArcMode
        bne LenEchX
        lda RD+DiagS
        and #3
        clc
        adc DiagD
        beq LenEch1
        bpl LenEchX
        bmi LenEch1
LenEch0 dey
        beq LenEch1
        cpy #K_FAST-1
        bcc LenEchX
        cpy #K_SPLIT-1
        bcs LenEchX
LenEch1 txa                     ; EchLook sees next frame if it can be
        ora #ECHASK
        sta EchoS
LenEchX jmp LenSoft
; by Pend, as in Kind: 0 = held
DecTab  .byte 2, 2, 2, 2, 2,    0,  2, 2,  0,  2,   2,   2,    0,    2,   2,    2
; volume * 4 + 3 for each half of a bar: verse, chorus
LoudV   .byte 47,43,43,43,43,43,47,51
        .byte 55,55,55,55,55,55,51,47


; Y = 16: the block in row X plays its drum, 17: it is player 2's in a level with
; two colours, 18, 19: a song is over (ToCard, EndSong)
XDrums  beq XDrm
        cpy #18
        beq XCard
        bcs XEnd
        ldy RD+Style            ; on the beat it is a kick or a snare, else the
        lda BarTab4,y           ; drum of its row. On voice 1, so that the
        cmp #13                 ; melody goes on
        lda BStep
        bcs XTwo1               ; (3 steps to a beat: 0 and 6, 3 and 9)
        cmp #6
        bcc *+4
        sbc #6
        tay
        beq XTwoK
        cmp #3
        beq XTwoS
        bne XTwoR
XTwo1   and #7
        beq XTwoK
        cmp #4
        beq XTwoS
XTwoR   lda KitTab,x
        bne XTwoD               ; always
XTwoS   lda #cSnare-DrCV
        bne XTwoD
XTwoK   lda #cKick-DrCV
XTwoD   sta Drum1
        jmp LenCol
XDrm    lda BBar
        cmp #9
        bne XDrm1
        lda BStep
        cmp #4
        lda #cCrash-DrCV        ; the last note of the song
        bcc XDrm2
XDrm1   txa                     ; each set has its own drum for a row
        sta Temp
        lda RD+DrumL
        eor #$43                ; (three against four: only in the verse)
        beq XDrm3
        eor #3
        and #3
        tay
        lda KitOfs4,y
XDrm3
        clc
        adc Temp
        tay
        lda KitTab,y
XDrm2   sta WR+Drum0
        lda #0
        sta Vol0
        jmp LenCol
XCard   inc SongNo
        lda RD+Comp
        ora #SOMEDONE
        sta WR+Comp
        lda #S_CARD
        ldy #CODETIME+90
        bne XEnd1               ; always
XEnd    if REWARD
        cpy #20
        beq ShowPic
        bcs ShSet
        endif
        lda #0
        sta Note
        sta Sub
        sta SubH
        sta Pend
        lda #S_TALLY
        ldy #45
XEnd1   sta Playing
        sty Timer
        rts
BarTab4 .byte 16,16,16,12,16,16,12,16,12,16
        if REWARD
; Does this level earn a reward song (Y = 21)? Or play one anyway (22). Minus: no
ShSet   ldx SongNo
        lda #0
        cpy #22
        beq ShSet1
        cpx #REW_1-1
        beq ShSet2
        lda #1
        cpx #REW_2-1
        beq ShSet2
        lda #2
        cpx #REW_3-1
        beq ShSet2
        lda #NONE
        rts
ShSet1  dex                     ; (on the title: the level that is set, 2 to 4)
        txa
        and #3
        cmp #3
        bne ShSet2
        lda #0
ShSet2  pha
        lda #SHOW
        sta Phase
        lda #0
        ldx #32
ShClr   sta ShPic,x
        dex
        bpl ShClr
        ldx #2*ROWS-1
ShClr2  sta Dist,x
        dex
        bpl ShClr2
        stx ShFr                ; -1
        lda #15
        sta ShFade
        inc ShDc                ; 1
        ldx Frame               ; another version each time
        pla
        sta ShN
        jmp ShSetB
; A frame of a reward song. Two parts are in LowTab, where there was room
ShowPic lda INTIM
        bne ShowPic
        lda #2
        sta WSYNC
        sta VBLANK
        sta VSYNC
        sta WSYNC
        sta WSYNC
        lsr
        sta CTRLPF              ; mirrored
        lda #43
        sta WSYNC
        sta TIM64T
        ldx #0
        stx VSYNC
        inx
        jmp ShSound
ShPicX  sta WSYNC
        sty PF0
        sty PF1
        sty PF2
        lda #%10000010
        sta VBLANK
        lda #46                 ; as after every picture, see Overscan
        sta TIM64T
        inc Frame
        rts
        endif
KitOfs4 .byte 0,11,22,33
KitTab  KIT_TABLE
        echo "Bank 4 left:", STUBS4-*
        BANK_ENDS 4
        org $6000
        rorg $F000
        ds 256,$FF              ; the extra RAM sits here

; ======================================================================
; BANK 5: the field
; ======================================================================
        mac MASK_PTR            ; {1} = {2} - A
        sta Temp
        lda #<{2}
        sec
        sbc Temp
        sta {1}
        lda #>{2}
        sbc #0
        sta {1}+1
        endm

; Two players: missile 0 (8 pixels) and the ball (4) are the paddles.
; One player: the ball is the paddle, and missile 0 a third white block or a
; short note.
        mac PADDLE              ; pointers {1}Top and {1}End for a paddle: top {2},
        lda {2}                 ; height {3}. Its shield: see SPARKS {4}. Up to 73
        sta Temp                ; cycles for the first of two players
        lda #<MaskOn
        sec
        sbc Temp
        sta {1}Top
        lda #>MaskOn
        sbc #0
        sta {1}Top+1
        lda {3}
        cmp #SHIELD
        bne Real{4}
        jmp Shld{4}
Real{4} eor #$FF                ; the end is as far down as it is high. Carry is clear
        adc #FIELD_H
        adc {1}Top              ; and now it is set
        sta {1}End
        lda {1}Top+1
        adc #0
        sta {1}End+1
Done{4}
        endm
; A shield: the paddle in one frame, and in the next sparks from top to bottom,
; each time in other places. {2} = the paddle's real height
        mac SPARKS
Shld{3} lda Frame
        lsr
        bcc .paddle
        asl
        asl
        asl
        ora #<Sparks            ; (= $80)
        sta {1}Top
        sta {1}End
        lda #>Sparks
        sta {1}Top+1
        sta {1}End+1
        jmp Done{3}
.paddle lda RD+{2}
        jmp Real{3}
        endm

Field2  lda RD+Two
        sta WSYNC               ; line 1 of the top wall
        bne FldTwo
        lda RD+M0Y
        MASK_PTR K1Top,MaskOn
        lda RD+M0Y
        clc
        adc #BLOCK_H
        MASK_PTR K1End,MaskOff
        sta WSYNC
        PADDLE K2,PadTop,PadH,A
        jmp FldPads
FldTwo  PADDLE K1,PadTop,PadH,B
        sta WSYNC
        PADDLE K2,RD+PadTop2,PadH2,C
FldPads sta WSYNC
        ldx #%00100100          ; the ball 4 pixels wide, in front of the rest
        lda RD+BtnOld           ; which port
        and #1
        asl
        sta Temp4
        lda RD+P0G
        asl
        tay
        lda Pics,y
        sec
        sbc RD+P0Y
        sta KBall
        lda Pics+1,y
        sbc #0
        sta KBall+1
        lda #>ShapeTb
        sta Shp+1
        ldy #0
        sta WSYNC
        stx CTRLPF
        sty PF0                 ; one blank line between wall and field
        sty PF1
        sty PF2
        lda BlCol
        sta COLUPF              ; from here the colour of the ball
        sty VBLANK              ; the paddle inputs start to charge
        sty PadRaw
        tya
        sta WR+PadRaw2
        lda (K1Top),y
        and (K1End),y
        sta ENAM0
        lda (K2Top),y
        and (K2End),y
        sta ENABL
        ldx #ROWS
        stx Row
        lda #0
        sec
        jmp Row2

; Y = line, X = row. 16 lines per row:
;   0 set up, 1 place player 1, 2 paddles, 3 place missile 1, 4 move,
;   5-15 balls
EndTab3
Y       set ROWS-1
        repeat ROWS
        .byte Y*ROW_H+ROW_H
Y       set Y-1
        repend
Pics    dc.w MaskBal,MP_UP32+32,MP_UP21+21,MP_UP11+11,MP_SIDE,MP_DOWN11,MP_DOWN21,MP_DOWN32,MP_DOWN0,MP_DOWN8,MP_UP8+32
Row2    sta WSYNC               ; --- line 0; A = white ball
        ldx #0
        stx GRP1
        stx ENAM1
        sta GRP0
        ldx Row
        dex
        bpl Row2Ok
        lda #0
        sta GRP0
        sta ENAM0
        sta ENABL
        jmp GoFldEn
Row2Ok  stx Row
        lda RD+PosM,x
        sta HMM1
        lda RD+Ctl,x
        sta NUSIZ1
        lda RD+ColR,x
        sta COLUP1
        lda RD+ShL,x
        sta Shp
        lda INPT1               ; (no time to ask which port; one without
        ora INPT3               ; paddles always reads 0)
        bmi F2a
        sty WR+PadRaw2
F2a     lda RD+PosP,x
        sta HMP1
        and #15                 ; carry is set
        sta WSYNC               ; --- line 1
Place2P sbc #1
        bne Place2P
        sta RESP1
        sta WSYNC               ; --- line 2
        lda INPT0
        ora INPT2
        bmi F2b
        sty PadRaw
F2b     iny
        iny
        lda (K1Top),y
        and (K1End),y
        sta ENAM0
        lda (K2Top),y
        and (K2End),y
        sta ENABL
        lda (KBall),y
        sta GRP0
        lda RD+PosM,x
        and #15
        sec
        sta WSYNC               ; --- line 3
Place2M sbc #1
        bne Place2M
        sta RESM1
        sta WSYNC               ; --- line 4
        sta HMOVE
        iny
        iny
        iny
        lda (Shp),y
        sta GRP1
        lda (K1Top),y
        and (K1End),y
        sta ENAM0
        lda (K2Top),y
        and (K2End),y
        sta ENABL
        lda EndTab3,x
        sta RowEnd
        lda RD+MOn,x
        tax
        lda (KBall),y
Ball2   sta WSYNC               ; --- lines 5, 9, 13: first paddle
        stx ENAM1
        ldx Temp4               ; 0: left port, 2: right port
Ball2a  sta GRP0
        lda INPT0,x
        bmi F2c
        sty PadRaw
F2c     iny
        lda (Shp),y
        sta GRP1
        lda (K1Top),y
        and (K1End),y
        sta ENAM0
        lda (K2Top),y
        and (K2End),y
        sta ENABL
        lda (KBall),y
        sta WSYNC               ; --- lines 6, 10, 14: second paddle
        sta GRP0
        lda INPT1,x
        bmi F2d
        sty WR+PadRaw2
F2d     iny
        lda (Shp),y
        sta GRP1
        lda (K1Top),y
        and (K1End),y
        sta ENAM0
        lda (K2Top),y
        and (K2End),y
        sta ENABL
        lda (KBall),y
        sta WSYNC               ; --- lines 7, 11, 15
        sta GRP0
        lda INPT0,x
        bmi F2e
        sty PadRaw
F2e     iny
        lda (Shp),y
        sta GRP1
        lda (K1Top),y
        and (K1End),y
        sta ENAM0
        lda (K2Top),y
        and (K2End),y
        sta ENABL
        lda (KBall),y
        cpy RowEnd
        bne Ball2b
        jmp Row2
Ball2b  sta WSYNC               ; --- lines 8, 12
        sta GRP0
        lda INPT1,x
        bmi F2f
        sty WR+PadRaw2
F2f     iny
        lda (Shp),y
        sta GRP1
        lda (K1Top),y
        and (K1End),y
        sta ENAM0
        lda (K2Top),y
        and (K2End),y
        sta ENABL
        lda (KBall),y
        sta WSYNC
        jmp Ball2a
        if >Row2 != >Ball2
        echo "WARNING: the kernel's position loops cross a page"
        endif
; Masks: what (K..),y reads. Zeros, a ball, zeros, 176 ones, zeros.
Masks   ds HIDDEN,0
MaskBal ds BLOCK_H,%11000000
        ds FIELD_H,0
        if REWARD
; Only bit 1 counts here, so the other bits are for the reward songs (see ShSeq). For
; every 4 bars, at 0: the drums (bits 2 to 4), how the notes play the tune (bits 5 to 7,
; ShTex) and bit 0 (72 further on: another bit 0) which tune: verse, chorus, bridge.
; At 72: the notes of six chords, AUDF * 8, bit 2 = waveform 4. At 120: two numbers in
; each byte, bits 5 to 7 and 2 to 4: four patterns of 16 notes, and the chords
MaskOn
        .byte $A2,$A6,$26,$4A,$4A,$4F,$8F,$2A,$4A,$4F,$8F,$A2,$06,$32,$F6,$4F
        .byte $9B,$7A,$9A,$4F,$9B,$02,$22,$E6,$F3,$53,$4A,$8A,$4F,$8F,$A6,$32
        .byte $52,$76,$4F,$9B,$7A,$4E,$9B,$9B,$26,$02,$02,$DE,$7E,$3E,$5E,$4F
        .byte $8F,$2A,$4A,$4F,$9B,$A2,$06,$32,$52,$76,$9E,$5E,$4F,$9B,$7A,$9A
        .byte $CA,$0A,$76,$4F,$9B,$9A,$9B,$02,$BA,$9A,$7A,$5A,$EE,$BE,$8E,$76
        .byte $EA,$BA,$9A,$73,$5B,$EF,$8F,$76,$FA,$D2,$9A,$7A,$EE,$BE,$9E,$76
        .byte $D2,$A2,$8A,$72,$FE,$D6,$9F,$7F,$EB,$BB,$8A,$72,$5A,$D6,$8E,$76
        .byte $FA,$D2,$A2,$7A,$FE,$BE,$9E,$7E,$06,$4E,$96,$DE,$D6,$8F,$47,$4F
        .byte $0B,$2F,$52,$76,$9A,$BE,$D3,$AF,$EE,$CE,$AE,$8E,$F2,$D2,$B2,$D6
        .byte $F2,$5E,$8A,$F2,$5E,$8A,$F6,$F6,$06,$4E,$2A,$62,$82,$96,$4E,$06
        .byte $2E,$0A,$16,$2E,$02,$2E,$0E,$36,$86,$16,$02,$02,$02,$02,$02,$02
        else
MaskOn  ds FIELD_H,$FF
        endif
MaskOff ds FIELD_H+2,0
; Pictures of two blocks for player 0. Its pixels are 4 wide; the left block is
; the leftmost one. The pointer is for the left block's first line.
MP_SIDE   ds 11,%11001100
        ds 165,0
MP_UP11   ds 11,%00001100
        ds 11,%11000000
        ds 159,0
MP_DOWN11 ds 11,%11000000
        ds 11,%00001100
        ds 154,0
MP_UP21   ds 11,%00001100
        ds 10,%00000000
        ds 11,%11000000
        ds 149,0
MP_DOWN21 ds 11,%11000000
        ds 10,%00000000
        ds 11,%00001100
        ds 144,0
MP_UP32   ds 11,%00001100
        ds 21,%00000000
        ds 11,%11000000
        ds 138,0
MP_DOWN32 ds 11,%11000000
        ds 21,%00000000
        ds 11,%00001100
        ds 138,0
MP_DOWN0  ds 11,%11000000
        ds 21,%00000000
        ds 11,%11000000
        ds 138,0
MP_DOWN8  ds 11,%11000000
        ds 21,%00000000
        ds 11,%00110000
        ds 138,0
MP_UP8    ds 11,%00110000
        ds 21,%00000000
        ds 11,%11000000
        ds 133,0

; Shapes, 11 lines each. 0 to 8: that many columns, from the left. They sit
; so that a row's pointer, 5 to 165 bytes further down, is in the same page.
        if * > $FD80
        echo "WARNING: no room for the sparks"
        endif
        if REWARD
; The sheet music of a reward song: what comes in this step?
ShSeq   lda ShFr
        bne ShSeqX2
        lda ShStp
        bmi ShSeqX2
        ldx ShN
        lda ShBar
        lsr
        lsr
        clc
        adc ShBas,x
        tax
        lda MaskOn+72,x
        lsr
        ror ShBr                ; bit 7: the bridge
        lda MaskOn,x
        sta ShTx
        and #1
        bit ShBr
        bpl *+4
        ora #2
        clc
        adc ShN
        adc ShN
        adc ShN
        asl
        asl
        sta Temp
        lda ShBar
        and #3
        ora Temp
        sta Temp2               ; tune * 4 + bar
        clc
        adc #64
        jsr ShPair
        sta ShCh                ; chord * 8
        lda ShStp
        lsr
        lsr
        sta Temp
        lda Temp2
        asl
        asl
        asl
        ora Temp
        tax
        lda Sparks,x
        bcc *+5
        lda Sparks+256,x
        sta ShLd
        jmp ShSeq2
ShSeqX2 rts
ShBas   .byte <-7,14,43         ; (the first two songs start in bar 28; the end
                                ; of the first is the start of the second)
        if * > $FD80
        echo "WARNING: ShSeq is too long"
        endif
        endif
        ds $FD80-*
; The shield's sparks: 176 lines, from 16 places
Sparks                          ; (bit 1. The rest is music, see ShSeq: bits 4 to 7 a
                                ; tune, bits 0, 2 and 3 the drums)
        .byte $83,$02,$00,$A0,$02,$02,$C2,$00,$B2,$02,$00,$A2,$02,$02,$80,$00
        .byte $A1,$00,$00,$B2,$02,$02,$C2,$00,$B3,$02,$90,$00,$B9,$90,$00,$02
        .byte $E3,$00,$00,$D0,$00,$00,$A2,$02,$D1,$02,$02,$C0,$09,$00,$A0,$00
        .byte $B3,$00,$B0,$C2,$01,$B2,$02,$92,$A9,$00,$82,$02,$C3,$00,$02,$02
        .byte $B6,$00,$01,$00,$87,$02,$03,$02,$A4,$01,$03,$02,$85,$00,$98,$A0
        .byte $B4,$02,$01,$00,$77,$02,$83,$B0,$C4,$02,$03,$02,$97,$05,$CC,$DE
        .byte $C6,$03,$BA,$A9,$07,$01,$B8,$01,$94,$04,$0A,$0B,$B5,$01,$98,$0F
        .byte $A6,$03,$9A,$89,$05,$03,$6A,$03,$86,$01,$05,$A5,$0C,$0C,$07,$07
        .byte $A6,$00,$E0,$03,$02,$D0,$01,$C2,$B7,$00,$00,$D3,$02,$00,$B9,$00
        .byte $C6,$02,$A2,$01,$02,$B2,$01,$C0,$D7,$02,$00,$03,$CC,$00,$0E,$0E
        .byte $86,$00,$65,$00,$86,$00,$A5,$02,$94,$02,$67,$02,$94,$02,$B7,$02
        .byte $A7,$00,$85,$00,$A7,$02,$C7,$02,$B5,$05,$95,$05,$B5,$07,$D7,$07
        .byte $84,$81,$09,$A1,$05,$83,$0B,$C4,$01,$B4,$09,$A1,$07,$83,$0B,$03
        .byte $84,$81,$09,$A3,$07,$81,$0B,$B3,$07,$BE,$05,$9C,$0E,$B7,$0C,$05
        .byte $E4,$02,$03,$C1,$05,$00,$A1,$01,$D6,$02,$01,$B3,$07,$02,$93,$09
        .byte $F6,$02,$03,$E3,$05,$00,$A3,$03,$94,$00,$C1,$03,$D7,$05,$C5,$0C
        .byte $B0,$00,$82,$02,$70,$00,$80,$02,$A2,$00,$80,$00,$72,$02,$80,$02
        .byte $C2,$00,$A0,$02,$82,$00,$A0,$02,$92,$00,$C2,$00,$92,$02,$D2,$02
        .byte $00,$02,$02,$00,$02
        ds $FEA5-*
ShapeTb
.M      set 0
        repeat 9
        ds 11,<($FF00>>.M)
.M      set .M+1
        repend
        SPARKS K2,Rob1,A
        SPARKS K1,Rob1,B
        SPARKS K2,Rob2,C
        if REWARD
ShPair   lsr                     ; number A of those at 120, * 8
        tax
        lda MaskOn+120,x
        bcc *+5
        asl
        asl
        asl
        lsr
        lsr
        and #$38
ShSeqX  rts
ShRun   jsr ShPair              ; in half of the songs, upside down
        lsr
        lsr
        lsr
        bit Rand+1
        bpl *+4
        eor #7
        rts
        endif
        echo "Bank 5 left:", STUBS5-*
        BANK_ENDS 5
        org $7000
        rorg $F000
        ds 256,$FF

; ======================================================================
; BANK 6: the song and its groove, its speed, and the height of the paddles
; ======================================================================
Extra6  dey
        bpl *+5
        jmp Groove
        bne *+5
        jmp XSeed
        dey
        bne *+5
        if RATE
        jmp RateIn
        else
        jmp XSong
        endif
        dey
        bne *+5
        jmp XShow
        dey
        bne *+5
        jmp ShGo
        dey
        bne *+5
        jmp PadMove
        dey
        bne *+5
        jmp FliAny6
        if REWARD
        dey
        beq *+5
        jmp ShFrame
        endif
        jmp GrvPick             ; goes on with Drift

; The paddle's height: less on later levels, 4 more for each step of the
; multiplier, and enough for all three notes while chords are about.
PadMove
        if RATE = 0
        jmp ShDown
PadMov1
        endif
        ldy Phase               ; two players, each on their own: no time in
        dey                     ; the frames with the hits and the composer
        dey
        bpl ReadPd1
        lda RD+Two
        bpl ReadPd1
        ldx PadH2
        jmp PadH2X
ReadPd1 ldy Mult
        jsr PadWant
PadGoal cmp PadH                ; change it smoothly
        beq PadHOk
        bcc PadLess
        inc PadH
        inc PadH
        bne PadHOk
PadLess dec PadH
PadHOk  lda PadH
        ldy RD+Two
        bpl PadH2Ok
        ldy Mult+1              ; the second player's, in the same way
        jsr PadWant
PadGoa2 ldx PadH2
        sta Temp4
        cpx Temp4
        beq PadH2X
        bcc PadMor2
        dex
        dex
PadMor2 inx
        bne PadH2X
PadH2Ok tax
PadH2X  stx PadH2
        lda #FIELD_H            ; lowest place for its top
        sec
        sbc PadH
        sta Temp4
        lda PadH
        lsr
        sta Temp
        lda PadTop
        sta Temp3
        lda RD+Comp
        lsr
        bcc PadHum1
        lda RD+Rob1
        jsr RobCalc
        jmp PadSet1
PadHum1 lda PadRaw
        bit SWCHB               ; difficulty switch on A: turns the other way
        bvc PadDir1
        eor #$FF
        sec
        adc #FIELD_H
PadDir1 jsr PadCalc
PadSet1 sta PadTop
        lda RD+Two
        beq PadOne
        lda RD+PadTop2
        sta Temp3
        lda RD+PadRaw2
        bit SWCHB               ; the second one's switch: on B, Stella's up
        bmi PadDir2             ; key goes up
        eor #$FF
        sec
        adc #FIELD_H
PadDir2 tax
        lda PadH2
        lsr
        sta Temp
        lda #FIELD_H
        sec
        sbc PadH2
        sta Temp4
        lda RD+Comp
        and #2
        beq PadHum2
        lda RD+Rob2
        jsr RobCalc
        jmp PadSet2
PadHum2 txa
        jsr PadCalc
PadSet2 sta WR+PadTop2
        lda RD+Two
        bpl PadOne
        lda RD+Alive            ; who is out has no paddle: it is below the
        lsr                     ; field
        tax
        bcs PadIn1
        lda #HIDDEN
        sta PadTop
PadIn1  txa
        bne PadOne
        lda #HIDDEN
        sta WR+PadTop2
PadOne
        if RATE = 0
        jmp ShUp6
        else
        rts
        endif

; A = the line the middle of a paddle points at, Temp = half its height,
; Temp3 = its top now, Temp4 = the lowest place for that. Gives the new top.
PadCalc sec
        sbc Temp
        bcs PadLow
        lda #0
PadLow  cmp Temp4
        bcc PadOk
        lda Temp4
PadOk   clc                     ; average with the last frame to stop jitter
        adc Temp3
        ror
        adc #0
        cmp Temp4
        bcc PadSet
        lda Temp4
PadSet  rts

; height of a paddle with multiplier Y. For a chord it is as high as that one
; needs, but at least a bit higher than usual
PadWant ldx Level
        lda PadTab,x
        clc
        adc PadPlus-1,y
        ldy RD+WideT
        beq PadWanX
        adc #8
        cmp RD+WideH
        bcs PadWanX
        lda RD+WideH
PadWanX rts

; the same for a computer: at most 5 lines a frame towards that
RobCalc sec
        sbc Temp
        bcs RobLow
        lda #0
RobLow  cmp Temp4
        bcc RobOk
        lda Temp4
RobOk   sec
        sbc Temp3
        bcc RobUp
        cmp #6
        bcc RobGo
        lda #5
        clc
        bcc RobGo
RobUp   cmp #-5
        bcs RobGo
        lda #-5
RobGo   clc
        adc Temp3
        rts
PadTab  .byte 44,42,40,38,37,36,35,34,33,32   ; height of the paddle
        .byte 31,30,29,28,27,26,25,24,23,22,20,18,16,14
PadPlus .byte 0,4,8,12                  ; more for each multiplier

; What the backing track plays in this step. Temp = drum (place in DrCV) or 0,
; Temp2 = bass note (as in ScaleF) or 0
Groove
        if RATE = 0
        lda EchoS
        bmi GrvEch0
        clc
        adc #$10
        bpl *+4
        lda #NONE               ; it has gone
        sta EchoS
        lsr
        lsr
        lsr
        lsr
        tay
        lda EchoVol,y           ; (after NONE: 15)
        beq GrvEchX
        sta Vol0
        lda #1
        sta Dec0
        bne GrvEchX             ; always
GrvEch0 lda #NONE               ; (too late for one that had to wait)
        sta EchoS
GrvEchX
        endif
        lda RD+GrvNow
        tay
        asl
        asl
        asl
        asl
        sta Temp                ; pointer in Temp and Temp2
        tya
        and #$3F
        lsr
        lsr
        lsr
        lsr
        clc
        adc #>Grooves
        sta Temp2
        ldy BStep
        lda (Temp),y
        tay
        and #15
        tax
        lda DrumNo,x
        sta Temp
        lda BBar                ; a crash where a section begins
        ora BStep
        bne GrvBass
        lda #cCrash-DrCV
        ldx RD+DrumL            ; (not when the drums are yours)
        bne GrvBass
        sta Temp
GrvBass ldx #0
        stx Temp2
        lda RD+DrumL
        beq *+7
        bpl GrvX
        stx Temp
        rts
        if RATE = 0
        bit RD+WaveN            ; a song that opens with just the beat: no bass
        bpl GrvOpnN             ; in the first two bars, and a crash when it
        ldx BBar                ; joins
        cpx #2
        bcc GrvX
        bne GrvOpn4
        lda BStep
        bne GrvOpnN
        lda #cCrash-DrCV
        sta Temp
GrvOpn4 cpx #4
        bcc GrvOpnN
        lda RD+WaveN
        and #$7F
        sta WR+WaveN
GrvOpnN jmp GrvOne
GrvMove
        endif
        tya
        and #$30
        beq GrvX
        sta Temp4
        ldx BBar
        lda BProg
        jsr Chord6              ; Y = chord
        sty Temp3
        ldx RD+ScOfs
        lda ScNo4,x             ; scale * 4
        clc
        adc Temp3
        tax
        lda Temp4
        cmp #$20
        beq GrvB2
        bcs GrvB3
        lda BassT1,x
        bne GrvBSet
GrvB2   lda BassT2,x
        bne GrvBSet
GrvB3   lda BassT3,x
GrvBSet jmp GrvLoud
GrvX    rts
Chord6  CHORD_SUB 6

; Once a step: which of the patterns for the next one?
GrvPick lda RD+Two              ; two scores: frame 5 is full. In frame 7, if
        bpl GrvPic2             ; there is one
        lda Tempo
        cmp #8
        lda #5
        bcc *+4
        lda #7
        cmp Phase
        beq GrvPic2
        rts
GrvPic2 ldx RD+Style
        lda BProg               ; every second section has another groove
        and #4
        beq GrvMain
        lda Partner6,x
        tax
GrvMain stx Temp3
        ldy Mult                ; the better you play, the fuller it sounds
        lda RD+Two
        bpl GrvMlt
        cpy Mult+1
        bcs GrvMlt
        ldy Mult+1
GrvMlt  dey
        lda RD+ColL             ; (when player 2 plays the drums: thin)
        beq *+4
        ldy #0
        tya
        asl
        sta Temp4
        lda BBar                ; every second bar is a bit different
        lsr
        lda Temp4
        adc #0
        tay
        lda GrvPat,y
        sta Temp4
        lda BBar                ; and every fourth one leads on: its last
        and #3                  ; beat, or before a chorus its
        cmp #3                  ; second half
        bne GrvGo
        lda BarTab6,x
        ldy BBar                ; (into the chorus: a long one)
        cpy #3
        bne GrvFil4
        lsr
        bne GrvFil
GrvFil4 sec
        sbc #4
GrvFil  sec
        sbc #1
        cmp BStep
        beq GrvFilY
        bcs GrvGo
GrvFilY lda #5
        sta Temp4
; Loud and soft follow the parts of the song. The verse gets softer after the
; chorus and grows towards the next one, with a thin beat. The chorus is loud
; and has a full beat. A bridge is softer still.
GrvGo   ldy #0
        lda BBar
        cmp #8                  ; the count-in and the end are loud, and the
        bcs GrvLou0             ; drum level has its own balance
        asl
        tay
        lda BStep
        cmp #8
        bcc *+3
        iny
        lda RD+DrumL
        bne GrvLou0
        ldx Temp4
        lda BBar
        cmp #4
        bcs GrvCho
        cpx #5                  ; the verse; not the fill
        bcs GrvLvl
        if RATE = 0
        bit RD+WaveN            ; opens with just the beat: a fuller one, and
        bpl GrvVer              ; soft: there are few notes over it
        ldy #1
        ldx #1
        cmp #2                  ; (A = BBar)
        bcs GrvLvl
        lda Temp3               ; pop: two bars of its own
        bne GrvLvl
        lda BBar
        adc #60                 ; (carry is clear)
        tax
        bne GrvLvl              ; always
GrvVer
        endif
        cpx #2
        bcc GrvLvl
        ldx #1
        bne GrvLvl
GrvCho  cpx #3                  ; (never thinner than with a lower multiplier)
        bcs GrvLvl
        lda RD+ColL             ; (player 2 has the drums)
        bne GrvLvl
        lda BBar
        and #1
        ora #2
        tax
GrvLvl  stx Temp4
        lda BProg
        and #4
        cmp #4
        lda LoudTab,y
        bpl *+6                 ; the soft part of a bridge: very soft
        bcc *+4
        ora #$40
        jmp GrvLou1
GrvLou0 lda BBar                ; (the count-in and the crash after it: $40)
        and #$80
        lsr
GrvLou1 sta Temp2
GrvGo1  lda Temp3               ; 6 patterns for each groove, 16 bytes each
        asl
        adc Temp3
        asl
        adc Temp4
        ora Temp2
        sta WR+GrvNow
        jmp Drift
; for each half of a bar: $00 loud, $40, $80 soft. The notes have finer steps,
; see LoudV
LoudTab .byte $40,$80,$80,$80,$80,$80,$40,$40
        .byte $00,$00,$00,$00,$00,$00,$00,$40
; the blocks that fly away, see Fliers

FliAny6 lda #NONE               ; the newest one is shown, and the one before it if
        sta BlRow               ; there is a missile for it (see XObj)
        sta FlyX2
        ldx #2
FliNext lda FlyX,x
        cmp #NONE
        beq FliNxt2
        lsr                     ; faster and faster, to be out of the way of
        lsr                     ; the next one
        lsr
        lsr
        clc
        adc #FLY
        ldy RD+Two              ; (two players: only one is seen, so be quick)
        beq *+4
        adc #4
        adc FlyX,x
        cmp #153
        bcc FliSet
        lda #NONE
        sta FlyX,x
        bne FliNxt2             ; always
FliSet  sta FlyX,x
        ldy BlRow
        bmi FliNew
        cmp BlX
        bcs FliOld
        ldy BlX
        sty FlyX2
FliNew  sta BlX
        lda FlyRow,x
        sta BlRow
        bpl FliNxt2             ; always
FliOld  sta FlyX2
FliNxt2 dex
        bpl FliNext
        rts

        if RATE = 0
; how loud the echo starts (volume * 4 + 3), by the steps since the hit
EchoVol .byte 0,0,0,15,0,0,7,0, 0,0,0,0,0,0,0,0
        endif
GrvPat  .byte 0,0,1,2,3,2,3,4
DrumNo  .byte 0,cKick2-DrCV,cSnar2-DrCV,cHat-DrCV,cClap-DrCV,cTomH-DrCV,cTomM-DrCV,cTomL-DrCV,cOpen-DrCV,cRim-DrCV,cBell-DrCV,cCrash-DrCV,cKick-DrCV,cSnare-DrCV
; the bass of each chord: its root, its fifth or so, and a high note
BassT1
        .byte $4F,$52,$57,$50
        .byte $52,$4F,$57,$50
        .byte $1F,$4F,$52,$C6
        .byte $4F,$52,$57,$50
        .byte $52,$C6,$57,$50
        .byte $52,$4F,$C6,$1F
        .byte $1A,$1F,$4F,$C6
        .byte $1F,$1A,$52,$50
        .byte $1F,$4E,$52,$C6
        .byte $52,$4F,$57,$50
BassT2
        .byte $1A,$1F,$4F,$C6
        .byte $1F,$1A,$4F,$1F
        .byte $50,$1A,$1F,$17
        .byte $1A,$1F,$4F,$C6
        .byte $1F,$52,$4F,$1F
        .byte $1F,$1A,$52,$50
        .byte $C6,$50,$1A,$52
        .byte $50,$C6,$1F,$C6
        .byte $50,$53,$1F,$17
        .byte $1F,$1F,$4F,$1F
BassT3
        .byte $13,$17,$17,$14
        .byte $17,$13,$17,$14
        .byte $0F,$13,$17,$11
        .byte $13,$17,$17,$14
        .byte $17,$11,$17,$14
        .byte $17,$13,$11,$0F
        .byte $11,$14,$13,$11
        .byte $0F,$11,$17,$14
        .byte $0F,$12,$17,$11
        .byte $17,$13,$17,$14
ScNo4                           ; (only the first of each 11: the rest is room for others)
        .byte 0
BarTab6 .byte 16,16,16,12,16,16,12,16,12,16 
        .byte 4
Partner6 .byte 2,5,7,3,9,1,8,2,6,4 
        .byte 8
StyTmp  .byte 0,0,0,0,1,0,1,-1,2,1 ; frames per beat more or less
        .byte 12
        ds 10
        .byte 16
        ds 10
        .byte 20
        ds 10
        .byte 24
        ds 10
        .byte 28
        ds 10
        .byte 32
        ds 10
        .byte 36
        ds 10
        .byte 0
        ds 10
        .byte 4
        ds 10
        .byte 8
        ds 10
        .byte 12
        ds 10
        .byte 16
        ds 10
        .byte 20
        ds 10
        .byte 24
        ds 10
        .byte 28
        ds 10
        .byte 32
        ds 10
        .byte 36
        ds 10

; The screen with a song's code. The paddle changes the digit that blinks, a
; button goes on to the next one, and after the last one the game starts with
; that song. SELECT plays it for you. Gives 0, 1 + row of a note to play, or
; $80: start
SgCur   = CStep                 ; digit, 0 to 5; $80 = just got here
SgRef   = ArcB                  ; where the paddle was when its turn came, or 0:
                                ; it moves the digit
SgSel   = ArcB+1                ; SELECT was up since we got here
SgIdle  = ArcT                  ; until the title comes back, in 16 frames
SgWait  = ArcT+1                ; the paddle settles first
XSong   lda SgCur
        bpl SgOn
        lda #0
        sta SgCur
        sta SgSel
        ldx #ROWS-1             ; the title used this memory
        lda #$44                ; any valid position
SgPos
        sta WR+PosP,x
        sta WR+PosM,x
        dex
        bpl SgPos
        lda #80
        sta WR+P0X
        sta WR+M0X
        lda #0
        sta WR+Two
        sta WR+Comp
        sta WR+ColL
        sta WR+DrumL
        sta WR+WideT
        sta Sub
        sta SubH
        sta Phase
        sta Pend
        sta Level
        ldx #1
        stx Mult
        stx Mult+1
        ldx #NONE               ; as in the count-in, so that the paddle is put
        stx BBar                ; in its place
        sta BStep
        lda #10*11
        sta WR+ScOfs
        lda #20
        sta SgWait
SgNext  lda #255
        sta SgIdle
        lda PadTop
        ora #1                  ; (never 0)
        sta SgRef
        jmp SgShow
SgOn    lda SgWait
        beq SgReady
        dec SgWait
        jmp SgNext
SgReady lda Frame
        and #15
        bne SgOn1
        dec SgIdle
        bne SgOn1
        lda #NONE               ; back to the title
        sta Playing
        lda #0
        rts
SgOn1   lda SWCHB
        and #2
        bne SgSelUp
        lda SgSel
        beq SgOn2
        lda #1|LISTEN           ; SELECT: listen
        sta WR+Comp
        bne SgGo
SgSelUp sta SgSel
SgOn2   lda Temp3               ; a button
        beq SgPad
        inc SgCur
        lda SgCur
        cmp #6
        bcc SgNext
        lda Temp3               ; which one tells the number of players, as on
        and #$40                ; the title
        beq SgTwo
        lda SWCHB
        and #8
        beq *+4
        lda #$80
        ora #$40
SgTwo   sta WR+Two
        cmp #1
        lda #0
        rol
        rol
        beq *+4
        ora #SAYWHO
        sta WR+Comp
        ldx #5
        lda #0
SgScore sta Score,x
        dex
        bpl SgScore
SgGo    lda RD+StartLv
        and #$1F
        ora #$20
        sta WR+StartLv
        ldx SongNo
        cpx #99                 ; there is no level 0
        bcc *+4
        ldx #0
        stx SongNo
        sed                     ; XSeed adds this again
        lda RD+SongSd
        sec
        sbc #$37
        sta WR+SongSd
        cld
        lda #$80
        rts
SgPad   lda SgRef               ; has the paddle moved?
        beq SgMoves
        sec
        sbc PadTop
        bcs *+6
        eor #$FF
        adc #1
        cmp #8
        bcc SgShow
        lda #0
        sta SgRef
SgMoves lda PadTop              ; 14 lines for each digit, 0 at the bottom
        ldy #10
        sec
SgDiv   dey
        sbc #14
        bcs SgDiv
        tya
        bpl *+4
        lda #0
        sta Temp2
        jsr SgGet
        cmp Temp2
        beq SgShow
        jsr SgSet
        lda #255
        sta SgIdle
        jsr SgShow
        ldx Temp2
        inx
        txa
        rts
; show the digit as a block in its row
SgShow  jsr SgGet
        sta Temp3
        ldx #ROWS-1
SgShLp  ldy #0
        cpx Temp3
        bne *+3
        iny
        sty Kind,x
        sty Dist,x
        dex
        bpl SgShLp
        lda #0
        rts
; digit SgCur in A
SgGet   ldx SgCur
        cpx #2
        bcs SgGet2
        jsr SgLevel
        cpx #0
        beq SgGetX
        tya
SgGetX  rts
SgGet2  lda RD+SongSd           ; digit 2 and 3 are in the first byte, 4 and 5 in
        cpx #4                  ; the second
        bcc *+5
        lda RD+SongSd+1
        tay
        txa
        lsr
        tya
        bcs SgGetLo
        lsr
        lsr
        lsr
        lsr
SgGetLo and #15
        rts
; tens (A) and ones (Y) of the level. Keeps X
SgLevel lda SongNo
        clc
        adc #1
        ldy #-1
        sec
SgLevLp iny
        sbc #10
        bcs SgLevLp
        adc #10
        sta Temp3
        tya
        ldy Temp3
        rts
; make it Temp2
SgSet   ldx SgCur
        cpx #2
        bcs SgSet2
        jsr SgLevel
        cpx #0
        bne SgSetOn
        lda Temp2               ; new tens
        jmp SgSetLv
SgSetOn ldy Temp2               ; new ones
SgSetLv sta Temp3               ; 10 * tens + ones - 1
        asl
        asl
        adc Temp3
        asl
        sty Temp3
        adc Temp3
        sec
        sbc #1
        sta SongNo
        rts
SgSet2  txa
        lsr
        tay                     ; 1 or 2: which byte
        lda Temp2
        bcs SgSetLo
        asl
        asl
        asl
        asl
        sta Temp3
        lda #$0F
        bne SgSetB
SgSetLo sta Temp3
        lda #$F0
SgSetB  dey
        bne SgSetB2
        and RD+SongSd
        ora Temp3
        sta WR+SongSd
        rts
SgSetB2 and RD+SongSd+1
        ora Temp3
        sta WR+SongSd+1
        rts

; to that screen, from the final score or from listening. After a lost game
; it shows the last song that was finished, if any
XShow   lda RD+Comp
        and #LISTEN
        bne ShGo
        lda RD+Comp
        and #SOMEDONE
        beq ShGo
        dec SongNo
        sed
        lda RD+SongSd
        sec
        sbc #$37
        sta WR+SongSd
        cld
ShGo    lda #0
        sta Vol0
        sta Vol1
        sta Drum1
        sta WR+Drum0
        lda #NONE
        sta OutX
        sta BlRow
        lda #$80
        sta SgCur
        lda #S_SONG
        sta Playing
        jmp XSong

; A new song. Its code is its level and four digits (SongSd); they decide
; everything that is not left to the player: scale, groove, random numbers.
        if RATE
; The music rating ROM: 30 random songs, as the game makes them, and then 30
; more. They all come from the four digits of Batch, see RtSong, so that a
; picture of the results is enough to know which songs they were
; (tester/ratings.py lists them).
;
; The paddle picks 1 (bottom, no) to 3 (top, good), its button keeps that and
; goes on, SELECT goes one back, the other paddle's button shows the results so
; far. Two bits for each song, in Score and then HiScore; 0 = not rated.
; Gives 0, 1: play song StartLv, $80: show the results
;
; StartLv bit 7: make a new batch, bit 6: the song is made, start it. Each
; takes a frame of its own
RateIn  lda RD+StartLv
        bmi RtNew
        asl
        bpl RtIn
        lsr
        and #$3F
        sta WR+StartLv
        lda #0
        sta Vol0
        sta Vol1
        sta Drum1
        sta WR+Drum0
        lda #NONE
        sta OutX
        sta BlRow
        lda #1|LISTEN
        sta WR+Comp
        lda #1
        rts
RtNew   lda Rand
        jsr SeedBcd
        sta WR+Batch
        lda Rand+1
        jsr SeedBcd
        sta WR+Batch2
        ldx #5
        lda #0
RtClr   sta Score,x
        dex
        bpl RtClr
        sta WR+HiScore
        sta WR+HiScore+1
        jmp RtGo
RtIn    lda Playing
        cmp #S_FINAL
        bne RtOn
        lda Temp3
        beq RtNone
        and #2
        bne RtSame
        lda RD+HiScore+1        ; a button: more songs, if all are rated
        and #$0C
        beq RtSame
        lda Timer               ; (and not at once)
        cmp #225
        bcs RtNone
        lda Frame
        eor Rand
        sta Rand
        lda PadRaw
        adc Rand+1
        sta Rand+1
        jmp RtNew
RtSame  lda RD+StartLv          ; back to the song
        jmp RtGo
RtOn    lda PadRaw              ; where does the paddle point?
        bit SWCHB
        bvc RtOn1
        eor #$FF
        sec
        adc #FIELD_H
RtOn1   ldy #3
        cmp #FIELD_H/3
        bcc RtOn2
        dey
        cmp #FIELD_H*2/3
        bcc RtOn2
        dey
RtOn2   tya
        sta WR+PadTop2
        sta Temp2
        lda Temp3
        bmi RtSave
        and #$40
        bne RtDone
        lda Temp3
        and #2
        beq RtNone
        lda RD+StartLv
        beq RtNone
        sec
        sbc #1
RtGo    ora #$40
        sta WR+StartLv
        jsr RtSong
RtNone  lda #0
        rts
RtSave  lda RD+StartLv
        and #3
        tay
        lda RD+StartLv
        lsr
        lsr
        tax
        lda RtMask,y
        eor #$FF
        sta Temp3
        ldy Temp2
        lda RtFill-1,y          ; the rating, four times
        and Temp3
        sta Temp2
        lda Temp3
        eor #$FF                ; the others stay
        cpx #6
        bcs RtHi
        and Score,x
        ora Temp2
        sta Score,x
        jmp RtNext
RtHi    and RD+HiScore-6,x
        ora Temp2
        sta WR+HiScore-6,x
RtNext  lda RD+StartLv
        cmp #29
        bcs RtDone
        adc #1
        bne RtGo                ; always
RtDone  lda #0
        sta Vol0
        sta Vol1
        sta Drum1
        sta WR+Drum0
        lda #$80
        rts
RtMask  .byte $FC,$F3,$CF,$3F
RtFill  .byte $55,$AA,$FF

; Song StartLv of this batch. The code is random, but in every ten songs each
; scale and each groove comes once
RtSong  lda RD+StartLv
        and #$3F
        sta Temp4
        asl
        asl
        asl
        eor RD+Batch
        sta Rand
        lda Temp4
        eor RD+Batch2
        ora #$80                ; (never 0)
        sta Rand+1
        ldx #8
RtRnd   lsr Rand+1              ; 16-bit shift register
        ror Rand
        bcc *+8
        lda Rand+1
        eor #$B4
        sta Rand+1
        dex
        bne RtRnd
        lda Rand+1              ; the first two digits
        jsr SeedBcd
        and #$FE                ; the second one odd or even: the other keyboard
        sta Temp2               ; in the second ten songs
        lda RD+Batch2
        eor Temp4
        ldy Temp4
        cpy #10
        bcc RtKb
        cpy #20
        bcs RtKb
        eor #1
RtKb    and #1
        ora Temp2
        sta WR+SongSd
        lda Rand                ; level 1 to 19, but not the drum levels
        and #15
        tax
        lda RtLevel,x
        sta SongNo
        lda Temp4          ; the scale: 3 * song + first digit
        asl
        adc Temp4
        sta Temp
        lda RD+Batch
        lsr
        lsr
        lsr
        lsr
        adc Temp
        jsr Mod10
        txa                     ; the code has that minus the level
        clc
        adc #100
        sec
        sbc SongNo
        jsr Mod10
        stx Temp2
        lda Temp4          ; the groove: 7 * song + second digit, and 4
        ldy #0                  ; more for each ten
        cmp #10
        bcc RtGrv
        ldy #4
        cmp #20
        bcc RtGrv
        ldy #8
RtGrv   sty Temp3
        sta Temp
        asl
        asl
        asl
        sec
        sbc Temp
        clc
        adc Temp3
        sta Temp
        lda RD+Batch
        and #15
        adc Temp
        jsr Mod10
        txa
        clc
        adc #100
        sec                     ; minus 3 * level
        sbc SongNo
        sbc SongNo
        sbc SongNo
        jsr Mod10
        txa
        asl
        asl
        asl
        asl
        ora Temp2
        sta WR+SongSd+1
        rts
XSeed   jmp SeedSet
RtLevel .byte 0,1,2,3,5,6,7,8,10,11,12,13,15,16,17,18
        else
XSeed   lda RD+Comp
        and #NEWCODE
        beq SeedNxt
        lda RD+Comp             ; a new game: any four digits. They come from
        and #$FF^NEWCODE        ; the title, see SplGo; the paddle's place
        sta WR+Comp             ; counts too
        lda Rand
        jsr SeedBcd
        sta WR+SongSd+1
        lda Rand+1
        jsr SeedBcd
        sta Temp
        lda PadRaw
        jsr SeedBcd
        clc
        sed
        adc Temp
        cld
        sta WR+SongSd
        jmp SeedSet
SeedNxt lda RD+StartLv          ; count the songs after a code, see XSign
        cmp #$20
        bcc SeedNx0
        cmp #$E0
        bcs SeedNx0
        adc #$20
        sta WR+StartLv
SeedNx0 clc                     ; the next level: the last two digits stay, so
        ldx SongNo              ; that scale and groove change every time
        cpx #99
        sed
        bcc SeedNx1
        dec SongNo              ; there is no level 100: level 99 again, with
        lda RD+SongSd+1         ; other last digits too, and the screen for
        adc #$12                ; codes shows this song if it is lost
        sta WR+SongSd+1         ; (carry was set: 13 more)
        lda RD+Comp
        and #$FF^SOMEDONE
        sta WR+Comp             ; (10000 songs before one comes back)
SeedNx1 lda RD+SongSd
        adc #$37
        sta WR+SongSd
        cld
        endif
SeedSet lda RD+SongSd
        sta Rand
        lda RD+SongSd+1
        eor SongNo
        sta Rand+1
        ora Rand
        bne SeedOk
        dec Rand                ; (all zeros would stay that way)
SeedOk  lda RD+SongSd+1         ; the scale: level + last digit
        and #15
        clc
        adc SongNo
        jsr Mod10
        lda RD+SongSd           ; and its keyboard: odd or even
        lsr
        txa
        bcc *+4
        adc #10-1               ; carry is set
        tax
        lda ScNo11,x
        sta WR+ScOfs
        lda RD+SongSd+1         ; the groove: 3 * level + the digit before
        lsr
        lsr
        lsr
        lsr
        clc
        adc SongNo
        adc SongNo
        adc SongNo
        jsr Mod10
        lda SongNo              ; (the drum level needs 16 steps)
SeedDr  sec
        sbc #5
        bcs SeedDr
        cmp #-1
        bne SeedSty
        lda BarTab6,x
        cmp #16
        beq SeedSty
        ldx #1
SeedSty txa
        sta WR+Style
        asl
        sta Temp
        asl
        adc Temp
        sta WR+GrvNow
        rts
Mod10   sec                     ; X = A modulo 10
Mod10Lp sbc #10
        bcs Mod10Lp
        adc #10
        tax
        rts
SeedBcd tax                     ; two decimal digits from any byte
        and #15
        cmp #10
        txa
        bcc SeedBc1
        sbc #6
SeedBc1 cmp #$A0
        bcc SeedBc2
        sbc #$60
SeedBc2 rts
ScNo11  .byte 0,11,22,33,44,55,66,77,88,99
        .byte 110,121,132,143,154,165,176,187,198,209

; The grooves: 6 patterns each, thin, main, main again, full, full again, and the
; one that leads to the next section. Low four bits: a drum (DrumNo), bits 4
; and 5: the bass (BassT1 to 3)
        align 256
Grooves
        .byte $11,$00,$00,$00,$03,$00,$10,$00,$12,$00,$00,$00,$03,$00,$00,$00 ; pop
        .byte $11,$00,$03,$00,$12,$00,$13,$00,$11,$00,$13,$00,$22,$00,$03,$00
        .byte $11,$00,$03,$00,$12,$00,$13,$00,$11,$00,$11,$03,$22,$00,$23,$00
        .byte $11,$00,$13,$03,$22,$00,$13,$01,$11,$00,$13,$03,$22,$00,$33,$00
        .byte $11,$00,$13,$03,$22,$00,$13,$01,$11,$01,$13,$03,$22,$00,$38,$00
        .byte $11,$00,$03,$00,$12,$00,$12,$00,$15,$05,$06,$06,$27,$07,$0D,$02
        .byte $11,$00,$00,$09,$00,$00,$21,$00,$10,$00,$09,$00,$00,$00,$20,$00 ; samba
        .byte $11,$00,$03,$09,$00,$03,$21,$00,$11,$00,$03,$09,$00,$03,$31,$00
        .byte $11,$00,$03,$19,$02,$03,$21,$00,$11,$00,$03,$19,$02,$03,$39,$00
        .byte $11,$03,$03,$19,$02,$03,$21,$03,$11,$03,$03,$19,$02,$23,$39,$03
        .byte $11,$03,$03,$39,$02,$03,$21,$03,$11,$03,$03,$19,$02,$29,$39,$08
        .byte $11,$00,$03,$09,$02,$03,$21,$00,$15,$05,$06,$06,$07,$07,$0D,$04
        .byte $11,$00,$00,$00,$12,$00,$00,$00,$11,$00,$00,$00,$12,$00,$00,$00 ; disco
        .byte $11,$00,$38,$00,$12,$00,$38,$00,$11,$00,$38,$00,$12,$00,$38,$00
        .byte $11,$00,$38,$00,$12,$03,$38,$03,$21,$00,$38,$00,$12,$00,$38,$03
        .byte $11,$03,$38,$03,$12,$03,$38,$23,$11,$03,$38,$03,$12,$03,$38,$23
        .byte $11,$03,$38,$03,$12,$11,$38,$03,$11,$03,$38,$03,$22,$21,$38,$03
        .byte $11,$00,$38,$00,$12,$00,$38,$00,$11,$00,$02,$00,$25,$06,$07,$0D
        .byte $11,$00,$00,$00,$03,$00,$00,$00,$03,$00,$00,$00,$00,$00,$00,$00 ; waltz
        .byte $11,$00,$00,$00,$23,$00,$03,$00,$23,$00,$00,$00,$00,$00,$00,$00
        .byte $11,$00,$00,$03,$22,$00,$03,$00,$32,$00,$00,$00,$00,$00,$00,$00
        .byte $11,$00,$13,$00,$22,$00,$33,$00,$22,$00,$13,$03,$00,$00,$00,$00
        .byte $11,$00,$03,$03,$32,$00,$21,$00,$32,$00,$03,$00,$00,$00,$00,$00
        .byte $11,$00,$00,$00,$22,$00,$02,$00,$15,$06,$07,$0D,$00,$00,$00,$00
        .byte $11,$00,$00,$19,$00,$00,$29,$00,$11,$00,$00,$19,$00,$00,$29,$00 ; habanera
        .byte $11,$00,$00,$19,$02,$00,$29,$00,$11,$00,$00,$19,$02,$00,$39,$00
        .byte $11,$00,$03,$19,$22,$00,$29,$03,$11,$00,$03,$19,$22,$00,$39,$03
        .byte $11,$03,$03,$19,$22,$03,$39,$03,$11,$03,$03,$19,$22,$03,$39,$03
        .byte $11,$03,$03,$19,$22,$03,$31,$23,$11,$03,$03,$19,$12,$01,$39,$08
        .byte $11,$00,$00,$19,$02,$00,$29,$00,$15,$05,$06,$06,$07,$07,$0D,$02
        .byte $19,$00,$00,$09,$00,$00,$29,$00,$20,$00,$09,$00,$00,$09,$10,$00 ; bossa
        .byte $11,$00,$03,$19,$23,$00,$09,$20,$21,$00,$09,$10,$13,$09,$00,$00
        .byte $11,$00,$03,$19,$23,$00,$09,$23,$21,$00,$09,$13,$13,$09,$30,$03
        .byte $11,$03,$03,$19,$23,$03,$39,$21,$21,$03,$09,$13,$13,$09,$33,$01
        .byte $11,$03,$09,$13,$23,$09,$33,$21,$21,$03,$03,$19,$33,$09,$13,$01
        .byte $11,$00,$03,$19,$23,$00,$09,$20,$25,$05,$06,$06,$07,$07,$04,$00
        .byte $11,$00,$00,$03,$00,$00,$12,$00,$00,$03,$00,$00,$00,$00,$00,$00 ; slow 12/8
        .byte $11,$00,$03,$03,$00,$03,$22,$00,$03,$13,$00,$03,$00,$00,$00,$00
        .byte $11,$00,$03,$03,$00,$11,$22,$00,$03,$03,$30,$03,$00,$00,$00,$00
        .byte $11,$03,$03,$33,$03,$11,$22,$03,$03,$11,$33,$03,$00,$00,$00,$00
        .byte $11,$03,$23,$33,$03,$01,$22,$03,$11,$11,$03,$33,$00,$00,$00,$00
        .byte $11,$00,$03,$03,$00,$03,$12,$05,$05,$06,$07,$0D,$00,$00,$00,$00
        .byte $01,$00,$10,$00,$03,$00,$10,$00,$01,$00,$10,$00,$03,$00,$10,$00 ; house
        .byte $01,$00,$13,$00,$01,$00,$13,$00,$01,$00,$13,$00,$01,$00,$13,$00
        .byte $01,$00,$18,$10,$04,$00,$18,$00,$01,$00,$18,$10,$04,$00,$28,$00
        .byte $01,$13,$18,$03,$04,$13,$18,$03,$01,$13,$18,$03,$04,$23,$38,$03
        .byte $01,$13,$18,$03,$04,$13,$38,$03,$01,$11,$18,$03,$04,$33,$23,$01
        .byte $01,$00,$11,$00,$01,$00,$11,$00,$11,$01,$01,$01,$22,$02,$02,$0D
        .byte $11,$00,$00,$03,$00,$00,$02,$00,$00,$13,$00,$00,$00,$00,$00,$00 ; ballad 12/8
        .byte $11,$00,$00,$03,$00,$03,$12,$00,$00,$23,$00,$03,$00,$00,$00,$00
        .byte $11,$00,$00,$23,$00,$03,$12,$00,$01,$33,$00,$03,$00,$00,$00,$00
        .byte $11,$00,$03,$23,$00,$03,$12,$00,$03,$33,$00,$23,$00,$00,$00,$00
        .byte $11,$00,$03,$23,$00,$31,$12,$00,$01,$33,$00,$28,$00,$00,$00,$00
        .byte $11,$00,$00,$03,$00,$03,$15,$05,$06,$06,$07,$0D,$00,$00,$00,$00
        .byte $11,$00,$00,$00,$01,$00,$00,$02,$10,$00,$00,$00,$01,$00,$00,$02 ; dembow
        .byte $11,$00,$00,$12,$01,$00,$02,$00,$11,$00,$00,$22,$01,$00,$02,$00
        .byte $11,$03,$00,$12,$01,$03,$22,$03,$11,$03,$00,$22,$01,$03,$32,$03
        .byte $11,$03,$03,$12,$21,$03,$22,$01,$11,$03,$03,$12,$21,$03,$32,$03
        .byte $11,$03,$03,$12,$31,$04,$22,$03,$11,$03,$01,$12,$21,$03,$34,$02
        .byte $11,$00,$00,$12,$01,$00,$02,$00,$15,$05,$05,$02,$06,$06,$07,$0D
        if RATE = 0             ; number 60 and 61: how a pop song opens
        .byte $11,$00,$00,$01,$04,$00,$03,$00,$00,$00,$01,$03,$04,$00,$03,$00
        .byte $11,$00,$03,$01,$04,$00,$03,$00,$03,$00,$01,$00,$04,$05,$06,$07
        endif

Drift   lda RD+WideT            ; how high does the paddle have to be?
        beq DrfPair
        lda INTIM               ; (no time: as before)
        cmp #18
        bcc DrfPair
        cmp #40
        bcs DrfPair
        ldy #0
        sty Temp2               ; the chord that comes: its highest row, and
        sty Temp3               ; how many rows it covers
        ldx #ROWS-1
DrfChLp lda Kind,x
        beq DrfChNx
        and #CHORD|15|$80
        cmp #K_CHO
        beq DrfTop
        cmp #CHORD|K_BAR
        bne DrfChNx
        lda Dist,x              ; (not the one at the paddle)
        beq DrfChNx
        lda Temp2
        beq DrfChNx
        stx Temp3
        sbc Temp3               ; carry is set
        sta Temp3
        lda #0
        sta Temp2
        beq DrfChNx
DrfTop  lda Temp2
        bne DrfChNx
        lda Dist,x
        beq DrfChNx
        stx Temp2
DrfChNx dex
        bpl DrfChLp
        ldx RD+ChRow            ; and for the one that is there
        bmi DrfCh2
        lda Kind,x
        beq DrfCh2
        lda RD+ShCur
        lsr
DrfCh1  beq DrfCh2
        iny
        lsr
        bpl DrfCh1              ; always
DrfCh2  cpy Temp3
        bcs *+4
        ldy Temp3
        lda WideTab,y
        sta WR+WideH
DrfPair ldy #0                  ; for the pairs: how crowded is it?
        ldx #ROWS-1
        stx Temp
DrfCnt  lda Kind,x
        beq DrfFree
        iny
        cmp #K_FLY|LONGFLY      ; (bouncing off)
        bcs DrfLong
        and #15
        cmp #K_FLY
        beq DrfFree
        cmp #K_BAR
        bcc DrfFree
DrfLong ror Temp                ; a long note (or one of the later kinds)
DrfFree dex
        bpl DrfCnt
        tya
        bit Temp
        bpl *+4
        ora #$80
        sta WR+VFull
        lda BStep               ; just before a beat, and not in the closing bars
        and #3
        cmp #3
        bne DriftX
        lda BBar
        cmp #8
        bcs DriftX
        lda Vol0                ; a long note is sounding?
        beq Drift1
        lda Dec0
        cmp #2
        bcc DriftX
Drift1
        lda DiagD
        cmp #$80
        beq DriftOn
        lda ArcMode
        cmp #M_BOUNCE
        beq DriftX
DriftOn lda RD+WaveC
        lsr
        lsr
        lsr
        tax
        ldy Level
        lda WaveTmp,x
        clc
        adc Tempo3,y
        clc
        adc Sects
        ldy RD+Style
        clc
        adc StyTmp,y
        sec
        sbc #1
        cmp #BEAT_MAX
        bcc *+4
        lda #BEAT_MAX
        cmp #BEAT_MIN
        bcs Drift2
        lda #BEAT_MIN
Drift2  jmp DrfMiss             ; (back at once)
DrfUsu  cmp RD+TempoB
        beq DriftX
        lda RD+TempoB
        bcs DriftUp
        sbc #0                  ; carry is clear: one less
        bcs Drift3
DriftUp adc #0                  ; carry is set: one more
Drift3 sta WR+TempoB
DriftX  rts
; On levels 1 to 11, two misses in a row make the whole song a little slower,
; up to 6 frames per beat on level 1 and 1 on levels 10 and 11, until somebody
; has hit 4 in a row. As with all changes here: 1 frame per beat and beat
DrfMiss sta Temp                ; what the song wants
        lda RD+MisAt
        and #$7F
        sta Temp2
        lda Misses
        sec
        sbc Temp2
        cmp #2
        lda #$80
        bcs DrfSlow
        lda Streak
        ora Streak+1
        cmp #4
        lda #0
        bcs DrfSlow             ; back to normal
        lda RD+MisAt            ; as it was
        and #$80
DrfSlow ora Temp2
        sta WR+MisAt
        bpl DrfFast
        lda #12
        sec
        sbc Level
        bcc DrfFast
        lsr
        clc
        adc Temp
        jmp DrfUsu
DrfFast lda Temp
        jmp DrfUsu

Progs6   .byte 0,1,2,3           ; in C: C  Am F  G
        .byte 1,2,0,3           ;       Am F  C  G
        .byte 0,3,1,2           ;       C  G  Am F
        .byte 2,3,1,0           ;       F  G  Am C
; paddle height for a chord, by the distance from its lowest to its highest row
WideTab .byte 0,42,54,68,84,98,110
; frames per beat more or less for each kind of wave, W_CALM to W_MIX2
WaveTmp .byte 2,0,0,2,0,0,-1,-1,0,2,-1,1,0,-1,0,0
        ds 5
        if * != Progs6+44
        err
        endif
        .byte 1,2,1,3           ;       Am F  Am G
Tempo3   .byte 45,44,43,42,41,40,39,38,37,36   ; frames per beat
        .byte 35,34,34,33,33,32,32,31,31,30,29,28,28,28

        if RATE = 0
; One-note bass: in the verses of some songs, by the code's first digit and the
; groove, the bass stays on the home note in groups of 3, 3 and 2 steps. It
; moves again in the chorus, and in a bridge. Bank 2 lets the walls pulse
GrvOne  lda BBar
        cmp #4
        bcs GrvOneN
        lda BProg
        and #4
        bne GrvOneN
        lda RD+SongSd
        and #$10
        beq GrvOneN
        ldx RD+Style
        lda OneSty,x
        beq GrvOneN
        ldx BStep
        lda OneStep,x           ; bit 0: play, 1: louder, 2: maybe an octave up
        beq GrvOneX
        tay
        ldx RD+ScOfs
        lda ScNo4,x
        tax
        lda BassT1,x
        cpy #5
        bne GrvOne1
        ldy BBar
        cpy #3
        bne GrvOne1
        lda BassT3,x
        ldy #1                  ; (as soft as the others)
GrvOne1 sta Temp2
        ldx #7*4+3
        cpy #3
        beq *+4
        ldx #5*4+3
        bit RD+GrvNow           ; soft bars
        bpl GrvOne2
        cpx #7*4+3
        bne GrvOne2
        ldx #6*4+3
GrvOne2 txa
        jmp GrvDuck
GrvOneX rts
GrvOneN jmp GrvMove
; pop, samba, disco, waltz, habanera, bossa, slow 12/8, house, ballad, dembow
OneSty  .byte 1,1,1,0,0,0,0,1,0,1
OneStep .byte 3,0,0,1,0,0,1,0,3,0,0,1,0,0,5,0
        endif
GrvLoud sta Temp2
        lda #7*4+3
        bit RD+GrvNow
        bpl *+4
        lda #5*4+3
GrvDuck bit RD+MisAt            ; much softer when you miss notes (SndFull,
        bpl GrvDuc2             ; bank 1), and a little louder again after two hits
        lda #3*4+3
        ldx Streak
        cpx #2
        bcc GrvDuc2
        lda #5*4+3
GrvDuc2 sta Temp4
        rts
        if RATE = 0
; Before the paddles move: with a shield, go on with the real height
ShDown  lda PadH
        cmp #SHIELD
        bne *+7
        lda RD+Rob1
        sta PadH
        lda PadH2
        cmp #SHIELD
        bne *+7
        lda RD+Rob2
        sta PadH2
        jmp PadMov1
; and after that: is a shield up? (XShld, bank 4)
ShUp6   lda Playing
        cmp #S_PLAY
        bne ShNone
        lda RD+Two              ; SELECT: a computer plays for the second player, or
        beq ShSelN              ; no longer
        lda SWCHB
        and #2
        bne ShSelN
        lda RD+Comp             ; (held down: not before the words are gone; nor in
        and #LISTEN|SAYWHO|$80  ; the demo or when you only listen)
        bne ShSelN
        lda RD+Comp
        eor #2
        ora #SAYWHO*2/3         ; and say so
        sta WR+Comp
        lda Timer
        and #15
        sta Timer
ShSelN  ldy Timer
        beq ShNone
        lda Phase               ; one step less
        bne ShUp1
        tya
        and #15
        beq *+3
        dey
        tya
        cmp #$10
        bcc *+4
        sbc #$10
        sta Timer
ShUp1   lda Timer
        and #15
        beq ShUp2
        lda PadH
        sta WR+Rob1
        lda #SHIELD
        sta PadH
        lda PadTop              ; (Touch would miss one distance: none of the rows
        ora #1                  ; is that far from an odd line)
        sta PadTop
ShUp2   lda Timer
        cmp #$10
        bcc ShNone
        lda PadH2
        sta WR+Rob2
        lda #SHIELD
        sta PadH2
        lda RD+PadTop2
        ora #1
        sta WR+PadTop2
ShNone  rts
        endif
        if REWARD
; The blocks and the light of a reward song, see ShTune in bank 3
ShRts6  rts
ShFrame lda SWCHA               ; a button: enough
        and #$CC
        eor #$CC
        beq ShOn
        lda #SHEND+1
        sta ShBar
ShOn    lda ShN                 ; 4 frames for a step, 3 in the last song
        cmp #2
        inc ShFr
        lda ShFr
        adc #0
        cmp #4
        bcc ShRts6
        lda #0
        sta ShFr
        ldx #10                 ; everything moves by one
ShMove  lda ShGlow,x
        cmp #7
        bcc *+4
        dec ShGlow,x
        bit ShBr                ; (the bridge: inwards)
        bmi ShMove2
        lsr ShPic+22,x
        rol ShPic+11,x
        ror ShPic,x
        jmp ShMove3
ShMove2 asl ShPic,x
        ror ShPic+11,x
        rol ShPic+22,x
ShMove3 dex
        bpl ShMove
        inc ShStp
        ldy ShBar
        lda ShStp
        bmi ShDark              ; dark in the pauses
        cmp #32
        bcc ShOn2
        lda #0
        sta ShStp
        inc ShBar
ShOn2   cpy #SHEND
        bcc ShLight
        bne ShDark
        cmp #26
        bcc ShLight
ShDark  lda ShFade
        cmp #15
        bcs ShRts6
        inc ShFade
        rts
ShLight lda ShFade
        beq ShRts6
        dec ShFade
        rts
        endif
        echo "Bank 6 left:", STUBS6-*
        BANK_ENDS 6
        org $8000
        rorg $F000
        ds 256,$FF              ; the extra RAM sits here

; ======================================================================
; BANK 7: the help screen, part of the title: two pages of 14 lines, 12 letters
; each, drawn with both players in three copies each. First the console's
; controls, then Stella's keys. What the switches say now is bright.
;
; On a console the second player's switch must be on A to turn the paddle the same
; way as the first one on B; for Stella's up key B is right.
; ======================================================================
HLine   = Temp
HRow    = Temp2
HTmp    = Temp3
HCnt    = Temp4

        mac HELP_LN             ; one line; the four stores in a row start at
        sta WSYNC               ; cycle 42
        ldy HRow
        lda HelpC0,y
        sta GRP0
        lda HelpC1,y
        sta GRP1
        lda HelpC2,y
        sta GRP0
        lda HelpC5,y
        sta HTmp
        ldx HelpC4,y
        lda HelpC3,y
        ldy HTmp
        sta GRP1
        stx GRP0
        sty GRP1
        sta GRP0
        endm

Help    lda #0                  ; bank 2 has set the timer
        sta CTRLPF
        sta ENAM0
        sta ENAM1
        sta ENABL
        sta HLine
        sta HRow
        bit SpT                 ; the second half: page 2
        bvc HPage1
        lda #14
        sta HLine
        lda #14*5
        sta HRow
HPage1  jsr HClear
        lda #3
        sta NUSIZ0
        sta NUSIZ1
        lda #1
        sta VDELP0
        sta VDELP1
        lda #56
        ldx #0
        jsr HSetX
        lda #64
        ldx #1
        jsr HSetX
        sta WSYNC
        sta HMOVE
HLoop   ldx HLine
        ldy HGap,x
HGapLp  sta WSYNC
        dey
        bne HGapLp
        lda SWCHB
        and HMask,x
        eor HVal,x
        beq HLit
        lda #$04
        bne HColS
HLit    lda HCol,x
HColS   sta COLUP0
        sta COLUP1
        lda #5
        sta HCnt
HRowLp  HELP_LN
        HELP_LN
        inc HRow
        dec HCnt
        bne HRowLp
        sta WSYNC
        jsr HClear
        inc HLine
        lda HLine
        cmp #14
        beq HDone
        cmp #28
        beq HDone
        jmp HLoop
HDone
        lda #0
        sta VDELP0              ; as the game wants them
        sta HMCLR
        lda #$30
        sta NUSIZ1
        lda Frame               ; and then a demo
        and #7                  ; (8 seconds each)
        bne HWait
        inc SpT
        bne HWait
        lda #$FE
        sta SpL
HWait   lda INTIM
        bne HWait
        sta WSYNC
        jmp GoSplDn

HClear  lda #0
        sta GRP0
        sta GRP1
        sta GRP0
        rts

        align 16
HSetX   clc                     ; as SetX in bank 0
        adc #3
        sec
        sta WSYNC
HDiv    sbc #15
        bcs HDiv
        eor #7
        asl
        asl
        asl
        asl
        sta HMP0,x
        sta RESP0,x
        rts

HGap    .byte 1,1,1,1,1,2,1,1,2,1,1,2,1,1
        .byte 1,1,1,1,1,2,1,1,2,1,1,2,1,1
; bright if the switches in HMask are as in HVal
HMask   .byte 0,0,0,0,0,0,8,8,0,64,64,0,128,128
        .byte 0,0,0,0,0,0,8,8,0,64,64,0,128,128
HVal    .byte 0,0,0,0,0,0,8,0,0,0,64,0,128,0
        .byte 0,0,0,0,0,0,8,0,0,0,64,0,0,128
HCol    .byte $CA,$0E,$0E,$0E,$0E,$9C,$1E,$1E,$9C,$1E,$1E,$9C,$1E,$1E
        .byte $CA,$0E,$0E,$0E,$0E,$9C,$1E,$1E,$9C,$1E,$1E,$9C,$1E,$1E
; CONSOLE        STELLA KEYS
; P1 BUTTON 1P   CLICK     1P
; P2 BUTTON 2P   4 KEY     2P
; AGAIN  HUMAN   AGAIN  HUMAN
; SELECT LEVEL   F1     LEVEL
; TWO PLAYERS    TWO PLAYERS
; COLOR VERSUS   F3    VERSUS
; B/W     TEAM   F4      TEAM
; L DIFFICULTY   P1 PADDLE
; B  P1 NORMAL   F6    NORMAL
; A P1 REVERSE   F5   REVERSE
; R DIFFICULTY   P2 ARROWS
; A  P2 NORMAL   F8   UP = UP
; B P2 REVERSE   F7 UP = DOWN
; five rows for each of the lines above, two letters in a byte
; ----------------------------------------------------------------------
; The drum levels: a beat to play. (In the gaps that the tables leave.) Once a
; step this launches a block, LEAD steps ahead, in place of the composer in bank
; 3, which only counts then (Wait = 0). All rows are used at most once in 12
; steps, so kick, snare and hat have two each, next to each other.
; Bits 0 and 1 of DrumL say what the verses (the first four bars) are like:
; 0: it builds up, 1: just the beat, 2: call and answer, 3: three against four
; ----------------------------------------------------------------------
Drm     lda Playing
        cmp #S_PLAY
        bne DrmX
        lda Phase
        bne DrmBack
        lda Sects
        bmi DrmBack
        ldx CStep               ; the song closes after this? Then bank 3 does it
        bne DrmGo
        ldy CBar
        bne DrmGo
        tay
        beq DrmBack
DrmGo   lda #0
        sta Wait
        txa
        ldx CBar
        jsr DrmBar
        jsr DrmPut
; the backing: in some bars it plays from here, see DrumL
DrmBack lda RD+Two              ; two scores: it is a frame later
        asl
        lda #0
        rol
        cmp Phase
        bne DrmX
        lda RD+DrumL
        and #$7F
        sta WR+DrumL
        ldx BBar
        cpx #4
        bcs DrmX
        and #3
        cmp #2
        bcc DrmX
        beq DrmCall
        jmp DrmFour
DrmX    rts
DrmCall txa                     ; the first and third bar: the call
        lsr
        bcs DrmX
        lda BStep
        jsr DrmPat
        cmp #11
        bcs DrmSet              ; (a rest)
        jmp DrmDrum
DrmSet  lda RD+DrumL
        ora #$80
        sta WR+DrumL
        rts
; each half of a bar comes from one of four patterns
DrmPHlf ldy Temp
        cpy #8
        bcc *+4
        lsr
        lsr
        and #3
        ldy SongNo              ; harder ones from level 20 on
        cpy #19
        bcc *+4
        ora #4
        jmp DrmPGet
        align 256
HelpC0
        .byte $EE,$8A,$8A,$8A,$EE
        .byte $E4,$AC,$E4,$84,$8E
        .byte $EE,$A2,$EE,$88,$8E
        .byte $4E,$A8,$EA,$AA,$AE
        .byte $EE,$88,$EC,$28,$EE
        .byte $EA,$4A,$4E,$4E,$4A
        .byte $EE,$8A,$8A,$8A,$EE
        .byte $C2,$A2,$C4,$A8,$C8
        .byte $80,$80,$80,$80,$E0
        .byte $C0,$A0,$C0,$A0,$C0
        .byte $40,$A0,$E0,$A0,$A0
        .byte $C0,$A0,$C0,$A0,$A0
        .byte $40,$A0,$E0,$A0,$A0
        .byte $C0,$A0,$C0,$A0,$C0
        .byte $EE,$84,$E4,$24,$E4
        .byte $E8,$88,$88,$88,$EE
        .byte $A0,$A0,$E0,$20,$20
        .byte $4E,$A8,$EA,$AA,$AE
        .byte $E4,$8C,$C4,$84,$8E
        .byte $EA,$4A,$4E,$4E,$4A
        .byte $EE,$82,$CE,$82,$8E
        .byte $EA,$8A,$CE,$82,$82
        .byte $E4,$AC,$E4,$84,$8E
        .byte $EE,$88,$CE,$8A,$8E
        .byte $EE,$88,$CE,$82,$8E
        .byte $EE,$A2,$EE,$88,$8E
        .byte $EE,$8A,$CE,$8A,$8E
        .byte $EE,$82,$C2,$82,$82
; (The code of XObj goes on here, where the tables leave a gap.)
; A short note bounces off while white blocks are out. One player: missile 0 has
; it, and in one frame of four the one before it. If the missile is taken by a
; third white block or by one that hops, they take turns, frame by frame; with
; two players it takes turns with the white ones. This is the only flicker in
; the game, and it is rare.
ObFly   lda RD+Two
        bne ObFlyTw
        lda Frame
        lsr
        bcs ObFlyOd
        lda RD+M0Y              ; missile 0 is free?
        cmp #FIELD_H
        bcs ObFlyNw
ObFlyX  rts
ObFlyOd lsr
        bcc ObFlyNw
        ldy FlyX2
        cpy #NONE
        bne ObFlyM0
ObFlyNw ldy BlX
ObFlyM0 lda #$37                ; (the one that hops can be smaller)
        sta NUSIZ0
        lda RowY7,x
        sta WR+M0Y
        iny
        tya
        sta WR+M0X
        rts
ObFlyTw lda Frame
        lsr
        bcc ObFlyX
        lda RowY7,x
        sta WR+P0Y
        ldx BlX
ObP0    dex
        txa
        sta WR+P0X
        lda #P_ONE
        sta WR+P0G
        rts
; Two players, and one block hops: it is player 0, in turns with whatever else
; needs that
ObTwo   jsr ObWhite
        lda RD+P0Y
        cmp #FIELD_H
        bcs ObTwoE
        lda Frame
        lsr
        bcc ObFlyX
ObTwoE  jmp ObEcho
DrmPGet asl                     ; pattern A, step Temp
        asl
        asl
        sta Temp2
        lda Temp
        lsr
        ora Temp2
        tay
        lda DrmPats,y
        bcs DrmPLo
        lsr
        lsr
        lsr
        lsr
DrmPLo  and #15
        rts
        align 256
HelpC1
        .byte $CE,$A8,$AE,$A2,$AE
        .byte $0C,$0A,$0C,$0A,$0C
        .byte $0C,$0A,$0C,$0A,$0C
        .byte $4E,$A4,$E4,$A4,$AE
        .byte $8E,$88,$8C,$88,$EE
        .byte $E0,$A0,$A0,$A0,$E0
        .byte $8E,$8A,$8A,$8A,$EE
        .byte $A0,$A0,$E0,$E0,$A0
        .byte $CE,$A4,$A4,$A4,$CE
        .byte $0E,$0A,$0E,$08,$08
        .byte $E4,$AC,$E4,$84,$8E
        .byte $CE,$A4,$A4,$A4,$CE
        .byte $0E,$0A,$0E,$08,$08
        .byte $EE,$A2,$EE,$88,$8E
        .byte $E8,$88,$C8,$88,$EE
        .byte $EE,$48,$48,$48,$EE
        .byte $AE,$A8,$CC,$A8,$AE
        .byte $4E,$A4,$E4,$A4,$AE
        .byte $00,$00,$00,$00,$00
        .byte $E0,$A0,$A0,$A0,$E0
        .byte $00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00
        .byte $0E,$0A,$0E,$08,$08
        .byte $00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00
        .byte $04,$0A,$0E,$0A,$0A
        .byte $00,$00,$00,$00,$00
        .byte $0A,$0A,$0A,$0A,$0E
; the drum of row A for the backing
DrmDrum tay
        lda KitTab7,y
DrmDru1 sta Drum1
DrmFou3 jmp DrmSet
; three against four: a kick on every fourth step
DrmFour cpx #3
        beq DrmX2
        lda BStep
        and #3
        bne DrmFou3
        lda #cKick2-DrCV
        jmp DrmDru1
DrmX2   rts
KitTab7 KIT_TWO
ThrRow  .byte 4,2,0,1,3
DrmAlt  .byte 1,0,7,5,6,3,4,2,9,8,9
; launch it
DrmPut  tax
        ldy #1
        cpx #11
        bcc DrmPut1
        cpx #15
        beq DrmPutX
        ldy RunLen-11,x
        lda RunRow-11,x
        tax
DrmPut1 jmp DrmPut2
DrmPutX rts
        align 256
HelpC2
        .byte $E8,$A8,$A8,$A8,$EE
        .byte $AE,$A4,$A4,$A4,$E4
        .byte $AE,$A4,$A4,$A4,$E4
        .byte $C0,$A0,$A0,$A0,$A0
        .byte $EE,$84,$84,$84,$E4
        .byte $E8,$A8,$E8,$88,$8E
        .byte $C0,$A0,$C0,$A0,$A0
        .byte $00,$00,$00,$00,$00
        .byte $EE,$88,$CC,$88,$88
        .byte $40,$C0,$40,$40,$E0
        .byte $0C,$0A,$0C,$0A,$0A
        .byte $EE,$88,$CC,$88,$88
        .byte $E0,$20,$E0,$80,$E0
        .byte $0C,$0A,$0C,$0A,$0A
        .byte $84,$8A,$8E,$8A,$EA
        .byte $A0,$A0,$C0,$A0,$A0
        .byte $A0,$A0,$40,$40,$40
        .byte $C0,$A0,$A0,$A0,$A0
        .byte $00,$00,$00,$00,$00
        .byte $E8,$A8,$E8,$88,$8E
        .byte $00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00
        .byte $4C,$AA,$EA,$AA,$AC
        .byte $00,$00,$00,$00,$00
        .byte $0C,$0A,$0C,$0A,$0A
        .byte $CC,$AA,$CC,$AA,$AA
        .byte $0A,$0A,$0A,$0A,$0E
        .byte $E0,$A0,$E0,$80,$80
; What does bar X have on step A? Gives a row, 11 to 14 for two or four in a
; row (RunRow), 15 for nothing
DrmBar  ldy #3
        sta Temp
        lda RD+DrumL
        and #3
        cpx #4
        bcs DrmBeat
        cmp #3
        beq DrmThre
        cmp #2
        bne DrmBeat
        txa                     ; call and answer: nothing to hit in the call
        lsr
        bcs DrmBeat
DrmNone lda #15
        rts
DrmThre cpx #3                  ; three against four, for three bars: a block
        beq DrmBeat             ; every third step
        txa
        asl
        asl
        asl
        asl
        adc Temp                ; (carry is clear)
        ldy #-1
        sec
DrmThr2 iny
        sbc #3
        bcs DrmThr2
        cmp #-3
        bne DrmNone
        tya                     ; five rows take turns: 4, 2, 0, 1, 3
        sec
DrmThr3 sbc #5
        bcs DrmThr3
        tay
        lda ThrRow-251,y
        rts
DrmBeat lda Temp
        jmp DrmPat
DrmPut6 lda Temp2
        sta Kind,x
        lda #LEAD
        sta Dist,x
        lda RD+ColL             ; two colours: one has the kicks, the other the
        beq DrmPutZ             ; snares
        txa
        ldy RD+Alive
        cpy #3
        beq *+3
        tya                     ; only one of them is left: 1 or 2
        lsr
        ldy #COL_ONE
        lda #0
        bcs DrmPut5
        ldy #COL_TWO
        lda #OWN2
DrmPut5 ora Kind,x
        sta Kind,x
        tya
        sta WR+ColR,x
DrmPutZ rts
        align 256
HelpC3
        .byte $E0,$80,$C0,$80,$E0
        .byte $EE,$4A,$4A,$4A,$4E
        .byte $EE,$4A,$4A,$4A,$4E
        .byte $0A,$0A,$0E,$0A,$0A
        .byte $08,$08,$08,$08,$0E
        .byte $4A,$AA,$E4,$A4,$A4
        .byte $AE,$A8,$AC,$A8,$4E
        .byte $00,$00,$00,$00,$00
        .byte $EE,$48,$48,$48,$EE
        .byte $CE,$AA,$AA,$AA,$AE
        .byte $EA,$8A,$CA,$8A,$E4
        .byte $EE,$48,$48,$48,$EE
        .byte $CE,$AA,$AA,$AA,$AE
        .byte $EA,$8A,$CA,$8A,$E4
        .byte $0A,$0A,$0C,$0A,$0A
        .byte $00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00
        .byte $0A,$0A,$0E,$0A,$0A
        .byte $08,$08,$08,$08,$0E
        .byte $4A,$AA,$E4,$A4,$A4
        .byte $AE,$A8,$AC,$A8,$4E
        .byte $00,$00,$00,$00,$00
        .byte $C8,$A8,$A8,$A8,$CE
        .byte $CE,$AA,$AA,$AA,$AE
        .byte $EA,$8A,$CA,$8A,$E4
        .byte $EA,$AA,$AE,$AE,$EA
        .byte $E0,$A0,$E0,$80,$80
        .byte $00,$E0,$00,$E0,$00
; The beat: bars go A B A and a fill, or with call and answer A A B B. Bar X,
; step A, as DrmBar
DrmPat  sta Temp
        cpx #4
        bcs DrmPNo
        lda RD+DrumL
        and #3
        beq DrmPBld
        cmp #2
        bne DrmPNo
        txa                     ; call and answer
        lsr
        bpl DrmPAB              ; always
DrmPBld cpx #3                  ; it has built up: a break
        bne DrmPNo
        lda #12
        bne DrmPSet             ; always
DrmPNo  txa
        and #3
        cmp #3
        beq DrmPFil
DrmPAB  lsr
        lda SeedA
        bcc DrmPA
        lda SeedB               ; B is never the same as A
        ora #5
        eor SeedA
DrmPA   jmp DrmPHlf
DrmPFil lda SeedA+1
        and #3
        ora #8
DrmPSet jmp DrmPGet
; row X, Y in a row; or the other row with that drum
DrmPut2 sty Temp2
        lda RD+DrumL            ; it builds up: kicks, then snares too, then
        and #3                  ; everything
        bne DrmPut3
        lda CBar
        cmp #2
        bcs DrmPut3
        tay
        txa
        sbc #3-1                ; carry is clear
        cmp #4
        bcs DrmPut9
        cpy #1
        beq DrmPut3
        lsr
        bcs DrmPut9
DrmPut3 lda Kind,x
        beq DrmPut4
        lda DrmAlt,x
        tax
        lda Kind,x
        bne DrmPut9
DrmPut4 jmp DrmPut6
DrmPut9 rts
        align 256
HelpC4
        .byte $00,$00,$00,$00,$00
        .byte $C0,$A0,$A0,$A0,$A0
        .byte $C0,$A0,$A0,$A0,$A0
        .byte $AA,$AE,$AE,$AA,$EA
        .byte $EA,$8A,$CA,$8A,$E4
        .byte $EC,$8A,$CC,$8A,$EA
        .byte $CE,$A8,$CE,$A2,$AE
        .byte $EE,$48,$4C,$48,$4E
        .byte $A8,$A8,$A8,$A8,$EE
        .byte $CA,$AE,$CE,$AA,$AA
        .byte $EC,$8A,$CC,$8A,$EA
        .byte $A8,$A8,$A8,$A8,$EE
        .byte $CA,$AE,$CE,$AA,$AA
        .byte $EC,$8A,$CC,$8A,$EA
        .byte $EA,$8A,$C4,$84,$E4
        .byte $00,$00,$00,$00,$00
        .byte $00,$00,$00,$00,$00
        .byte $AA,$AE,$AE,$AA,$EA
        .byte $EA,$8A,$CA,$8A,$E4
        .byte $EC,$8A,$CC,$8A,$EA
        .byte $CE,$A8,$CE,$A2,$AE
        .byte $EE,$48,$4C,$48,$4E
        .byte $E0,$80,$C0,$80,$E0
        .byte $CA,$AE,$CE,$AA,$AA
        .byte $EC,$8A,$CC,$8A,$EA
        .byte $E0,$80,$E0,$20,$E0
        .byte $00,$E0,$00,$E0,$00
        .byte $CE,$AA,$AA,$AA,$CE
; one digit for each step: a row, A: 4 4, B: 6 6, C: 1 1, D: 4 four times. The
; first 4, 4 from level 20 on, 4 fills, a break
DrmPats
        .byte $3F,$FF,$4F,$FF,$5F,$FF,$6F,$FF ; 3...4...5...6...
        .byte $3F,$FF,$4F,$2F,$5F,$FF,$6F,$7F ; 3...4.2.5...6.7.
        .byte $3F,$FF,$4F,$FF,$5F,$7F,$6F,$FF ; 3...4...5.7.6...
        .byte $5F,$F3,$FF,$4F,$FF,$7F,$6F,$FF ; 5..3..4...7.6...
        .byte $3F,$2F,$4F,$FF,$5F,$7F,$6F,$FF ; 3.2.4...5.7.6...
        .byte $5F,$F3,$FF,$4F,$F7,$FF,$6F,$FF ; 5..3..4..7..6...
        .byte $3F,$FF,$BF,$F5,$FF,$7F,$CF,$FF ; 3...A..5..7.B...
        .byte $3F,$F5,$4F,$FF,$7F,$6F,$FF,$FF ; 3..54...7.6.....
        .byte $5F,$FF,$6F,$FF,$BF,$FF,$DF,$FF ; 5...6...A...C...
        .byte $5F,$FC,$FF,$4F,$3F,$2F,$1F,$FF ; 5..B..4.3.2.1...
        .byte $3F,$4F,$5F,$6F,$7F,$8F,$9F,$FF ; 3.4.5.6.7.8.9...
        .byte $3F,$FF,$1F,$0F,$FF,$EF,$FF,$FF ; 3...1.0...D.....
        .byte $3F,$FF,$FF,$FF,$FF,$FF,$DF,$0F ; 3...........C.0.
RunLen  .byte 2,2,2,4
RunRow  .byte 4,6,1,4
        align 256
HelpC5
        .byte $00,$00,$00,$00,$00
        .byte $4E,$CA,$4E,$48,$E8
        .byte $EE,$2A,$EE,$88,$E8
        .byte $4C,$AA,$EA,$AA,$AA
        .byte $E8,$88,$C8,$88,$EE
        .byte $E0,$80,$E0,$20,$E0
        .byte $AE,$A8,$AE,$A2,$EE
        .byte $4A,$AE,$EE,$AA,$AA
        .byte $EA,$4A,$44,$44,$44
        .byte $48,$A8,$E8,$A8,$AE
        .byte $EE,$88,$EC,$28,$EE
        .byte $EA,$4A,$44,$44,$44
        .byte $48,$A8,$E8,$A8,$AE
        .byte $EE,$88,$EC,$28,$EE
        .byte $E0,$80,$E0,$20,$E0
        .byte $4E,$CA,$4E,$48,$E8
        .byte $EE,$2A,$EE,$88,$E8
        .byte $4C,$AA,$EA,$AA,$AA
        .byte $E8,$88,$C8,$88,$EE
        .byte $E0,$80,$E0,$20,$E0
        .byte $AE,$A8,$AE,$A2,$EE
        .byte $4A,$AE,$EE,$AA,$AA
        .byte $00,$00,$00,$00,$00
        .byte $48,$A8,$E8,$A8,$AE
        .byte $EE,$88,$EC,$28,$EE
        .byte $00,$00,$00,$00,$00
        .byte $AE,$AA,$AE,$A8,$E8
        .byte $AC,$AA,$EA,$EA,$AA

; ----------------------------------------------------------------------
; The white blocks, for bank 0: a diagonal set, or one in an arc
; ----------------------------------------------------------------------
; Player 0 shows the white blocks: one, or two of a set, 16 pixels apart; P0G
; picks a picture for the lines between them. Without any it is a short note
; that bounces off. With one player missile 0 is there for a third block, or
; for the short note.
XObj    bit RD+DrumL            ; a drum level? (Drm: in the gaps between the tables)
        bvc *+5
        jsr Drm
        lda #HIDDEN
        sta WR+M0Y
        lda EchoS               ; does one hop away? It is missile 0, and with two
        bmi ObWhite             ; players it is player 0, if that is free
        and #15
        cmp #ECHONLY
        beq ObWhite
        ldy RD+Two
        beq ObEchJ
        jmp ObTwo
ObEchJ  jmp ObEcho
ObWhite lda DiagD
        cmp #$80                ; (ArcMode may be left from the last one)
        beq ObArc
        lda ArcMode
        bne ObArc
        jmp XSet
ObArc   jsr XDiag
        lda DiagY
        cmp #FIELD_H
        bcs ObShort
ObOne   lda #P_ONE              ; one block at DiagX, DiagY
ObPut   sta WR+P0G
        ldx DiagX
        dex                     ; wide players sit one pixel right
        txa
        sta WR+P0X
        lda DiagY
        sta WR+P0Y
        ldx BlRow
        bmi ObX
        jmp ObFly
ObM0X   txa
        sta WR+M0X
ObX     rts
SetEnd  lda #$80
        sta DiagD
SetHid  lda #NO_DIAG
        sta DiagY
ObShort lda #HIDDEN
        sta WR+P0Y
        lda #P_ONE
        sta WR+P0G
        ldx BlRow
        bmi ObX
        lda RowY7,x
        sta WR+P0Y
        ldx BlX
        dex
        txa
        sta WR+P0X
        ldx FlyX2               ; one player: missile 0 has the one before it
        inx
        beq ObX
        lda RD+M0Y              ; (free?)
        cmp #FIELD_H
        bcs ObShOld
        lda Frame               ; (no: they take turns)
        lsr
        bcc ObX
        lda #$37
        sta NUSIZ0
ObShOld lda RD+P0Y
        sta WR+M0Y
        bne ObM0X               ; always

; an arc ball: comes in straight, then flies out and back
XDiag   lda DiagD
        cmp #$80
        bne *+5
        jmp NoDiag
        ldy ArcMode
        cpy #M_BOUNCE
        beq *+5
        jmp DiagStr
        cmp #0
        beq ArcPast
        bmi ArcPast
        jmp InArc
; an arc ball that was missed goes on along the same curve, as fast as it was:
; behind the end of ArcX and ArcH they are straight lines, 3 pixels and 2 lines
; for 2 places. ArcUp gets bit 7 then, and ArcT counts again from 0
ArcPast ldx RD+TempoB
        lda DiagY
        cmp #FIELD_H
        bcs ArcGone
        lda ArcUp
        bmi ArcPas1
        ldy ArcT                ; not quite there yet?
        iny
        beq *+5
        jmp InArc
        sty ArcT
        sty ArcT+1
        ora #$80
        sta ArcUp
ArcPas1 lda ArcT+1
        clc
        adc ArcLo7-BEAT_MIN,x
        sta ArcT+1
        lda ArcT
        adc ArcHi7-BEAT_MIN,x
        sta ArcT
        lsr                     ; 3 pixels for 2 places, as at the end of ArcX
        adc ArcT
        eor #$FF
        sec
        adc #HIT_X
        bmi ArcGone
        cmp #2
        bcc ArcGone
        sta DiagX
        lda ArcB+1              ; the way to the row it was going to
        clc
        adc ArcDY+1
        sta ArcB+1
        lda ArcB
        adc ArcDY
        sta ArcB
        lda ArcUp
        lsr
        lda ArcT
        bcc ArcPas2
        lsr                     ; (a lower arc: three quarters)
        lsr
        eor #$FF
        sec
        adc ArcT
ArcPas2 sta Temp
        lda ArcUp
        and #2                  ; (an arc that hangs down: the other way)
        beq ArcPas3
        lda ArcB
        sec
        sbc Temp
        jmp ArcPas4
ArcPas3 lda ArcB
        clc
        adc Temp
ArcPas4 cmp #BLOCK_Y            ; back from the wall?
        bcc ArcTop
        cmp #166
        bcc ArcPasY
        cmp #220                ; (less than 0)
        bcs ArcTop
        eor #$FF                ; 2 * 165 - A
        sec
        adc #2*165-256
        bne ArcPasY             ; always
ArcTop  eor #$FF
        sec
        adc #2*BLOCK_Y
ArcPasY sta DiagY
        rts
ArcGone lda DiagD               ; it can still be caught in this step
        beq DiagHid
DiagOff lda #$80
        sta DiagD
NoDiag
DiagHid lda #NO_DIAG
        sta DiagY
        lda #80
        sta DiagX
DiagX1  rts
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
        lda RowY7,x
        sta DiagY
        rts

; A set of 1 to 3 diagonal blocks, one step apart on the same way. Each one
; that was hit flies back to the right, the way it would have gone on behind
; the paddle, but mirrored.
XSet    lda RD+DiagS
        and #3
        tax                     ; the last one
        clc
        adc DiagD
        beq SetLst
        bpl SetCome
        bmi SetOut
SetLst  lda RD+DiagS
        and HitBit7,x
        beq SetCome
SetOut  txa                     ; how far has it come?
        clc
        adc DiagD
        eor #$FF
        clc
        adc #1
        asl
        asl
        asl
        asl
        adc Sub                 ; carry is clear
        sta Temp5
        ldy #20                 ; all of them are gone?
        lda RD+DiagS
        and #$70
        beq *+4
        ldy #133
        cpy Temp5
        bcs SetCome
        jmp SetEnd
SetCome lda RD+DiagS            ; who is shown by what? See SetHow
        and #3
        beq SetHow1             ; a single one
        lda RD+DiagS
        lsr
        lsr
        lsr
        lsr
        tay
        lda RD+DiagS
        and #2
        beq SetHow2
        tya
        ora #4
        tay
SetHow2 lda SetHow,y
        cpy #4
        bcs SetHow1
        ldy RD+Two
        beq SetHow1
        cmp #$11                ; two players have no missile for it: 1 leaves,
        bne SetHow1             ; 2 comes. Both in one picture
        lda RD+DiagS
        and #$20
        cmp #1
        lda #$81
        bcc SetHow1
        lda #$01
SetHow1 sta Temp4
        lsr
        lsr
        lsr
        lsr
        and #3
        beq SetNoM
        tax
        dex
        jsr DiaPos
        bcs SetNoM
        adc #1
        sta WR+M0X
        lda DiagY
        sta WR+M0Y
SetNoM  lda Temp4
        bmi SetMid
        and #3
        tax
        lda Temp4
        and #4
        bne SetPair
SetOne  jsr DiaPos
        bcs SetHidJ
        jmp ObOne
SetHidJ jmp SetHid
; blocks X and X+1, 16 pixels apart. The left one is the first, or the
; second when they fly off
SetPair stx Temp4
        lda RD+DiagS
        and HitBit7,x
        beq SetPr1
        inx                     ; right: X, left: X+1
        stx Temp4
        dex
        bpl SetPr2
SetPr1  inx                     ; left: X, right: X+1
SetPr2  jsr DiaPos
        ldx Temp4
        bcs SetOneJ             ; only the left one is on screen
        lda DiagY
        pha
        lda DiagX
        sta WR+P0X
        jsr DiaPos
        bcs SetRgt
        pla
        sec
        sbc DiagY               ; -32 to 32 lines
        clc
        adc #32
        lsr
        tay
        lda PicTab,y
        jmp ObPut
SetRgt  pla
        sta DiagY
        lda RD+P0X
        sta DiagX
        jmp ObOne
; block 0 has just been hit and block 1 is in its last step: they are 32 lines
; and up to 16 pixels apart
SetMid  ldx #0
        jsr DiaPos
        bcs SetMid1
        sta WR+P0X
        lda DiagY
        sta WR+P0Y
        ldx #1
        jsr DiaPos
        bcs SetHidJ
        lda RD+P0Y
        sec
        sbc DiagY
        ldy #0
        cmp #32
        beq SetMid2
        ldy #5
        cmp #-32
        beq SetMid2
SetMid1 ldx #1                  ; next to a wall: only the one that comes
SetOneJ jmp SetOne
SetMid2 lda RD+P0X
        sec
        sbc DiagX
        clc
        adc #16+4               ; -16, -8, 0, 8, 16
        lsr
        lsr
        lsr
        sty Temp
        clc
        adc Temp
        tay
        lda DiagX               ; the picture starts at the left one
        clc
        adc MidX,y
        sta DiagX
        lda DiagY
        clc
        adc MidY,y
        sta DiagY
        lda MidPic,y
        jmp ObPut
MidX    .byte -16,-8,0,0,0,-16,-8,0,0,0
MidY    .byte 32,32,0,0,0,-32,-32,-32,0,0
MidPic  .byte P_UP32,P_UP8,P_DOWN0,P_DOWN8,P_DOWN32
        .byte P_DOWN32,P_DOWN8,P_DOWN0,P_UP8,P_UP32
; What shows which block. Bits 0, 1: first block of player 0, bit 2: and the one
; after it; bits 4, 5: 1 + the block of missile 0. First for 2 blocks, by who was
; hit (1 = the first one, 2 = the second), then for 3
SetHow  .byte $04,$11,$11,$04
        .byte $34,$15,$22,$34,$34,$12,$15,$34

; Where is block X of the set? DiagX (and A), DiagY; carry: not on screen.
; Temp5 = its distance from the paddle in pixels
DiaPos  txa
        clc
        adc DiagD
        beq DpPast
        bmi DpPast
        asl
        asl
        asl
        asl
        sec
        sbc Sub
        sta Temp5
        clc
        adc #HIT_X
        cmp #153
        bcs DpHid
        sta DiagX
        lda Temp5               ; it moves 2 lines per pixel
        asl
        sta Temp
        lda #0
        rol
        sta Temp2
        bpl DpLine              ; always
DpHid   sec
        rts
DpPast  eor #$FF
        clc
        adc #1
        asl
        asl
        asl
        asl
        clc
        adc Sub
        sta Temp5
        lda RD+DiagS
        and HitBit7,x
        bne DpBack
        lda #HIT_X              ; missed: straight on
        sec
        sbc Temp5
        bcc DpHid
        beq DpHid
        bcs DpX
DpBack  lda Temp5
        clc
        adc #HIT_X
        bcs DpHid
        cmp #153
        bcs DpHid
DpX     sta DiagX
        lda Temp5
        asl
        sta Temp
        lda #0
        rol
        sta Temp2
        lda #0
        sec
        sbc Temp
        sta Temp
        lda #0
        sbc Temp2
        sta Temp2
DpLine  lda DiagRow             ; from the line of its row
        and #15
        tay
        lda RowY7,y
        sec
        sbc #BLOCK_Y
        bit DiagRow
        bpl DpUp
        eor #$FF
        sec
        adc #160
DpUp    clc
        adc Temp
        sta Temp
        bcc DpFold
        inc Temp2
DpFold  lda Temp2               ; back from the walls: the way repeats every
        bpl DpFold1             ; 320 lines
        lda Temp
        clc
        adc #64
        sta Temp
        lda Temp2
        adc #1
        sta Temp2
        jmp DpFold
DpFold1 beq DpFold3
        lda Temp
        sec
        sbc #64
        bcs DpFold2
        eor #$FF
        adc #1                  ; 320 - line
        bcc DpSide
DpFold2 sta Temp
DpFold3 lda Temp
        cmp #161
        bcc DpSide
        eor #$FF
        sec
        adc #64
DpSide  bit DiagRow
        bpl DpSet
        eor #$FF
        sec
        adc #160
DpSet   clc
        adc #BLOCK_Y
        sta DiagY
        lda DiagX
        clc
        rts
; the picture for a second block that is -32 to 32 lines lower, by half of it
PicTab    .byte P_UP32,P_UP32,P_UP32,P_UP21,P_UP21,P_UP21
        .byte P_UP21,P_UP21,P_UP21,P_UP11,P_UP11,P_UP11
        .byte P_UP11,P_UP11,P_SIDE,P_SIDE,P_SIDE,P_SIDE
        .byte P_SIDE,P_DOWN11,P_DOWN11,P_DOWN11,P_DOWN11,P_DOWN11
        .byte P_DOWN11,P_DOWN21,P_DOWN21,P_DOWN21,P_DOWN21,P_DOWN21
        .byte P_DOWN32,P_DOWN32,P_DOWN32

; In its arc: a table gives the way out and back, another the height,
; added to a steady move from the old row to the new one.
InArc   ldx RD+TempoB
        lda ArcT+1
        clc
        adc ArcLo7-BEAT_MIN,x
        sta ArcT+1
        lda ArcT
        adc ArcHi7-BEAT_MIN,x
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
        jmp ArcSetY
ArcDown clc
        adc ArcB
ArcSetY sta DiagY
        rts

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
; the block of a note that echoes: it hops on as fast as it came, 3 steps for
; each hop, so it lands with the echo. Each hop is lower and the block narrower
ObEcho  ldx BBar                ; (no steps are counted in the closing bars)
        cpx #8
        bcs ObEchEn
        lda EchoS
        and #$F0
        clc
        adc Sub
        ldy RD+Two              ; two scores: the step is counted a frame later
        bpl ObEch1
        ldy Phase
        bne ObEch1
        adc #16
ObEch1  tax                     ; pixels from the paddle
        ldy #0
ObEch2  cmp #48
        bcc ObEch3
        sbc #48
        iny
        bne ObEch2              ; always
ObEch3  sta Temp
        txa
        clc
        adc EchDx,y
        sta Temp5
        ldx RD+Two              ; (two players: player 0, always 8 pixels)
        bne *+7
        lda EchSiz,y
        sta NUSIZ0
        lda Temp
        lsr
        tax
        lda EchHop,x
        dey
        bmi ObEch4
        lsr
        dey
        bmi ObEch4
        lsr
ObEch4  sta Temp
        lda EchoS
        and #15
        tax
        lda RowY7,x
        cpx #ROWS-2             ; the top two rows: downwards
        bcs ObEch5
        sbc Temp                ; carry is clear: a line higher
        jmp ObEch6
ObEch5  clc
        adc Temp
ObEch6  ldx RD+Two
        bne ObEch7
        sta WR+M0Y
        ldx Temp5
        inx
        jsr ObM0X
        jmp ObWhite
ObEch7  sta WR+P0Y
        ldx Temp5
        jmp ObP0
ObEchEn lda #NONE
        sta EchoS
        jmp ObWhite
EchDx   .byte HIT_X,HIT_X+2,HIT_X+4
EchSiz  .byte $37,$27,$17       ; missile 0: 8, 4 and 2 pixels wide
EchHop  .byte 1,4,7,9,11,13,14,15,16,17,18,18,18,18,17,16,15,14,13,11,9,7,4,1
RowY7   ROW_LINES
HitBit7 .byte $10,$20,$40,$40,$40
        ARC_SPEED 7
        echo "Bank 7 left:", STUBS7-*
        BANK_ENDS 7
