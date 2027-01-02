# How the Paddle Tune music machine works

## In short

Every song is worked out from a six-digit code while you play; apart from three reward songs, no tune is stored in the game. A composer picks the notes and sends them to you as blocks, and a backing track plays drums and bass underneath. Both follow the same chords, groove and clock, which is why the notes you hit fit.

```mermaid
flowchart TD
  C["<b>Song code</b><br>Level and four digits. Picks the scale, keyboard,<br>groove, chords, tune and special effects"]
  C --> P["<b>Composer</b><br>Picks a rhythm, a note and a kind of block,<br>9 steps before the note is due"]
  P --> B["<b>Block on the screen</b><br>Its height and color are its note.<br>It reaches the paddle on the beat"]
  B --> H["<b>Your paddle touches it</b><br>A miss leaves a silent hole in the tune"]
  H --> V1["<b>First voice: the tune</b><br>Loudness, length, slides and echo<br>are decided at the hit"]
  C --> G["<b>Backing track</b><br>The drum and bass pattern of the groove,<br>one step at a time"]
  G --> V2["<b>Second voice: drums and bass</b><br>A drum hides the bass for a moment"]
```

One clock drives everything: music, blocks and backing count the same steps.

Everything here describes version 61. The full lists are in [Scales and keyboards](scales-and-keyboards.md), [Beats and drums](beats-and-drums.md) and [Waves and levels](waves-and-levels.md).

| Word | What it means in this game |
| --- | --- |
| Step | The smallest unit of time, a sixteenth note. A normal block moves 16 pixels in one step. |
| Beat, bar | A beat is 4 steps, or 3 in the two 12/8 grooves. A bar is 16 steps, or 12 in the waltz and the 12/8 grooves. |
| Scale | The set of notes a song may use. |
| Row | One of the 11 heights on the screen. Each row is one note of the scale, low at the bottom. |
| Keyboard | Which 11 notes sit on the 11 rows. Each scale has two. |
| Key note | The home note, where a tune sounds finished. |
| Chord | Notes that sound good together. Each bar has one, and the tune leans on its notes. |
| Groove | The style of the beat, such as pop or bossa. It also decides on which steps a block may arrive. |
| Wave | The kind of blocks that come for four bars. |

## How a song is built

A song is a verse and a chorus, four bars each, played twice. From level 7 a third round is added, and its verse is a bridge.

| Part | Bars | Blocks | Backing |
| --- | --- | --- | --- |
| Count-in | 2 beats | None yet | Two kicks |
| Verse | 4 | Fewer notes: rows of 3 or 4 become 2 and 1. The fourth bar has only single notes. | Thin beat, soft, growing louder into the chorus |
| Chorus | 4 | Its own tune, chords and wave. It starts on the first beat and comes back the same each time. | Full beat, loud |
| Second verse | 4 | The same tune with another kind of block, or the first verse upside down | As the first verse |
| Bridge, from level 7 | 4 | A tune of its own | A related groove, the softest part. In major and mixolydian songs the chords circle around a darker home note. |
| Closing | 2 | Four notes that walk down to the key note, then one of four endings | Drums and bass lead home, then a run of six notes |

Inside a part the bars go A, A, B, A: the same rhythm and tune shape comes back, fitted to the chord of each bar.

### What each digit of the song code does

The first two digits are the level. The other four are below.

| Digit | What it decides |
| --- | --- |
| Level (two digits) | Tempo, paddle size, the waves, how many parts. It also shifts the scale and the groove, so they change from level to level. |
| 1st | 5 to 9: notes echo in the verses. 0 to 4: the chorus has accents in threes, from level 3 on, with a pop, disco or house groove. Odd: the verses also have a one-note bass, with a pop, samba, disco, house or dembow groove. |
| 2nd | Even or odd: the scale’s first or second keyboard. Odd also gives a slow opener (two bars of just the beat) from level 2 on, with a pop, samba, disco, habanera, house or dembow groove. |
| 3rd | The groove: 3 × (level − 1) + this digit. The last digit of the result is the groove’s number. |
| 4th | The scale: (level − 1) + this digit, last digit of the result. From level 2 on: 2, 3, 6 or 7 gives a first verse with few notes, and 4 to 7 a second verse that is the first one upside down. |
| All four | The tune, the rhythm and the order of the chords in each part. |

