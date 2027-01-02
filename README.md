# Paddle Tune

`game.bin` is the ROM (NTSC, 32K with 128 bytes of extra RAM, cartridge type F4SC). `demo2.bin` is the same game playing two-player by itself, `demo.bin` one-player. `game.asm` is the source.

A paddle music game for the Atari 2600, inspired by Bit.Trip Beat. Blocks fly in from the right, and every
one you hit plays a note. The game composes a new song each time and launches the blocks to land on the beat.

[How the music machine works](docs/README.md) explains how a song is made from its code: scales, chords, beats, blocks and levels.

| | |
|---|---|
| ![Title screen](screenshots/title.png) | ![One player](screenshots/one-player.png) |
| ![Bending block](screenshots/bending-block.png) | ![Quick notes](screenshots/quick-notes.png) |
| ![Two players, a score each](screenshots/two-players.png) | ![Two-color level](screenshots/two-colors.png) |

## Controls
Plug the paddles into either port. The game follows the pair whose button is pressed on the title screen (also on the
final score or in the demo), so with paddles in both ports the ones that start the game play it; there
are never more than two players. In Stella, open `game.bin`; it detects the paddles by itself.

| What | Console | Stella |
|---|---|---|
| Start, one player | first paddle's button | click or Space |
| Start, two players | second paddle's button | 4 key |
| During a song: force shield | your paddle's button | click or Space; player 2: 4 key |
| During a two-player game: take over from the computer | second paddle's button | 4 key |
| Give player 2 back to the computer | SELECT | F1 |
| Level to start at, 1 to 20 (on the title) | SELECT | F1 |
| Back to the title | RESET | F2 |
| Listen to a reward song (on the title) | hold SELECT, press RESET | hold F1, press F2 |
| Two players, a score each (versus) | TV TYPE on COLOR | F3 |
| Two players, one score (team) | TV TYPE on B/W | F4 |
| Player 1's paddle: normal / reversed | left DIFFICULTY on B / A | F6 / F5 |
| Player 2's paddle: normal / reversed | right DIFFICULTY on A / B | see below |

Player 2's switch is the other way round, because Stella's arrow keys turn the second paddle
the opposite way: there F8 (B, the normal setting) makes the up key go up, F7 (A) down.
On a console, set the right switch to A so that both paddles turn the same way.
The game has only been tried in Stella so far, not on a console.

**Moving the paddles in Stella**

- Player 1 (white): the mouse, right for up and left for down, or the left and right arrow keys.
- Player 2 (yellow, or blue for the computer): the up and down arrow keys.
- `stella -lc PADDLES_IAXDR game.bin` makes player 1's paddle follow up and down mouse movement.
- `stella -lc Joystick -rc Paddles -ma 23 game.bin` tries the paddles in the right port.
- `stella -ma 01 game.bin` gives the second paddle to vertical mouse movement and
  the right button instead.

**Help pages:** left alone, the title shows two pages after about 8 seconds, first the console's
controls and then Stella's keys, each for about 8 seconds. What is set now is yellow. Move one of the switches on the title screen
(F3 to F8 in Stella) and they appear at once. Then a demo follows, two players and one player in turn,
with three songs four levels apart: 1, 5 and 9, then 2, 6 and 10, and so on up to 12 (or from the level set with SELECT);
a paddle button (click) leaves it. SELECT also works in the first seconds of the demo ROMs.

| | |
|---|---|
| ![Help page for the console](screenshots/help-console.png) | ![Help page for Stella](screenshots/help-stella.png) |

**Force shield:** press your paddle's button during a song. For about two beats a sparkling line runs from top to bottom, and every
block that arrives bounces off and plays its note, in both colors. It costs a quarter of a full energy bar, and what it catches gives no
points and no energy. With two players a press waits for a quiet frame of the step. With too little energy, or while the beat counts you in, nothing happens. In a team game both players' shields use the shared energy. In its
last beat the line gets darker and flashes, so you can see it end.

![Force shield](screenshots/force-shield.png)

