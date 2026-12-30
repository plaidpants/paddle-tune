# Beats and drums

[Back to How it works](README.md)

The game has 10 grooves with six patterns each. Groove number = 3 × (level − 1) + the 3rd digit of the code, last digit of the result.

## The 10 grooves

In the third column an x is a step where a block may arrive, so the tune sways like the beat. Tempo is in frames per beat: more is slower.

| No. | Groove | Blocks may arrive on | Tempo | In a bridge it becomes | One-note bass | Slow opener | Accents in threes | Staccato |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | Pop | `xxxxxxxxxxxxxxxx` | As the level | Disco | Yes | Yes | Yes | Yes |
| 1 | Samba | `x..x..x.x..x..x.` | As the level | Bossa | Yes | Yes | No | Yes |
| 2 | Disco | `x...x.x.x...x.x.` | As the level | House | Yes | Yes | Yes | Yes |
| 3 | Waltz | `x.x.x.x.x.x.` | As the level | Waltz | No | No | No | Yes |
| 4 | Habanera | `x..xx.x.x..xx.x.` | 1 slower | Dembow | No | Yes | No | Yes |
| 5 | Bossa | `x..x..x...x..x..` | As the level | Samba | No | No | No | No |
| 6 | Slow 12/8 | `x..x.xx..x.x` | 1 slower | Ballad | No | No | No | No |
| 7 | House | `x.x.x.x.x.x.x.x.` | 1 faster | Disco | Yes | Yes | Yes | Yes |
| 8 | Ballad 12/8 | `x..x..x..x.x` | 2 slower | Slow 12/8 | No | No | No | No |
| 9 | Dembow | `x..x..x.x..x..x.` | 1 slower | Habanera | Yes | Yes | No | Yes |

A drum level needs 16 steps, so there the waltz and the 12/8 grooves become samba.

## Which pattern plays when

The multiplier (×1 to ×4) picks the pattern. Two numbers mean that bars take turns.

| Multiplier | Verse and bridge | Chorus |
| --- | --- | --- |
| ×1 | Thin | Main 2, Full |
| ×2 | Main | Main 2, Full |
| ×3 | Main | Full |
| ×4 | Main | Full, Full 2 |

- The fill replaces the second half of the bar before a chorus, and the last beat of the bar before a verse.
- With two colors the beat is thin in every part, because player 2 has the drums.
- A crash marks the start of each verse.

## The patterns

One letter is one step. The upper line is drums, the lower line bass: 1 deep note, 2 second note, 3 high note (see [Scales and keyboards](scales-and-keyboards.md)).

`K` kick, `S` snare, `h` hat, `o` open hat, `c` clap, `r` rim, `T` `M` `L` high, middle and low tom, `N` long snare.

```text
           Thin              Main              Main 2            Full              Full 2            Fill
Pop        K...h...S...h...  K.h.S.h.K.h.S.h.  K.h.S.h.K.KhS.h.  K.hhS.hKK.hhS.h.  K.hhS.hKKKhhS.o.  K.h.S.S.TTMMLLNS
           1.....1.1.......  1...1.1.1.1.2...  1...1.1.1.1.2.2.  1.1.2.1.1.1.2.3.  1.1.2.1.1.1.2.3.  1...1.1.1...2...

Samba      K..r..K...r.....  K.hr.hK.K.hr.hK.  K.hrShK.K.hrShr.  KhhrShKhKhhrShrh  KhhrShKhKhhrSrro  K.hrShK.TTMMLLNc
           1.....2.1.....2.  1.....2.1.....3.  1..1..2.1..1..3.  1..1..2.1..1.23.  1..3..2.1..1.23.  1.....2.1.......

Disco      K...S...K...S...  K.o.S.o.K.o.S.o.  K.o.ShohK.o.S.oh  KhohShohKhohShoh  KhohSKohKhohSKoh  K.o.S.o.K.S.TMLN
           1...1...1...1...  1.3.1.3.1.3.1.3.  1.3.1.3.2.3.1.3.  1.3.1.321.3.1.32  1.3.113.1.3.223.  1.3.1.3.1...2...

Waltz      K...h...h...      K...h.h.h...      K..hS.h.S...      K.h.S.h.S.hh      K.hhS.K.S.h.      K...S.S.TMLN
           1...........      1...2...2...      1...2...3...      1.1.2.3.2.1.      1...3.2.3...      1...2...1...

Habanera   K..r..r.K..r..r.  K..rS.r.K..rS.r.  K.hrS.rhK.hrS.rh  KhhrShrhKhhrShrh  KhhrShKhKhhrSKro  K..rS.r.TTMMLLNS
           1..1..2.1..1..2.  1..1..2.1..1..3.  1..12.2.1..12.3.  1..12.3.1..12.3.  1..12.321..11.3.  1..1..2.1.......

Bossa      r..r..r...r..r..  K.hrh.r.K.r.hr..  K.hrh.rhK.rhhr.h  KhhrhhrKKhrhhrhK  KhrhhrhKKhhrhrhK  K.hrh.r.TTMMLLc.
           1.....2.2.....1.  1..12..22..11...  1..12..22..11.3.  1..12.322..11.3.  1..12.322..13.1.  1..12..22.......

Slow 12/8  K..h..S..h..      K.hh.hS.hh.h      K.hh.KS.hh.h      KhhhhKShhKhh      KhhhhKShKKhh      K.hh.hSTTMLN
           1.....1.....      1.....2..1..      1....12...3.      1..3.12..13.      1.23..2.11.3      1.....1.....

House      K...h...K...h...  K.h.K.h.K.h.K.h.  K.o.c.o.K.o.c.o.  KhohchohKhohchoh  KhohchohKKohchhK  K.K.K.K.KKKKSSSN
           ..1...1...1...1.  ..1...1...1...1.  ..11..1...11..2.  .11..11..11..23.  .11..13..11..32.  ..1...1.1...2...

Ballad     K..h..S..h..      K..h.hS..h.h      K..h.hS.Kh.h      K.hh.hS.hh.h      K.hh.KS.Kh.o      K..h.hTTMMLN
12/8       1........1..      1.....1..2..      1..2..1..3..      1..2..1..3.2      1..2.31..3.2      1.....1.....

Dembow     K...K..S....K..S  K..SK.S.K..SK.S.  Kh.SKhShKh.SKhSh  KhhSKhSKKhhSKhSh  KhhSKcShKhKSKhcS  K..SK.S.TTTSMMLN
           1.......1.......  1..1....1..2....  1..1..2.1..2..3.  1..12.2.1..12.3.  1..13.2.1..12.3.  1..1....1.......
```

