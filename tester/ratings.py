#!/usr/bin/env python3
"""Lists the 30 songs of a batch of the music test ROM, as RtSong in game.asm makes them.
ratings.py 1234 [30 ratings, 0 to 3]"""
import sys
SCALES=['C major, 5 notes', 'A minor', 'D dorian', 'C major with B', 'A harmonic minor', 'A minor, 5 notes', 'G major', 'E minor, 5 notes', 'D major', 'A minor, eastern']
KEYS=['split middle', 'low', 'middle', 'split middle', 'split middle', 'middle', 'high', 'split middle', 'split middle', 'split middle', 'high', 'split middle', 'split middle', 'high', 'middle', 'split middle', 'split low', 'high', 'split high', 'middle']
GROOVES=['pop', 'samba', 'disco', 'waltz', 'habanera', 'bossa', 'slow 12/8', 'house', 'ballad 12/8', 'dembow']
LEVELS=[0,1,2,3,5,6,7,8,10,11,12,13,15,16,17,18]
def bcd(v):
    if v&15>9: v-=6
    return v if v<0xA0 else v-0x60
def songs(batch):
    b1,b2=int(batch[:2],16),int(batch[2:],16); out=[]
    for i in range(30):
        lo,hi=(i<<3&255)^b1,i^b2|0x80
        for _ in range(8):
            c=lo&1; lo=lo>>1|(hi&1)<<7; hi>>=1
            if c: hi^=0xB4
        d=bcd(hi)&0xFE|(i^b2^(10<=i<20))&1
        n=LEVELS[lo&15]; sc=(3*i+(b1>>4))%10; gr=(7*i+(b1&15)+4*(i//10))%10
        out.append(('%02d%02X%d%d'%(n+1,d,(gr-3*n)%10,(sc-n)%10),SCALES[sc],GROOVES[gr],KEYS[sc+10*(d&1)]))
    return out
if __name__=='__main__':
    r=sys.argv[2] if len(sys.argv)>2 else ''
    for i,(c,s,g,k) in enumerate(songs(sys.argv[1])): print('%2d %s  %-18s %-12s %-12s %s'%(i+1,c,s,g,k,r[i:i+1]))