**Two players:** the computer plays the second paddle at first; it is blue then. Press the second
paddle's button (4 key) once more during the song and it turns yellow and is yours. SELECT (F1) gives it back to the computer.
At the start of a two-player game and after each press the screen says CPU or HUMAN for a moment,
at the top (team) or in place of player 2's score (versus). At the start the top line also says VERSUS or TEAM.

## Build
    dasm game.asm -f3 -ogame.bin -Ivcs

Add `-DAUTOPLAY=1` for a build that plays by itself, `-DAUTOPLAY=2` for two players.
`vcs/` holds the standard `vcs.h` and `macro.h` that come with DASM.

## How it plays
Every ball lands on the beat; its height and colour are its note.

A ball you hit bounces off the paddle and flies away to the right.

- Single block: one note.
- Two to four blocks in a row: quick notes.
- Long bar: a long note, in four lengths. Keep the paddle there: it takes the block in
  while the note sounds. At the end the last piece bounces off as a single block, and the
  note sounds once more. The longer ones have a gap before that last piece. If you leave
  early, the note stops and a single block bounces off at once; that costs nothing.
- Bending block: two long bars, one row apart, the second starting where the first ends.
  Keep the paddle on the first, then follow it up or down: the note goes on and bends
  to the new pitch. If you don't follow, you only miss the second part.
- Diving block: glides in, almost stops on the right, then dives.
- Fast block: comes in at double speed.
- Marching block: comes on in smooth surges, one on every beat.
- Formation: four blocks fly in together, sway back, then come on.
- Wide block: splits in 2 when hit, the double-width one in 3, also when you hit it
  late: any time before it has gone past the paddle. The parts fly out
  and come back one after another, the first after 8 steps, then every 4 steps.
- Chord: two, three or four long bars together, with changing distances. Only
  the bars you touch sound, and are taken in like a long bar; the others go on, and you can still catch
  them. One is enough to keep your energy. The paddle grows before each one, by as much as
  that chord needs: a little for 2 notes, most for 4.
  The notes you caught run up, down, or up and down, at four speeds. In some chords the inner
  bars come in later and stop sooner: two notes, then three or four, then two.
- Blocks at 45 degrees: mostly in sets of 2, and from level 4 (one player) also
  of 3. They follow each other along the same way, bounce off the walls, and all hit the
  paddle at the same place, one step apart, with the same note. Each bounces off
  diagonally, as fast as it came. A missed one keeps its path. With one player they
  have the colour of the row where they will hit; with two they are white, because
  they share their colour with the first paddle.
- Arc block: comes straight in, flies back out in an arc when hit, and returns at
  another height eight steps later. Catch it again. Its colour is always that of the
  row where it lands next. A missed one goes on along the same curve, as fast as it was, until it is off the screen.

**Score:** each note is worth 1 to 4 points. Every 8 hits in a row raises the
multiplier, which also changes the wall colour and fills out the backing track.
A miss resets it.

**Paddle:** 44 lines high on level 1, 32 on level 10, 27 on level 20, 23 on level 30, 20 on level 40, 18 on level 50, 14 from level 75. Every step of the
multiplier adds 4 lines; a miss takes them away.

**Two players, a score each:** player 1 (white) has the top score and
life bar, player 2 the bottom ones. Player 1's paddle is thick and player 2's thin. The thin one
is in front, so you can see both where they overlap. They are equally high, and blocks bounce off both at the same place. One of you has to catch each note; whoever touches it scores, so both can.
Now and then two notes arrive at the same time: catch one each.

When a note gets past both of you:

- the player farther away from it loses energy (both, if you are exactly as far),
- but if only one of you was busy with another note at that moment, hitting it or holding a
  long one, the other player loses energy, wherever they were,
- and if both of you were busy with other notes, both lose energy.

A player whose life bar is used up is out until the end of the
song, and no more pairs are launched. If the other one reaches the end, both play the
next song. The game is over when both are out; the final screen shows both scores, marked P1 and P2.

**Two players, shared score:** the score and the energy are shared. Besides the tune
there are extra notes off the beat, always in the half of the field that the tune is
not in.

