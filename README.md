# Paddle Tune

`game.bin` is the ROM (NTSC, 32K with 128 bytes of extra RAM, cartridge type F4SC). `demo2.bin` is the same game playing two-player by itself, `demo.bin` one-player. `game.asm` is the source.

A paddle music game for the Atari 2600, inspired by Bit.Trip Beat. Blocks fly in from the right, and every
one you hit plays a note. The game composes a new song each time and launches the blocks to land on the beat.

| | |
|---|---|
| ![Title screen](screenshots/title.png) | ![One player](screenshots/one-player.png) |
| ![Long notes](screenshots/long-notes.png) | ![Two players, a score each](screenshots/two-players.png) |

## Play in Stella
Open `game.bin`. Stella detects the paddle controller by itself. Click to start; F2 is RESET.
On the title screen, F1 (SELECT) picks the level to start at, 1 to 20. Left alone, the title shows a two-player demo after about
20 seconds; click to leave it. F1 also works in the first seconds of the demo ROMs.

**With a computer partner:** start the game with the 4 key (the second paddle's
button). The computer plays the second paddle, which is blue.

**Two people:** press the 4 key once more during the song. The second paddle turns
yellow and is yours. Another press gives it back to the computer.

The console's colour switch picks the mode:

- Colour (F3, the normal setting): each player has a score and a life bar.
- Black and white (F4): both share one score and one life bar.

Controls for both modes:

- Player 1 (white): the mouse, or the left and right arrow keys. Start: click or Space.
- Player 2 (yellow, or blue for the computer): the up and down arrow keys. Start: the 4 key.
- `stella -ma 01 game.bin` gives the second paddle to vertical mouse movement and
  the right button instead.
- The difficulty switches turn a paddle the other way: F5 and F6 for player 1, F7
  and F8 for player 2. On a real console, set the right one to A so that both
  paddles turn the same way.

Mouse, one player:

- Default: move the mouse right for up, left for down.
- Up/down mouse movement: `stella -lc PADDLES_IAXDR game.bin`

## Build
    dasm game.asm -f3 -ogame.bin -Ivcs

Add `-DAUTOPLAY=1` for a build that plays by itself, `-DAUTOPLAY=2` for two players.
`vcs/` holds the standard `vcs.h` and `macro.h` that come with DASM.

## How it plays
Every ball lands on the beat; its height and colour are its note.

A ball you hit bounces off the paddle and flies away to the right.

- Single block: one note.
- Two to four blocks in a row: quick notes.
- Long bar: a held note, in four lengths. Keep the paddle on it until it is
  absorbed. The two longest have a gap and a small block at the end that sounds as a
  note of its own.
- Diving block: glides in, almost stops on the right, then dives.
- Fast block: comes in at double speed.
- Marching block: comes on in smooth surges, one on every beat.
- Formation: four blocks fly in together, sway back, then come on.
- Wide block: splits in 2 when hit, the double-width one in 3, also when you hit it
  late: any time before it has gone past the paddle. The parts fly out
  and come back one after another, the first after 8 steps, then every 4 steps.
- Chord: two, three or four long bars together, with changing distances. Touching
  any one of them plays the chord, and the paddle grows well before the first one.
  The notes run up, down, or up and down, at four speeds. In some chords the inner
  bars come in later and stop sooner: two notes, then three or four, then two.
- White block at 45 degrees: bounces off the walls on its way in, and keeps its path
  if you miss it.
- White block coming straight in: flies back out in an arc when hit, and
  returns at another height eight steps later. Catch it again.

**Score:** each note is worth 1 to 4 points. Every 8 hits in a row raises the
multiplier, which also changes the wall colour and fills out the backing track.
A miss resets it.

**Paddle:** 44 lines high on level 1, 32 on level 10, 22 on level 20, 14 from level 24. Every step of the
multiplier adds 4 lines; a miss takes them away.

**Two players, a score each:** player 1 (white, wide paddle) has the top score and
life bar, player 2 (narrow paddle) the bottom ones. The paddles are in the
same column and may overlap. Both have to catch every note, and each is judged alone.
Now and then two notes arrive at the same time: catch one each. If one of the two
gets away, both pay. A player whose life bar is used up is out until the end of the
song, and no more pairs are launched. If the other one reaches the end, both play the
next song. The game is over when both are out; the final screen shows both scores.

**Two players, shared score:** the score and the energy are shared. Besides the tune
there are extra notes off the beat, always in the half of the field that the tune is
not in.

**The computer partner** goes for the next note, and for the other one of a pair, but
sometimes its mind wanders and it misses. Its score does not count as a high score.

**Energy:** the length of the walls. A miss costs 2 of 16 (3 from level 21 on), a hit gives 1 back.
The game ends when it runs out, and the final score screen follows; its top line
shows the high score (red) and the level you reached (blue). Click to go on.

**Levels:** each level is one song. It closes with a short melody and one of four
endings, never the same twice running: a long note and a rising run, a sudden stop,
four quick notes and a falling run, or a big chord. The tempo changes
only slightly, one small step per beat, where a new section starts, and never
during a long note or a bouncing arc (`Drift`, `WaveTmp`). After the ending, every row that
lights up is worth 10 points; each miss leaves one row dark, and a perfect song
earns 100 more. Levels get
harder up to level 24. The aim: ordinary players reach level 10, experienced ones
level 20. Energy is full again at the start of each level.

**Waves:** every four bars the kind of ball changes. `WaveTab` in `game.asm`
lists the waves of levels 1 to 10; from level 11 they are picked at random.

**Scales:** C major pentatonic, A minor, D dorian, C major, A harmonic minor,
A blues, then round again.

## Tester
`python3 tester/xbank.py` checks that no code calls into the wrong bank.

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
- `tester/tester.py` plays the ROM in a 6502 simulator (needs `py65`) with a perfect, human-like or sloppy
  player, and checks timing and picture. It needs the symbol file: add `-sgame.sym` to the build line.
  Example, 3000 frames (50 seconds) of level 1: `python3 tester/tester.py game.bin 3000 1 bot`
- `tester/xbank.py game.asm` lists code that may refer to a label in another bank; some hits are harmless.
- `sound-test/` is a listening test for a new drum kit.
- Earlier versions are in the git history, one commit per version.
