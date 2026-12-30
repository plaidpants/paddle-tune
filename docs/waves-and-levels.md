# Waves and levels

[Back to How it works](README.md)

A wave is the kind of blocks that come for four bars. Up to level 10 a list sets the waves of each level; after that the song code picks them.

## The waves

Each wave has 8 small rhythms, and one is drawn at random whenever the last one is over. The second column says how many of the 8 are of each kind. A beat is 4 steps here.

| Wave | What is drawn, out of 8 | Tempo, frames per beat |
| --- | --- | --- |
| Calm | 4 half notes (one note in 2 beats), 4 notes of a beat | 2 slower |
| Singles | 5 notes of a beat, 2 pairs of half beats, 1 half note | As usual |
| Runs | 3 sets of 3, 2 sets of 2 and a third note, 1 set of 4, 2 notes of a beat | As usual |
| Long | 3 long notes, 2 very long ones, 2 short long notes with a note after, 1 half note | 2 slower |
| Diagonal | 6 diagonals, 1 pair, 1 note of a beat | As usual |
| Arc | 4 that return once, 2 that return twice, 2 notes of a beat | As usual |
| Fast | 5 fast notes, 2 fast pairs, 1 note of a beat | 1 faster |
| Diving | 5 single dives, 3 pairs | 1 faster |
| Marching | 5 single, 3 pairs | As usual |
| Chord | 5 chords, 3 chords with a longer rest | 2 slower |
| Formation | 5 formations, 3 with a rest after | 1 faster |
| Split | 4 that split in 3, 3 that split in 2, 1 note of a beat | 1 slower |
| Mix 1 | One each: note of a beat, pair, set of 2 and a third, long, marching, diagonal, set of 3, split in 2 | As usual |
| Mix 2 | One each: pair, set of 3, dive, fast, formation, marching pair, arc, split in 3 | 1 faster |
| Accents in threes | Only pairs: a steady run of notes 2 steps apart | As usual |
| Few notes | 3 sets of 2 and a third, 2 pairs, 2 notes off the beat, 1 note of a beat | As usual |

## Levels

Tempo is before the changes for wave and groove. Fewer frames per beat is faster. Beats per minute count 4 steps as a beat.

The first 10 levels each get a little harder. After that the steps come further and further apart, up to level 75. Level 99 repeats.

| Level | Frames per beat | Beats per minute | Paddle height, lines | Verse, chorus rounds |
| --- | --- | --- | --- | --- |
| 1 | 45 | 80 | 44 | 2 |
| 2 | 44 | 82 | 42 | 2 |
| 3 | 43 | 84 | 40 | 2 |
| 4 | 42 | 86 | 38 | 2 |
| 5 | 41 | 88 | 37 | 2 |
| 6 | 40 | 90 | 36 | 2 |
| 7 | 39 | 92 | 35 | 3, the third verse is a bridge |
| 8 | 38 | 95 | 34 | 3 |
| 9 | 37 | 97 | 33 | 3 |
| 10 | 36 | 100 | 32 | 3 |
| 11 | 35 | 103 | 31 | 3 |
| 12 and 13 | 34 | 106 | 30 | 3 |
| 14 and 15 | 34 | 106 | 29 | 3 |
| 16 and 17 | 33 | 109 | 28 | 3 |
| 18 to 20 | 33 | 109 | 27 | 3 |
| 21 and 22 | 32 | 112 | 26 | 3 |
| 23 to 25 | 32 | 112 | 25 | 3 |
| 26 to 29 | 31 | 116 | 24 | 3 |
| 30 to 33 | 31 | 116 | 23 | 3 |
| 34 to 38 | 30 | 120 | 22 | 3 |
| 39 to 44 | 29 | 124 | 20 | 3 |
| 45 to 50 | 28 | 128 | 18 | 3 |
| 51 to 74 | 28 | 128 | 16 | 3 |
| 75 and up | 28 | 128 | 14 | 3 |

- Each round is 1 frame per beat faster than the one before.
- The game never goes below 28 frames or above 48, apart from the slowing down at the end of a song.
- The tempo changes by 1 frame at a time, just before a beat, and never under a long note or a flying arc block.
- The paddle is 4 lines higher for each step of the multiplier, 12 at most.

## Waves on each level

| Level | First verse | Chorus | Second verse | Bridge |
| --- | --- | --- | --- | --- |
| 1 | Calm | Singles | Long | No bridge |
| 2 | Singles | Marching | Long | No bridge |
| 3 | Long | Runs | Formation | No bridge |
| 4 | Split | Diagonal | Mix 1 | No bridge |
| 5 | All drums | All drums | All drums | No bridge |
| 6 | Diving | Formation | Split | No bridge |
| 7 | Arc | Diagonal | Chord | Marching |
| 8 | Fast | Runs | Split | Long |
| 9 | Arc | Formation | Long | Chord |
| 10 | All drums | All drums | All drums | All drums |
| 11 and up | Any from runs to mix 2 | Runs, formation, diagonal or fast | Any | Any |

From level 11 on, runs, long, diagonal and arc are twice as likely as the others. Three effects of the song code replace a wave:

- Few notes replaces the first verse.
- Accents in threes replaces the chorus.
- A mirrored second verse uses the wave of the first verse again.

## Waves with two colors

Two-color levels only have blocks that one player can hit alone, so some waves change.

| Planned wave | With two colors |
| --- | --- |
| Calm | Singles |
| Long, mix 1 | Runs |
| Diagonal | Fast |
| Arc, marching | Marching |
| Fast | Fast |
| Diving, split | Diving |
| Chord, formation, mix 2 | Formation |
| Singles, runs | The same |