Level and 4th digit together also place the staccato (clipped notes). Divide (level − 1) + the 4th digit by 4 and take what is left over:

- **0:** in the third bar of the verse
- **1:** in the first bar of the chorus
- **2:** in the third bar of the chorus
- **3:** nowhere

The bossa, slow 12/8 and ballad grooves never have staccato.

Example, 022174: level 2. The 4th digit gives scale 1 + 4 = 5, A minor with 5 notes. The 3rd gives groove 3 + 7 = 10, so 0, pop. The 2nd is odd, so the second keyboard and a slow opener. The song also has a mirrored second verse, and staccato in the first bar of the chorus. The 1st digit is 2, so nothing echoes.

To hear the 1st digit at work, try 075040 and 096120 (echo), or 032446 and 061329 (accents in threes).

### Effects that are tied together

Because several effects read the same digit, some combinations can never happen.

- **Echo or accents, never both.** The 1st digit gives a song one or the other. Either can come with any scale.
- **The slow opener needs the second keyboard.** A song on a scale’s first keyboard never has one.
- **Second keyboards come on every other level.** The next level adds 37 to the first two digits, which turns the 2nd digit from odd to even or back.
- **Staccato goes with the scale.** Scales with an even number have it in a third bar. Scales with an odd number have it in the first bar of the chorus or not at all.

Of all codes on a level from 3 up, 50% echo, 40% have few notes, 40% a mirrored verse, 30% a slow opener, 25% a one-note bass and 15% accents in threes. Drum levels have none of these, and two-color levels only the one-note bass.

## How a note is chosen

The composer works 9 steps ahead of what you hear and answers the same questions for every note.

1. **May a block arrive on this step?** The groove says yes or no. If no, the note waits for the next step that is allowed. This is what makes a bossa tune sway like the bossa beat.
2. **What rhythm and what kind of block?** The wave offers 8 small rhythms and one is drawn. The same draw comes back in the bars that repeat.
3. **How far does the tune move?** Up or down by 1 to 3 rows when there is time, 1 or 2 rows after a short gap, and only 1 row right after quick notes, so that the paddle can reach it.
4. **Which row fits the chord?** The note moves to the nearest row of the bar’s chord, up to 2 rows away. If none is free it takes another note of the scale.
5. **Is the row free?** Each row holds one block at a time. A row that is still in use is skipped, which is why the same code can differ by a note or two.

In a verse with few notes the tune keeps to four rows next to each other, and rests when none of them is free. In a mirrored verse every step up becomes a step down.

### Chords

Each scale has four chords, one per bar. Chord 1 is home. Each verse, chorus and bridge gets one of these orders:

| Order | In C major | Used for |
| --- | --- | --- |
| 1, 2, 3, 4 | C, Am, F, G | Any part |
| 2, 3, 1, 4 | Am, F, C, G | Any part |
| 1, 4, 2, 3 | C, G, Am, F | Any part |
| 3, 4, 2, 1 | F, G, Am, C | Any part |
| 2, 3, 2, 4 | Am, F, Am, G | The darker bridge only |

The last bar before the closing always takes chord 3, so that a song ends 3, 4, 1 (F, G, C in C major).

### Low and high parts

Ten of the 20 keyboards are split into a low and a high part, and the low part plays differently:

- **Bass keyboards (6):** the low part gets single notes on the first beat and the middle of the bar. The tune stays in the high part.
- **Answer keyboards (4):** both parts have a tune and take turns within the bar. The low one answers in the second half, or plays the start and the end of the bar when the split is near the top.

The tune only changes parts when there is time to move the paddle.

## How the music becomes blocks

A block’s row is its note and its distance from the paddle is the time until that note. Every kind of block is a rhythm that you can see, so no block ever arrives off the grid.

