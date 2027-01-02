#!/usr/bin/env python3
"""ratings.py 1 32132...[20 ratings]  [2 ...]: names the scales of a results screen of scale-test-1.bin, for tune 1 to 4 (the number on top)"""
import sys
S=['C major, 5 notes', 'A minor', 'D dorian', 'C major with B', 'A harmonic minor', 'A minor, 5 notes', 'G major', 'E minor, 5 notes', 'D major', 'A minor, eastern', 'Major, best key', 'Minor, best key', 'Mixolydian', 'Phrygian', 'Spanish', 'Melodic minor', 'Hirajoshi', 'Egyptian', 'Major blues', 'Kumoi']
P=[[5, 14, 17, 2, 13, 18, 8, 4, 12, 0, 11, 10, 3, 15, 6, 16, 7, 1, 19, 9], [7, 15, 1, 10, 3, 11, 9, 0, 17, 16, 2, 8, 18, 19, 6, 14, 4, 5, 13, 12], [10, 3, 5, 12, 15, 4, 19, 18, 9, 0, 17, 1, 2, 13, 14, 8, 16, 6, 7, 11], [11, 14, 1, 6, 17, 7, 15, 0, 9, 18, 5, 3, 10, 2, 16, 12, 8, 4, 13, 19]]
a=sys.argv[1:]; T={}
for t,r in zip(a[::2],a[1::2]):
    for k,x in enumerate(r.replace('/','').replace(' ','')): T.setdefault(P[int(t)-1][k],[]).append(int(x))
for v,k in sorted(((sum(y for y in x if y)/max(1,len([y for y in x if y])),k) for k,x in T.items()),reverse=True): print('%.1f %-18s %s %s'%(v,S[k],'in the game now' if k<10 else 'new',T[k]))
