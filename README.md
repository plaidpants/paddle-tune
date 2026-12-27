# Paddle Tune

`game.bin` is the ROM (NTSC, 16K with 128 bytes of extra RAM, cartridge type F6SC). `demo.bin` is the same game playing itself. `game.asm` is the source.

## Play in Stella
Open `game.bin`. Stella detects the paddle controller by itself. Click to start; F2 is RESET.
On the title screen, F1 (SELECT) picks the level to start at, 1 to 8.

**Two players**, on the same field: start the game with the second paddle's button.

- Player 1 (white): the mouse, or the left and right arrow keys. Start: click or Space.
- Player 2 (yellow): the up and down arrow keys. Start: the 4 key.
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

Add `-DAUTOPLAY=1` for a test build where the paddle plays by itself.
`vcs/` holds the standard `vcs.h` and `macro.h` that come with DASM.

## How it plays
Every ball lands on the beat; its height and colour are its note.

A ball you hit bounces off the paddle and flies away to the right.

- Single block: one note.
- Two to four blocks in a row: quick notes.
- Long bar: a held note, in four lengths. Keep the paddle on it until it is
  absorbed. The two longest have a gap and a small block that marks their end.
- Diving block: glides in, almost stops on the right, then dives.
- Fast block: comes in at double speed.
- Marching block: comes on in smooth surges, one on every beat.
- Formation: four blocks fly in together, sway back, then come on.
- Wide block: splits in 2 when hit, the double-width one in 3. The parts fly out
  and come back one after another, the first after 8 steps, then every 4 steps.
- Chord: three long bars together. The paddle grows well before the first one
  arrives and covers all three; aim for the middle one.
- White block at 45 degrees: bounces off the walls on its way in.
- White block coming straight in: flies back out in an arc when hit, and
  returns at another height eight steps later. Catch it again.

**Score:** each note is worth 1 to 4 points. Every 8 hits in a row raises the
multiplier, which also changes the wall colour and fills out the backing track.
A miss resets it.

**Paddle:** 40 lines high on level 1, 20 from level 8. Every step of the
multiplier adds 4 lines; a miss takes them away.

**Two players** share the score and the energy. Besides the tune there are extra
notes off the beat, always in the half of the field that the tune is not in.

**Energy:** the length of the walls. A miss costs 2 of 16, a hit gives 1 back.
The game ends when it runs out, and the final score screen follows; its top line
shows the high score (red) and the level you reached (blue). Click to go on.

**Levels:** each level is one song. It closes with a short melody and one of four
endings, never the same twice running: a long note and a rising run, a sudden stop,
four quick notes and a falling run, or a big chord. The tempo drifts a little from bar
to bar (`TempoVar`). After the ending, every row that
lights up is worth 10 points; each miss leaves one row dark, and a perfect song
earns 100 more. Levels get
faster up to level 8. Energy is full again at the start of each level.

**Waves:** every four bars the kind of ball changes. `WaveTab` in `game.asm`
lists the waves of levels 1 to 7; from level 8 they are picked at random.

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
crashes. `TWO=1` in front plays with two paddles. It reports misses per wave, frame lengths and drawing errors.

**Title screen:** the last score (yellow) alternates with the high score (red).
The high score lasts until the console is switched off.

`step1/`, `step2/`, `step2b/`, `step3/`, `step4/`, `step5/`, `step6/` and
`step7/` (one player only) hold earlier versions.