**Two colours:** with two players, every third song (level 3, 6, 9 ...) has blocks in two
colours only, in both modes. Player 1 has an orange paddle and must hit the orange
blocks, player 2 has a blue one and must hit the blue ones. The other player's paddle
does nothing to them, and with separate scores only the block's owner pays for a miss, wherever the other one is. If
one player is out, all blocks belong to the other. A long last note is white and for both.
Player 1's blocks play the melody, player 2's the drums: a kick or snare on the beat,
other drums in between. The backing beat is thin then.
To try it at once: on the title press SELECT (F1) twice (level 3), then the second paddle's button (4 key).

**All drums:** on every fifth song (level 5, 10, 15, 20) each block you hit plays a drum
instead of a note, and the blocks are a real drum beat: kicks on the beat, snares in answer,
hats in between. Kick and snare sit in rows next to each other, and each has two rows, so a
beat needs only small moves. A part is four bars, A B A and a fill. The song code picks each
half of a bar from four patterns (four busier ones from level 20 on). Each level has its own
idea in the verse, the first four bars, and its own drums:

- Level 5: it builds up from kicks alone, then snares, then everything, then a break.
- Level 10: hand drums, with low and high congas and slaps.
- Level 15: electronic drums. The backing plays a bar alone, then you play the same bar.
- Level 20: three against four. A kick on every fourth step, and a block on every third.
- Level 25 and on: the same four again.

There are no long notes, no chords and no bass, and the song ends on a crash. In the source:
`Drm` and `DrmPats` (bank 7, one digit for each step), `KIT_TABLE` (which drum a row plays).
To try it at once: on the title press SELECT (F1) four times (level 5), then the button (click).

**The computer partner** goes for the next note, and for the other one of a pair, but
sometimes its mind wanders and it misses. Its score does not count as a high score.

**Energy:** the length of the walls. A miss turns the walls red for a moment (not with a score each) and costs 2 of 16 (3 from level 51 on), a hit gives 1 back.
At the last bit in the middle the next miss ends the game: the bar goes empty, and the final score screen follows; its top line
shows the high score (red) and the level you reached (blue). Press the button (click) to go on, or SELECT (F1)
to hear a song again (see Song codes).

**Levels:** each level is one song. It closes with a short melody and one of four
endings, never the same twice running: a long note, one short note, four quick notes or a
big chord. Each is followed by a run of six notes, with blocks that fly off from the bottom
to the top (after the four quick notes from the top down). Then comes the graph. The tempo changes
only slightly, one small step per beat, where a new section starts, and never
during a long note or a bouncing arc (`Drift`, `WaveTmp`). In the graph every row that
lights up plays its own note and is worth 10 points; each miss leaves one row dark, and a perfect song
earns 100 more. Levels get
harder up to level 75: the first 10 levels one step each (`Level`), then 13 more steps, further and further
apart (`LevFrom`). Each step makes the paddle smaller (`PadTab`) and most make the song faster (`TempoTab`). The aim: ordinary players reach level 10, experienced ones
level 20. Energy is full again at the start of each level.

The closing melody (`OutRow`) is five different rows that walk to the key note, because a row
is only free again after about 12 steps. The run (`BkRun`) has six
notes for each keyboard (`BassF`). The graph (`Tally`) plays the note of each row, no tune.

**Within reach:** the last steps of each part stay empty (`CmpNow`), so there is time to get to
the start of the next one. On a split keyboard the tune changes between the two parts near
the split (`HandL2`, `HandR`).

**Lost:** when the life bar is empty, the screen turns dark red and all rows light up from the top down, each with its note. The finished picture stays for two seconds (`LOSTHOLD`), then comes the final score.
A miss costs 2 of the 16 units of a full bar, from level 51 on 3 (`COSTLY`). Right after another miss (within `BURST` = 32 frames, half a second) it costs
only 1, so that one fast group of notes cannot empty a full bar. With a score each this holds as long as that player has hit nothing in between.

