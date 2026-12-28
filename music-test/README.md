# Music test

`music-test-3.bin` plays random songs, made the way Paddle Tune makes them, and you rate them. Open it in Stella and click.

- **Mouse** picks the rating: right is 3 (good, green), middle is 2 (fair, yellow), left is 1 (no, red). The walls and the digits take its color.
- **Click** keeps the rating and goes on to the next song. You need not hear a song to its end; if you do, it starts again.
- **F1** goes back one song.
- **4 key** shows the results so far. A click or F1 returns to the song.
- After 30 songs the results show by themselves. Take a screenshot. A click then starts 30 new songs, F1 goes back to song 30.

The top line shows the number of the song while it counts you in, then its six-digit code. To play that song in the game, hold F1 on the title screen, click, and enter the code.

`music-test-1.bin` is the first round, made from step 17 with its older scales and grooves.

## The results
Each bar is one song, 1 to 3 blocks high; no bar means not rated. Songs 1 to 10 are in the top row, 11 to 20 in the middle and 21 to 30 at the bottom.

The four digits at the top are the batch. All 30 songs follow from them, so a screenshot is enough to know which songs were rated:

    python3 tester/ratings.py 0100

lists them with their codes, scales, beats and keyboards. (`ratings-step17.py` is for batches rated before the keyboards changed: 6565.)

The songs are random, but in every ten each scale and each beat comes once, and the first twenty have all twenty keyboards, so that all of them get rated. The levels go from 1 to 19. The all-drum levels (5, 10, 15) are left out, because they have no tune.

`music-test-2.bin`, the version before loud and soft parts, slides and bending blocks, is the second round. The same batch has the same song codes in both.

Build: `dasm game.asm -f3 -omusic-test-3.bin -Ivcs -DRATE=1` in the folder above.