A pop song with a slow opener has two bars of its own, `K..Kc.h...Khc.h.` and `K.hKc.h.h.K.cTML`.

The one-note bass plays on steps 0, 3, 6, 8, 11 and 14 (counting from 0), louder on 0 and 8. In the fourth bar the last one jumps up an octave.

## The drums

A drum is a short list of settings, one for each frame (a 60th of a second).

| Drum | Frames | Used by |
| --- | --- | --- |
| Kick, snare (short) | 4, 5 | Backing |
| Kick, snare (long) | 9, 10 | Fills, count-in, drum levels |
| Hat, open hat | 2, 12 | Backing; the open hat in drum levels too |
| Louder hat | 4 | Drum levels, for your blocks |
| Clap | 11 | Backing, electronic kit |
| Rim | 3 | Backing, hand drums |
| High, middle, low tom | 11 each | Fills, drum levels |
| Bell | 16 | Drum levels |
| Crash | 25 | Start of a part, end of a drum level |
| Low conga, high conga, slap | 8, 6, 4 | Hand drums |
| Zap kick, zap tom, buzz, tick | 7, 7, 6, 2 | Electronic kit |

## Drum levels

Each row is a drum. Kick and snare sit next to each other, twice, because a row can’t be used again at once.

| Row, from the bottom | Normal kit | Hand drums | Electronic | Three against four |
| --- | --- | --- | --- | --- |
| 1 | Low tom | Low conga | Zap kick | Low tom |
| 2 | High tom | High conga | Zap tom | Middle tom |
| 3 | Hat | Rim | Tick | High tom |
| 4 | Kick | Low conga | Zap kick | High conga |
| 5 | Snare | Slap | Buzz | Bell |
| 6 | Kick | Low conga | Zap kick | Not used |
| 7 | Snare | Slap | Buzz | Not used |
| 8 | Hat | Bell | Tick | Not used |
| 9 | Open hat | Rim | Open hat | Not used |
| 10 | Bell | Bell | Clap | Not used |
| 11 | Crash | Crash | Crash | Not used |

The patterns, written with the row numbers above. `T` stands for row 10, and `x2` for two quick hits.

| Pattern | Steps 1 to 8 | Steps 9 to 16 | Used |
| --- | --- | --- | --- |
| 1 | `4 . . . 5 . . .` | `6 . . . 7 . . .` | Levels 5 to 15 |
| 2 | `4 . . . 5 . 3 .` | `6 . . . 7 . 8 .` | Levels 5 to 15 |
| 3 | `4 . . . 5 . . .` | `6 . 8 . 7 . . .` | Levels 5 to 15 |
| 4 | `6 . . 4 . . 5 .` | `. . 8 . 7 . . .` | Levels 5 to 15 |
| 5 | `4 . 3 . 5 . . .` | `6 . 8 . 7 . . .` | Level 20 on |
| 6 | `6 . . 4 . . 5 .` | `. 8 . . 7 . . .` | Level 20 on |
| 7 | `4 . . . 5x2 . . 6` | `. . 8 . 7x2 . . .` | Level 20 on |
| 8 | `4 . . 6 5 . . .` | `8 . 7 . . . . .` | Level 20 on |
| Fill 1 | `6 . . . 7 . . .` | `5x2 . . . 2x2 . . .` | Every fourth bar |
| Fill 2 | `6 . . 7x2 . . 5 .` | `4 . 3 . 2 . . .` | Every fourth bar |
| Fill 3 | `4 . 5 . 6 . 7 .` | `8 . 9 . T . . .` | Every fourth bar |
| Fill 4 | `4 . . . 2 . 1 .` | `. . 5x4 . . . . .` | Every fourth bar |
| Break | `4 . . . . . . .` | `. . . . 2x2 . 1 .` | Level 5, bar 4 |

The code picks one pattern for the first half of a bar and one for the second.