**Reward songs:** after levels 20, 50 and 99 the picture fades to black, and after a pause the game plays a song by itself, about 3 minutes
long and with far too many notes to play. Each of the three has its own verse, chorus and bridge, quiet parts, build-ups with a drum roll and a
last run up to the top. The third is faster (150 beats a minute, the others 112). Every note sends blocks from the middle of its row to both
sides, in the bridge from the sides to the middle, and each part has other colors. Then it fades to black, and the game goes on. A paddle button ends it early.
Level 99 comes again and again, with its song after each time.
The songs are a little different each time: the tune, the chords and the drums stay, but the runs around the tune, the notes that answer it in some
parts and the order of the colors change (`Rand`, set in `ShSet` from the frame counter; `ShRun`).
Each note of the tune and the chord starts after one silent frame, and fades faster if another one comes in the next step (`ShLong`), so that
fast notes stay apart and long ones ring.
To hear one at once: on the title hold SELECT (F1) and press RESET (F2). SELECT moves the level on by one each time,
and the level it shows picks the song: 2 is the one of level 20, 3 of level 50, 4 of level 99.
How it works: `ShSet` (bank 4) starts it, then `ShowOn` (bank 1) calls four parts in every frame: `ShFrame` (bank 6: the blocks
move, light and dark), `ShSeq` (bank 5: which notes come now), `ShTune` (bank 3: how they sound) and `ShowPic` (bank 4: picture and sound; two pieces are inside `LowTab`, where any byte but 0 will do).
The music is in bits of bank 5 that the picture does not use: only bit 1 of `Sparks` (the shield) and `MaskOn` (the paddles) counts there.
`Sparks` has the nine tunes, 4 bars of eighth notes each (bits 4 to 7: 0 = no new note, or 1 to 15, see `ShMel`), and eight drum patterns, each with another
fourth bar (bits 0, 2 and 3). `MaskOn` has the form of the songs, the chords and the runs. A bar has 32 steps of 4 frames, 3 in the third song.
`REW_1` to `REW_3` are the levels. The demo ROMs do not have them. `ScEnd` (bank 2) fades the last picture.

**A little help:** on levels 1 to 11, two misses in a row slow the whole song down, blocks and music
together, by one small step per beat, until you have hit four in a row. On every level the backing gets
much softer at the same moment, so that you hear your own notes: the drums to a quarter (`SndFull`), the bass to less than half,
and after two hits part of the way back (`GrvDuck`). Not the drums of the drum levels, because there you may have to listen to them. At most 13% on level 1,
9% on level 5 and 3% on level 10 (`DrfMiss`). With two players only blocks that nobody catches count.

**Form:** a song is a verse and a chorus, four bars each, played twice; from level 7 on three
times, and there the third verse is a bridge with its own tune and a related groove. The verses
share a tune. The chorus has its own tune and chords, starts on the first beat and comes back
the same each time, but for a note or two when a block is still in the way. The last bar of a
verse is plain and leads into the chorus with a longer drum fill (`Late`, `NewWave` in `game.asm`).

**Waves:** every four bars the kind of ball changes. `WaveTab` in `game.asm`
lists the waves of levels 1 to 10; from level 11 they are picked at random.

**Song codes:** a song comes from six digits: its level (two digits) and four more. The
same code gives the same scale, groove, chords and tune. A few single notes may differ,
because the game puts a note on another row when a block is still in the way.

- After each song its code is shown in green for two seconds. Hold SELECT (F1) to keep it there.
- On the final score screen press SELECT (F1): the code of the last song you finished appears.
  Press it again to sit back and listen: the computer plays it. The button (click) ends that.
