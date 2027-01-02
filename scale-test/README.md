# Scale test

`scale-test-1.bin` plays one tune in 20 scales: the 10 of Paddle Tune (version 60) and 10 new ones, mixed. Rhythm, blocks, drums and the steps of the tune are the same each time; only the scale, and the key it sounds best in, differ.

- **Mouse**: right is 3 (good, green), middle 2 (fair, yellow), left 1 (no, red). **Click** keeps it and goes on. **F1** goes back one. **4 key** shows the results so far.
- After 20 the results show by themselves: 10 in a row, and the number of the tune on top. A click then starts the next of 4 tunes, in another order.

`python3 ratings.py 1 <20 ratings>` names them (more tunes: `1 <20> 2 <20>`). To build: `cd tools && sh mk.sh` (build.py and build2.py patch game.asm of version 60, which mk.sh takes from the git history; needs DASM). `scaletest.asm` is the source of `scale-test-1.bin` (build it with `-DRATE=1`).

Every keyboard has the scale steps 3 4 5 6 7 1 2 3 4 5 6 from the bottom up. A step the scale lacks, or that the chip can only play more than about a quarter semitone off, is the one next to it. The game's scales use only the notes the game has now; each new one is in the key, tuned as a whole, where the chip fits it best.

## The scales (spoiler: look after rating)

| Scale | | Rows, low to high | Bass, chords 1 to 4 |
| --- | --- | --- | --- |
| C major, 5 notes | game | E4 E4 A4 A4 A4 C5 D5 E5 E5 G5 A5 | C3 A2 F2 G3 |
| A minor | game | C4 D4 E4 E4 A4 A4 B4 C5 D5 E5 E5 | A2 F2 D3 E3 |
| D dorian | game | F4 F4 A4 B4 C5 D5 E5 E5 G5 A5 B5 | D3 D3 G3 A2 |
| C major with B | game | E4 E4 A4 A4 B4 C5 D5 E5 E5 G5 A5 | C3 A2 F2 G3 |
| A harmonic minor | game | C4 D4 E4 E4 A4 A4 B4 C5 D5 E5 E5 | A2 F2 D3 E3 |
| A minor, 5 notes | game | C4 D4 E4 E4 A4 A4 C5 C5 D5 E5 E5 | A2 C3 D3 E3 |
| G major | game | B4 C5 D5 E5 E5 G5 A5 B5 C6 C6 E6 | G3 E3 C3 D3 |
| E minor, 5 notes | game | A4 A4 B4 B4 D5 E5 G5 G5 A5 B5 B5 | E3 G3 A2 B2 |
| D major | game | F#4 F#4 A4 B4 B4 D5 E5 F#5 G5 A5 B5 | D3 B2 G3 A2 |
| A minor, eastern | game | C4 Eb4 E4 E4 A4 A4 B4 C5 Eb5 E5 E5 | A2 F2 F2 E3 |
| Major, best key | new | C#4 D4 E4 F#4 A4 A4 B4 C#5 D5 E5 F#5 | A2 F#2 D3 E3 |
| Minor, best key | new | A4 A4 B4 C5 D5 E5 F#5 G5 A5 B5 C6 | E3 C3 A2 B2 |
| Mixolydian | new | A4 A4 B4 C#5 D5 E5 F#5 G#5 A5 B5 C#6 | E3 C#3 A2 D3 |
| Phrygian | new | A4 A4 B4 C5 D5 E5 E5 G5 A5 B5 C6 | E3 C3 A2 D3 |
| Spanish | new | A4 A4 B4 C5 D5 E5 E5 G#5 A5 B5 C6 | E3 E3 A2 D3 |
| Melodic minor | new | C4 D4 E4 F#4 A4 A4 B4 C5 D5 E5 F#5 | A2 A2 D3 E3 |
| Hirajoshi | new | C4 C4 E4 F4 F4 A4 B4 C5 C5 E5 E5 | A2 C3 F2 E3 |
| Egyptian | new | A4 A4 B4 D5 D5 E5 F#5 A5 A5 B5 B5 | E3 D3 A2 B2 |
| Major blues | new | C#4 C4 E4 F#4 F#4 A4 B4 C#5 C5 E5 F#5 | A2 F#2 D3 E3 |
| Kumoi | new | C4 C4 E4 F#4 F#4 A4 B4 C5 C5 E5 F#5 | A2 A2 D3 E3 |

`scale-test-2.bin` is the same test, but starts with tune 2 (tools/build2.py).
