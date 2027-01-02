# Scales and keyboards

[Back to How it works](README.md)

The game has 10 scales, each with two keyboards. Scale number = (level − 1) + the 4th digit of the code, last digit of the result.

## The 10 scales

| No. | Scale | Chord 1 (home) | Chord 2 | Chord 3 | Chord 4 |
| --- | --- | --- | --- | --- | --- |
| 0 | C major, 5 notes | C E G | A C E | F A C | G B D |
| 1 | A minor | A C E | C E G | F A C | E G B |
| 2 | E phrygian | E G B | C E G | A C E | B D F |
| 3 | C major with B | C E G | A C E | F A C | G B D |
| 4 | A harmonic minor | A C E | D F A | F A C | E G# B |
| 5 | A minor, 5 notes | A C E | C E G | D A | E G |
| 6 | G major | G B D | E G B | C E G | D F# A C |
| 7 | E minor, 5 notes | E G B | G B D | A E | B D |
| 8 | E mixolydian | E G# B | C# E G# | A C# E | B D F# |
| 9 | A minor, eastern | A C E | C E G# | F A C Eb | E G# B |

Major scales tend to sound bright and minor ones dark. E mixolydian is a major scale with a lowered seventh note, D in place of D#. E phrygian is a dark minor scale. The five-note scales leave out the notes that clash most easily.

A chord note that a keyboard does not have, such as the F in C major with 5 notes, is only heard in the bass. The F of E phrygian is never heard, because the chip can’t play it in tune up high.

## The 20 keyboards

Rows go from the bottom of the screen to the top. A line | shows a split. The 2nd digit of the code picks: even is the first keyboard, odd the second.

| No. | Even: first keyboard | Kind | Odd: second keyboard | Kind |
| --- | --- | --- | --- | --- |
| 0 | A2 C3 D3 E3 G3 \| C5 D5 E5 G5 A5 C6 | Split in the middle, bass | A3 C4 D4 E4 A4 C5 D5 E5 G5 A5 C6 | High |
| 1 | A2 C3 D3 E3 G3 A3 B3 C4 D4 E4 A4 | Low | F2 A2 C3 E3 G3 \| A4 B4 C5 E5 G5 A5 | Split in the middle, answers |
| 2 | E4 A4 B4 C5 D5 E5 G5 A5 B5 C6 E6 | High | A2 B2 D3 E3 G3 \| E5 G5 A5 B5 C6 E6 | Split in the middle, answers |
| 3 | A2 B2 C3 E3 G3 \| C5 D5 E5 G5 B5 C6 | Split in the middle, bass | A3 C4 D4 E4 B4 C5 D5 E5 G5 B5 C6 | High |
| 4 | F2 A2 B2 C3 E3 \| A4 B4 C5 E5 G#5 A5 | Split in the middle, bass | G#3 A3 B3 C4 E4 A4 B4 C5 D5 E5 G#5 | Middle |
| 5 | G3 A3 C4 D4 E4 A4 C5 D5 E5 G5 A5 | Middle | A2 C3 D3 E3 G3 \| A4 C5 D5 E5 G5 A5 | Split in the middle, bass |
| 6 | B3 D4 E4 B4 D5 G5 A5 B5 C6 E6 G6 | High | B2 D3 E3 G3 \| D5 G5 A5 B5 C6 E6 G6 | Split near the bottom, bass |
| 7 | A2 B2 D3 E3 G3 \| E4 A4 B4 D5 E5 G5 | Split in the middle, answers | D4 E4 A4 B4 D5 E5 G5 A5 B5 E6 G6 | High |
| 8 | E4 A4 B4 C#5 D5 E5 F#5 G#5 A5 B5 C#6 | High | G#3 A3 B3 C#4 D4 E4 F#4 A4 \| E5 G#5 B5 | Split near the top, answers |
| 9 | A2 B2 C3 E3 G#3 \| A4 B4 C5 Eb5 E5 G#5 | Split in the middle, bass | G#3 A3 C4 Eb4 E4 A4 B4 C5 Eb5 E5 G#5 | Middle |

The sixth row from the bottom is always the key note. The closing tune walks down to it.

## Bass notes

The backing has three bass notes for each chord: a deep one, a second one that is mostly the fifth note above or below it, and a high one. Drum and bass patterns call them 1, 2 and 3.

| No. | 1: deep, chords 1 to 4 | 2: second | 3: high |
| --- | --- | --- | --- |
| 0 | C3 A2 F2 B2 | G3 E3 C3 D3 | C4 A3 A3 B3 |
| 1 | A2 C3 F2 B2 | E3 G3 C3 E3 | A3 C4 A3 B3 |
| 2 | E3 C3 A2 D3 | B2 G3 E3 A3 | E4 C4 A3 D4 |
| 3 | C3 A2 F2 B2 | G3 E3 C3 D3 | C4 A3 A3 B3 |
| 4 | A2 D3 F2 B2 | E3 A2 C3 E3 | A3 D4 A3 B3 |
| 5 | A2 C3 D3 E3 | E3 G3 A2 B2 | A3 C4 D4 E4 |
| 6 | G3 E3 C3 D3 | D3 B2 G3 A2 | D4 B3 C4 D4 |
| 7 | E3 G3 A2 B2 | B2 D3 E3 D3 | E4 D4 A3 B3 |
| 8 | E3 C#3 A2 D3 | B2 G#2 E3 A3 | E4 C#4 A3 D4 |
| 9 | A2 C3 F2 B2 | E3 E3 C3 E3 | A3 C4 A3 B3 |

## Every note the chip plays

The Atari can only play some pitches, and few are exactly in tune. The scales use the 34 below, all within a quarter of a semitone (25 cents). That is why some rows skip a note. Four waveforms are used, and each has its own color of sound.

| Notes | Waveform (AUDC) | Pitch setting (AUDF) | Out of tune by, in cents |
| --- | --- | --- | --- |
| F2 G#2 A2 B2 C3 C#3 | 1, buzzy | 23 19 18 16 15 14 | +1 +16 +5 −2 +2 +14 |
| D3 | 6, hollow buzz | 6 | −23 |
| E3 G3 G#3 A3 B3 C4 | 12, clear | 31 26 24 23 20 19 | −11 −17 +16 −13 +18 +2 |
| C#4 D4 Eb4 E4 F#4 A4 | 12, clear | 18 17 16 15 13 11 | −9 −15 −16 −11 +20 −13 |
| B4 C5 C#5 D5 Eb5 E5 F#5 | 4, clear, higher | 31 29 27 26 24 23 20 | −9 +2 +22 −15 +18 −11 +20 |
| G5 G#5 A5 B5 C6 C#6 E6 G6 | 4, clear, higher | 19 18 17 15 14 13 11 9 | +4 −7 −13 −9 +2 +22 −11 +4 |

A note can only slide to another one with the same waveform.