- To enter a code: on the title screen hold SELECT (F1) and press the button (click). The digit that blinks follows the
  paddle, up for more, and the button goes on to the next one. SELECT plays the song for you;
  the button after the last digit starts a game with that song (the second paddle's button, or 4 key: with two paddles).
  The levels after it are always the same too, so a code also stands for a whole game.
- A new game can start on any of the 10,000 codes of its level, all equally likely: the title counts through them
  (in a shuffled order, one per frame), and the moment you press and the place of the paddle pick one.
- There is no level 100: after level 99 comes level 99 again, each time with another song.

**Scales:** ten, in turn: C major pentatonic, A minor, E phrygian, C major, A harmonic minor,
A minor pentatonic, G major, E minor pentatonic, E mixolydian and an eastern A minor. The code decides where the turn starts.
E phrygian and E mixolydian came in with version 61, for D dorian and D major, after a listening test (`scale-test/`).
E phrygian leaves out its F, which the chip cannot play in tune up high.

**Keyboards:** each scale has two, and the second digit of the four (odd or even) picks one,
so it changes from level to level. Some songs have all rows in one register: low, middle or
high. Others split the rows into a low and a high part: mostly in the middle (5 and
6 rows), in one each near the bottom (4 low rows) and near the top (3 high rows). The parts have a gap in pitch
between them and play differently:

- Bass: single low notes on the first beat and the middle of the bar (with 12 steps only the
  first beat), on the lowest note
  of the chord or one a bit above it. They ring longer. The tune stays in the high part.
- Answers: both parts have a tune, and they take turns within the bar. The low one answers
  in the second half; when split near the top, it has the start and the end of the bar.

The tune changes parts only when there is time to get there with the paddle.

**Grooves:** ten, in turn: pop, samba, disco, waltz, habanera, bossa, slow 12/8, house,
ballad 12/8 and dembow. Waltz and the two in 12/8 have 12 steps in a bar instead of 16. Each groove
also decides on which steps the blocks may land, so the tune is syncopated the same way.
The bridge changes to a related groove, and every fourth bar ends in a fill. The beats, scales and keyboards were picked from ratings of 90 songs. `music.py` in `tester/` holds the scales, keyboards and patterns in a readable form and
makes the tables in `game.asm`.

**Loud and soft** follow the form. After a chorus the music gets softer over the first bar, stays
soft in the verse, and grows over its last two bars into the chorus, which is loud. A bridge is
the softest part. Notes change every half bar in small steps (`LoudV`), drums and bass in four
(`LoudTab`). Drums and bass always start softer than the note you hit in the same part (`SndFull`). The verse has a thin beat and pairs instead of the longest runs, the chorus a full
beat. The first beat of a bar is a little louder than the rest. The count-in, the ending and the
all-drum levels stay loud.

**Slurs and slides** (`XNote`, and `SndNote` in `Sound`): in the soft part of a
verse notes ring longer, and now and then one glides over from the last instead of starting anew:
only off the beat, never two in a row, and only between notes of the same wave form that lie close
together. In a chorus a long note on the first beat of a bar starts a little low and slides up.
Bending blocks glide in any bar. To switch all of it off, put `lda #0` in place of `tya` after
the label `SlurSt2`.

**Staccato** (in `XNote`): rare, and always for a reason. Only the first half of one bar in eight can have it, always the
same one in a song, so it comes back like part of the tune (`StacBar`: the third bar of the verse, or the first or third
of the chorus; one song in four has none). The slow, ballad and bossa grooves never have it (`StacSty`). There
1 to 4 short notes are clipped and lead to one that rings. About four songs in ten have some, at most 1 note in 10.
The rules come from counting the staccato dots in the first violin part (or right hand) of 45 movements by Mozart, Haydn and
Beethoven: 12 of 100 notes in the middle movement, in 25 of 100 bars, mostly in groups of 1 to 3, nearly always followed by a
longer note, a slur or a rest, on short notes and hardly ever on long ones. Repeated notes get no more of them than others. `STACC` is how fast they fade.

**Echo** (`LenEcho` in `XNote`, `EchLook`, `EchoVol` in `Groove`, `ObEcho`): in the verses of half of the songs (the first digit after
the level is 5 to 9, with any scale; to try it: 075040, 096120), a note with a gap after it comes back 3 steps later at a quarter to half of its loudness, and
once more, softer still, after 6. A new hit ends it. Its block hops away in the color of its row, lower and narrower
with each hop, and lands when the echo sounds. A diagonal block echoes without the hops. To switch it off, put
`jmp LenSoft` after the label `LenEcho`.

**Accents in threes** (`W_THREES` in `NewWave`, `EvOne`, `AccSty4` in `XNote`, `RowWide`): from level 3 on, in songs with a pop,
disco or house groove that do not echo (first digit after the level 0 to 4; to try it: 032446, 061329), the chorus is a steady run of notes two steps apart. The ones on step 0, 6 and 12
of the 16 are loud, ring and are twice as wide; the others are softer and shorter. Bars 2 and 4 end with a rest. To switch it off, fill
`AccSty` with zeros.

**One-note bass** (`GrvOne` in bank 6, walls in `Colors`): in the verses of songs whose code starts with an odd digit, with a pop,
samba, disco, house or dembow groove, the bass stays on the home note, on steps 0, 3, 6, 8, 11 and 14 of 16, with 0 and 8 a
little louder. In the fourth bar step 14 is an octave higher. The walls pulse with it (not with a score each). To switch it off,
fill `OneSty` and `WalSty` with zeros.

**Darker bridge** (`CHORD_SUB`, `SplT`): from level 7 on, the third verse of a longer song is a bridge. In a major or
mixolydian song its chords circle around the darker home note, that of chord 1 (A minor in C major: Am, F, Am, G), and the last one
leads back to the chorus. The minor scales are dark already and stay as they are. To switch it off, replace the `$0F` in `SplT` with 4.

**Blocks that bounce away** (`FliAny6`, `XObj`): short notes in a quick row bounce off on their own. The newest one is always shown;
with one player missile 0 shows the one before it too. With two players it is a paddle, so there the blocks fly off faster. The block that
hops away with its echo is missile 0 with one player, so it goes on while a white block is out. With two players it is player 0, and a white
block that sets out takes its place.

**Low notes** (`LowTab`, `LenLow` in bank 4, `VShape` in bank 0): from C4 down, a note starts with one silent frame, then a loud start that
fades fast (`PLUCK`), then a soft rest that rings. So a set of low notes does not run together. The bass gets half as loud under it.
`Dec0` is negative while the silent frame lasts. Long notes and clipped ones are left alone (`PlayOn`).

**Signature** (`XSign` in bank 4, `SpBit` in bank 2): the rainbow of the final score holds the last song's code, the level the game started
at, the number of players and `VERSION`. A 1 moves two lines of the rainbow on by one color. `python3 tester/signature.py picture.png` reads it
from a screenshot (needs Pillow) and lists the songs. Count `VERSION` up with each version.

**When the sprites run out** (`ObFly`, `ObTwo` in bank 7): a note that bounces off, or an echo block that hops, takes turns with the white
blocks, frame by frame. One player: only with a set of three diagonal blocks, or for the older one of two notes.

**The end of a long note** (`BarLook`, `BarEndO`): the small block at its end plays the note once more. `BarEndO` sets the length so that this
comes on a beat or halfway between two, and not in the next bar where that can be helped (`BarEnds`). A long note that goes on in another
row does so after 4 steps, or 3 where that is a beat, and only in a row that fits the chord.

**Wide paddle** (`WideT`, `PadWant`): it grows about 9 steps before the first chord of a wave comes into view, and goes back when the
composer finds no room for the chord and makes it a single long note (`MidOne`). It also grows by 4 lines for each step of the multiplier.

**Slow opener** (`XStart`, `CellVer`, `GrvOpnN`, `GrvVer`): from level 2 on, songs whose code has an odd second digit and a pop,
samba, disco, habanera, house or dembow groove start with two bars of just the beat, with two blocks in the first bar and four in
the second. Then comes a crash, and the bass joins. Not in the two-color or drum levels. Bit 7 of `WaveN` says that it is on, until
the first chorus. A pop song has two bars of its own here (pattern 60 and 61 in `Grooves`): off-beat kicks and claps, and a run down the toms into the
crash. To switch it off, fill `OpnSty` with zeros. Songs to try: 022174, 031115, 064396.

**Verses with few notes** (`W_FEW` in `NewWave`, `NextNote`): from level 2 on, the first verse of songs whose code ends in 2, 3, 6
or 7 keeps to four rows next to each other, with quick pairs and notes off the beat. If none of the four rows is free, there is a
rest. Not in the two-color or drum levels. Bit 5 of `WaveN` says so, from `XStart`; to switch it off, change `lda #$20` there to `lda #0`.
Songs to try: 022076, 044302, 062463.

**Mirrored second verse** (`NewWave`, `NextNote`): from level 2 on, in songs whose code ends in 4, 5, 6 or 7, the second verse has the
rhythm and the kind of blocks of the first one, but every step up becomes a step down. The notes still move to the nearest one
in the chord, so the mirror is not exact, least of all on four rows. Bit 4 of `WaveN` allows it (`XStart`; `ora #$10` to `ora #0`
switches it off), bit 6 is set while it plays. `XStart` also decides about the accents in threes now (bit 3).
Songs to try: 022074, 030084.

**Force shield** (`XShld` in bank 4 for the button, `ShUp6` and `ShDown` in bank 6, `PADDLE` and `SPARKS` in bank 5, `ScCol` in bank 2):
`SH_COST` is the energy it takes (of 16), `SH_LEN` how many steps it lasts (4 steps are a beat). `ColShim` makes the last three steps flash and fade. While it is up, `PadH` is `SHIELD`, so
high that `Touch` always says yes, and `Rob1` or `Rob2` keeps the real height. The paddle is drawn in one frame and the sparks in the next.

**Late diagonal blocks** (`XTouch` in bank 4): a paddle that touches a diagonal block or arc ball where it is drawn catches it,
until the block has passed the paddle. Its row counts only in the first two frames; after that nothing but a touch that shows. With two players both have the reach of the thick paddle.

**Bounce blocks** (`CmpArc` in bank 3): `ArcQ` counts the steps to the last return. No other note is due in that step, whatever the
groove, and at most one while the block is away, 3 to 5 steps before the return.

**Backing track:** drums and bass share one of the two voices. A drum hides the bass for
a few frames, then the bass is back (`Sound`, `DrCV`, `DrF`, `Groove` in `game.asm`). The drums are the
kit from `sound-test/`.

## Music test
`music-test/` has a ROM that plays random songs for you to rate, see its README.

![Music test](screenshots/music-test.png)

## Tester
`tester/tester.py` runs the ROM in a simulator with a computer player. It needs
Python with `py65`, and `game.sym` next to the ROM (add `-sgame.sym` when building).

    START=7 python3 tester/tester.py game.bin 3000 1 human 9

That plays 3000 frames of level 7 like a person with a mouse: a reaction delay, a
top speed of 9 lines a frame and imperfect aim. `bot` in place of `human` plays
perfectly, and `sloppy` wanders about and misses a lot, which is good at finding
crashes. `TWO=1` in front plays the shared two-player mode, `TWO=2` the one
with a score each (`P2BAD=1`: player 2 does nothing,
`HUM2=1`: no computer partner). It reports misses per wave, frame lengths and drawing errors.

**Title screen:** the last score (yellow) alternates with the high score (red).
The high score lasts until the console is switched off.

## Other files
- `tester/ui.py` and `tester/uir.py` press buttons at given frames, to test the title, code and score screens
  and the music test ROM.
- `tester/fast/` plays many one-player songs quickly, to measure how hard the levels are. `fs.c` is the simulator, `tab.py`
  prints how many songs three kinds of player pass on each level, and `chain.py` how far they get. In `tester/fast/`:

      gcc -O2 -o fs fs.c -lm
      mkdir -p rom && dasm ../../game.asm -f3 -I../../vcs -orom/k0.bin -srom/k0.sym
      python3 tab.py rom 20 1,10,20,30
      python3 chain.py rom 10 1 ord,exp

  It also records the sound of a reward song: `TR` makes `fs` write down the sound registers, `seg.py` cuts out some bars
  (the song after level 20 starts at bar 28) and `tia.c` turns them into sound (16 bit, mono, 31440 samples a second):

      gcc -O2 -o tia tia.c
      TR=trace ./fs rom/k0.bin rom/k0.sym 60000 1 human 12 10 4 20 0x1234
      python3 seg.py trace part 28 36
      ./tia part out.raw

- `tester/xbank.py` lists code that may refer to a label in another bank; some hits are harmless.
- `scale-test/` plays one tune in 20 scales, to rate them by ear: two ROMs, how to use them, and the tools that build them.
- `sound-test/` is a listening test for the drum kit, with recordings.
- Earlier versions are in the git history, one commit per version.