| Block | How it moves | What it is in the music |
| --- | --- | --- |
| Single | Straight in, 16 pixels a step | One note |
| 2 to 4 in a row | One step apart, bouncing off one by one | The same note, repeated on quick steps |
| Long | The paddle takes it in while the note sounds; the last piece bounces off | A held note. It sounds once more at the end, 1 to 4 steps later, placed on a beat or halfway between two. |
| Bending | Two long blocks, the second one row up or down | One held note that glides to the next. Only where the chip can slide between the two notes, and only into a note of the chord. |
| Chord | 2 to 4 long blocks together, up to 6 rows apart | The notes you catch run up, down or both ways, at one of four speeds. One voice can’t play them at once. |
| Wide, splits | Hit it and 2 or 3 parts fly out, then come back | The first note, then the parts as notes 8, 12 and 16 steps later (8 and 12 for two parts) |
| Arc | Flies out in an arc when hit and returns to another row, once or twice | A note that is answered 8 steps later by another one |
| Diagonal | At 45 degrees, bouncing off the walls. Singles or sets of 2 or 3. | A set plays one note 2 or 3 times, one step apart |
| Fast | 32 pixels a step | One note, or two that are 2 steps apart |
| Diving | Glides in, almost stops, then dives | The same |
| Marching | Surges forward on every beat | The same |
| Formation | Four blocks fly in, sway back, come on | Four neighboring notes of the scale, 2 steps apart, in one of 8 orders |
| Double-wide | Like a single | The loud note of the accents in threes |
| Hopping away | A block you already hit, smaller with each hop | The echo of that note. It lands exactly when the echo sounds. |

### Which blocks follow the chord

Most notes are moved to a note of the bar’s chord. These are not, so they add notes of the scale that rub a little against the chord:

- **Parts of a split block** go to free rows on either side of the block. That is about where there is room, not about the chord.
- **An arc block’s returns** follow a fixed list of rows. From the bottom row up, it returns to rows 3, 5, 6, 2, 2, 4, 4, 6, 6, 8, 8.
- **Formations** take four rows side by side.
- **The note right after quick notes** stays next to the last row.

### The screen decides some of the music

- A long note is followed by a pause, so you have time to move on.
- The last steps of each four-bar part stay empty, so you can reach the start of the next.
- Only one arc block or set of diagonals is out at a time, because one hardware object draws them. If a second is due, it becomes a single block.
- While an arc block is away, at most one other note comes, and none at the moment it returns.
- The paddle grows about 9 steps before a chord comes into view.

## How a hit sounds

The pitch is fixed when the block is launched. How it sounds is decided when you hit it, from the place in the song.

| Style | When | What you hear |
| --- | --- | --- |
| Plain | Most notes | Fades in about half a second, or three quarters of a second in the soft bars of a verse |
| Low note | C4 and below | A tiny gap, a clear start, then a soft ring, so that low notes don’t blur |
| Slur | Soft bars, off the beat, close in pitch to the last note, never two in a row | Glides over from the last note instead of starting anew |
| Slide | A long note on the first beat of a loud bar | Starts a little low and slides up |
| Staccato | One bar in eight, when another note follows closely | Clipped short. The last one of the group rings. |
| Echo | Verses of half of the songs, when the next steps are free | Comes back after 3 and 6 steps, much softer |
| Accent | Chorus with accents in threes | Steps 0, 6 and 12 are loud and ring; the notes between are softer and shorter |

### Loud and soft

Volumes go up to 15. The first two steps of a bar are 1 louder, and a bridge is 1 softer than a verse. Drums are given as a share of their full volume.

| Part | Your notes | Drums | Bass |
| --- | --- | --- | --- |
| Verse, bar 1 | 11, then 10 | Half, then three eighths | 7, then 5 |
| Verse, bars 2 and 3 | 10 | Three eighths (bridge: a quarter) | 5 |
| Verse, bar 4 | 11, then 12 | Half | 7 |
| Chorus, bars 1 to 3 | 13 | Three quarters | 7 |
| Chorus, bar 4 | 12, then 11 | Three quarters, then half | 7 |

Playing well fills out the beat: the multiplier picks a busier drum pattern. [Beats and drums](beats-and-drums.md) lists which.

The one-note bass can also be seen: the walls pulse with it, except when two players have a score each.

## Special levels

### Two colors

With two players, levels 3, 6, 9 and so on have blocks in two colors. Player 1’s blocks play the tune. Player 2’s play drums: a kick or snare on the beat, the drum of the row elsewhere. The backing beat stays thin to leave room.

On other levels two players get extra notes. With a shared score they fall off the beat, in the half of the screen that the tune is not in. With separate scores they arrive together with a note of the tune, on the first beat of a bar at first and more often from level 4 and level 10.

### All drums

