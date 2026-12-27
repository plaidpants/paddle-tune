# Atari music game

`game.bin` is the ROM (NTSC, 8K with 128 bytes of extra RAM, cartridge type F8SC). `game.asm` is the source.

## Play in Stella
Open `game.bin`. Stella detects the paddle controller by itself. Click to start; F2 is RESET.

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
- Long bar: a held note. Keep the paddle on it until it is absorbed.
- White block at 45 degrees: bounces off the walls on its way in.
- White block coming straight in: flies back out in an arc when hit, and
  returns at another height eight steps later. Catch it again.

**Score:** each note is worth 1 to 4 points. Every 8 hits in a row raises the
multiplier, which also changes the wall colour and fills out the backing track.
A miss resets it.

**Energy:** the length of the walls. A miss costs 2 of 16, a hit gives 1 back.
The game ends when it runs out.

**Levels:** each level is one song. It closes with a short melody over F, G and
C chords while the music slows down, then a last chord. After it, every row that
lights up is worth 10 points; each miss leaves one row dark, and a perfect song
earns 100 more. Levels get faster and busier up to level 6.

**Title screen:** the last score (yellow) alternates with the high score (red).
The high score lasts until the console is switched off.

`step1/`, `step2/`, `step2b/` and `step3/` hold earlier versions.
