# Drum listening test

`drumtest.bin` (4K, NTSC, plain 2600) compares the game's drums with a table-driven kit.
Space or F1 (SELECT) goes to the next page, F2 back to page 1. `drumtest.mp3` is a
recording of the five pages from Stella.

| Page | Starts in the recording | What plays |
|---|---|---|
| 1 | 0:00 | Today's drums: kick, snare, hat |
| 2 | about 0:09 | New kit: kick, snare, closed hat, open hat, clap, rim shot, cowbell, high, middle and low tom, crash |
| 3 | about 0:20 | Today's fullest beat with a tune |
| 4 | about 0:31 | Same tune, new kit, a drum and a bass note may fall on the same step |
| 5 | about 0:42 | Drums only on both voices, a new pattern every four bars |

Build: `dasm drumtest.asm -f3 -odrumtest.bin -I../vcs`

## Putting it into game.asm
- `NewSnd`, `Hit` and the tables `DrCV`, `DrF`, `DrumAt` are the new engine. One byte per
  voice is a place in the tables; every frame it writes waveform, volume and pitch and
  moves on. A 0 ends the drum.
- Overlay: a drum on voice 1 hides the bass, which keeps fading underneath. When the drum
  ends, `SetBass` restores its pitch from `Bass` (same format as `BassF`).
- RAM, voice 1: `Drum+1` can replace `Kick`, and `Bass` can replace `Dec1`, which is then
  always 1 (check the closing bars). So no new bytes. Voice 0 needs one byte, for a drum
  level only; `Arp` is idle there if the level has no chords.
- ROM: tables about 305 bytes, plus roughly 100 of code. Bank 1 had about 40
  bytes left, so something has to move to a bank with room.
- Time, worst frame in the test: 128 cycles, against 92 with today's drums only. The
  two-player mode with separate scores had as little as 40 to 100 cycles spare.
- The kit's values are our own. The envelope-table and overlay ideas come from TIATracker.