Levels 5, 10, 15 and so on have no scale, bass, chords or long notes. Each row is a drum. The parts are A, B, A and a fill, and the code picks a pattern for each half of a bar.

| Level | Idea in the first four bars | Drums |
| --- | --- | --- |
| 5, 25, 45 | Kicks alone, then snares join, then everything, then a break | Normal kit |
| 10, 30, 50 | Just the beat | Hand drums |
| 15, 35, 55 | Call and answer: the backing plays a bar, you play it back | Electronic |
| 20, 40, 60 | Three against four: a kick every 4 steps, your block every 3 | Toms, conga and bell, then the normal kit |

### Endings

The closing tune ends in one of four ways, never the same twice running. Each is followed by six notes with blocks flying off, then the graph, where every lit row plays its own note.

| Ending | Tempo | The run |
| --- | --- | --- |
| Long note | Slows down | Upwards |
| One short note | Steady | Upwards, at once |
| Four quick notes | Slows down a little | Downwards |
| Big chord | Slows down | Upwards |

Drum levels and two-color levels end on the long note instead of the chord. On a drum level the last note is a crash.

### Losing

When a miss costs more energy than is left, the song stops and the screen turns dark red. All 11 rows light up from the top down, one every 8 frames, and each plays its own note. So you hear the song’s whole keyboard fall from its highest note to its lowest in about a second and a half. On a drum level you hear its drums instead. The finished red picture stays for two more seconds, and then comes the final score.

A full bar is 16 energy. A hit gives 1 back, and the price of a miss depends on how soon it follows the last one:

| Miss | Levels 1 to 50 | From level 51 |
| --- | --- | --- |
| On its own | 2 | 3 |
| Within 32 frames (half a second) of another miss | 1 | 1 |

So one fast group of notes can’t empty a full bar. With misses further apart and no hit between them, the ninth one ends the game, or the sixth from level 51. When two players have a score each, the lower price also needs that player to have hit nothing in between.

### Reward songs

After levels 20, 50 and 99 the picture fades to black and the game plays a song by itself, for about 3 minutes. Level 99 comes again and again, with its song each time. These songs are written out, so they don’t depend on the song code and the composer has no part in them. A paddle button ends one early.

Each song has its own tune for the verse, the chorus and the bridge, four bars long with one chord per bar. One voice plays both the tune and the chord: between the notes of the tune it runs through the notes of the chord. That makes up to eight notes to a beat, far too many to play. The chord notes follow one of four patterns, which changes every four bars:

1. Up and back down
2. A zigzag that climbs
3. Falling notes, each one followed by the same low note
4. Groups of three falling notes, which shift against the beat

Each note of the tune and the chord starts after one silent frame, so that quick notes stay apart. It fades three times as fast when a chord note follows in the next step. Otherwise it rings.

| After level | Speed | Verse chords | Chorus chords | Bridge chords |
| --- | --- | --- | --- | --- |
| 20 | 112 beats a minute | Am, F, C, G | F, C, G, Am | Dm, Am, Dm, Em |
| 50 | 112 beats a minute | C, G, Am, F | F, G, Am, C | Am, Em, F, G |
| 99 | 150 beats a minute | Am, Am, F, G | Am, G, F, Em | Dm, F, Am, Em |

| After level | How it starts | Order of the parts, with their bars |
| --- | --- | --- |
| 20 | Chords and bass | Verse 20, chorus 8, verse 8, chorus 8, bridge 16, chorus 8, verse 8, chorus 8 |
| 50 | Tune and bass | Verse 12, chorus 8, verse 8, chorus 8, bridge 16, chorus 8, verse 8, chorus 8, verse 8 |
| 99 | Drums and bass | Verse 16, chorus 8, verse 8, chorus 8, bridge 20, verse 8, chorus 8, bridge 8, verse 12, chorus 8, verse 4, chorus 4 |

Every four bars the song also picks what is heard and one of eight drum patterns. It can be the tune alone, the tune with a soft repeat, the chord alone, both together, or only drums and bass. This is how quiet parts and build-ups are made. The fourth bar of a drum pattern is different and works as a fill. A drum roll closes the long bridge. At the very end, one run goes up through all eight notes of the chord.

A reward song is a little different each time. The tune, the chords, the drums and the order of the parts stay. These change:

- **The runs:** the four patterns come in another order, and in half of the plays they are upside down.
- **The answers:** in some parts a note of the chord answers the tune, in place of its soft repeat.
- **The colors:** they start from another place.

The picture is made by the music. Each note lights up its row and sends a block from the middle to both sides, with low notes at the bottom. In a bridge the blocks move from the sides to the middle. The three rows below belong to the bass, the snare and hi-hat, and the kick and tom. The colors roll through the rows and change with the parts.

To hear one at once, hold SELECT on the title screen and press RESET. The level number shown there picks the song: 2, 3 or 4 plays the one after level 20, 50 or 99. The demo versions of the game don’t have these songs.

### Help after misses

After two misses in a row the backing gets much softer, on every level, so that you hear your own notes. The drums drop to a quarter of their full volume and the bass to 3. After two hits the bass comes back to 5, and after four hits in a row all is as before. On drum levels the drums stay as loud as they are, because you may have to listen to them.

On levels 1 to 11, two misses in a row also slow blocks and music together, until you hit four in a row. The most is 6 frames a beat on level 1 and 1 frame on levels 10 and 11.

A miss also turns the walls red for a moment, except when two players have a score each.

## The shield

Pressing your paddle’s button during a song puts up a shield for 10 steps, two and a half beats. Every block that arrives bounces off and plays its note, so the tune has no holes, but it gives no points or energy.

A shield costs 4 of 16 energy. Nothing happens during the count-in or with too little energy.

## What limits the machine

- **Two voices.** The tune has one and drums and bass share the other. So a chord is played as a quick run, and an echo only sounds where the tune has a gap.
- **One block per row.** A note can only come again when its row is free, about 12 steps later. Repeated notes are therefore sets, not separate blocks.
- **Few exact pitches.** The scales are built from the 34 notes the chip plays nearly in tune.
- **Little room.** The composer’s bank has 9 bytes left, the other banks 1 to 77, and the extra memory on the cartridge is full.

## Things worth a second look

Two things in the code stand out. Neither is a crash.

1. **The wave lists of levels 5 and 10 are never used**, because those are drum levels. That is 8 bytes.
2. **A test for longer notes does nothing.** Version 46 gave low notes a sound of their own, and since then the test that lets one waveform ring longer in loud bars never finds a note. That is a few more bytes.

## Where to find it in the source

All names are labels in `game.asm`.

| Part | Bank | Labels |
| --- | --- | --- |
| Clock, backing track, sound chip | 1 | `Clock`, `Backing`, `Sound` |
| Pitches of the 20 keyboards | 1 | `ScaleF`, `BassF` |
| Drum sounds | 1 | `DrCV`, `DrF` |
| Composer: rhythm, note, launch | 3 | `Compose`, `NewCell`, `NextNote` |
| Rhythms and waves | 3 | `Cell1`, `Cell2`, `CellPick`, `WaveTab`, `NewWave` |
| Chords | 3 | `ChordTab`, `Progs3`, `CHORD_SUB` |
| Splits of the keyboards, darker bridge | 3 | `SplT` |
| Where a groove lets blocks arrive | 3 | `MaskLo`, `MaskHi` |
| Chord blocks, formations | 3 | `FindMid`, `LateFrm` |
| Which effects a song has | 4 | `XStart` |
| Loudness, slurs, staccato, echo, accents | 4 | `XNote`, `LoudV` |
| Split blocks, arc blocks, chord runs | 4 | `XSplit`, `XArc`, `XArp` |
| Drum patterns and bass of the grooves | 6 | `Grooves`, `GrvPick`, `BassT1` to `BassT3` |
| Song code to scale and groove | 6 | `XSeed`, `SeedSet` |
| Tempo | 6 | `Drift`, `DrfMiss`, `WaveTmp` |
| Drum levels | 7 | `Drm`, `DrmPats` |
| Shield | 4, 6 | `XShld`, `ShPay` (4), `ShUp6` (6) |
| Reward songs | 3, 4, 5, 6 | `ShTune` (3), `ShSet`, `ShowPic` (4), `ShSeq` (5), `ShFrame` (6). The music itself sits in unused bits of two picture tables, `Sparks` and `MaskOn` (5). |

The scales, keyboards and grooves are easier to read and change in `tester/music.py`, which makes the tables for the source.
