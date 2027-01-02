"""Keyboards and bass notes for the scale test: the same 11 rows (scale steps 3 4 5 6 7 1 2 3 4 5 6) in 20 scales."""
import math
from s import mel,bas,N
G={12:{31,26,24,23,20,19,17,16,15,14,13,11},4:{31,29,26,24,23,20,19,18,17,15,14,11,9}} # the notes of the game now
# name, steps 1 to 7 (a step that the scale lacks is the one next to it), bass: 4 roots, 4 second notes; key (the game's) or None
OLD=[
('C major, 5 notes',[0,2,4,4,7,9,9],[0,9,5,7],[7,4,0,2],72),
('A minor',[0,2,3,5,7,7,10],[0,8,5,7],[7,0,0,10],69),
('D dorian',[0,2,3,5,7,9,10],[0,0,5,7],[7,9,0,2],74),
('C major with B',[0,2,4,4,7,9,11],[0,9,5,7],[7,4,0,2],72),
('A harmonic minor',[0,2,3,5,7,7,11],[0,8,5,7],[7,0,0,2],69),
('A minor, 5 notes',[0,3,3,5,7,7,10],[0,3,5,7],[7,10,0,10],69),
('G major',[0,2,4,5,7,9,9],[0,9,5,7],[7,4,0,2],79),
('E minor, 5 notes',[0,3,3,5,7,7,10],[0,3,5,7],[7,10,0,10],76),
('D major',[0,2,4,5,7,9,9],[0,9,5,7],[7,4,0,2],74),
('A minor, eastern',[0,2,3,6,7,7,11],[0,8,8,7],[7,0,3,2],69)]
NEW=[
('Major, best key',[0,2,4,5,7,9,11],[0,9,5,7],[7,4,0,2],None),
('Minor, best key',[0,2,3,5,7,8,10],[0,8,5,7],[7,3,0,2],None),
('Mixolydian',[0,2,4,5,7,9,10],[0,9,5,10],[7,4,0,5],None),
('Phrygian',[0,1,3,5,7,8,10],[0,8,5,10],[7,3,0,5],None),
('Spanish',[0,1,4,5,7,8,10],[0,0,5,10],[7,8,0,5],None),
('Melodic minor',[0,2,3,5,7,9,11],[0,0,5,7],[7,9,0,2],None),
('Hirajoshi',[0,2,3,3,7,8,8],[0,3,8,7],[7,8,3,2],None),
('Egyptian',[0,2,5,5,7,10,10],[0,10,5,7],[7,5,0,2],None),
('Major blues',[0,2,4,3,7,9,9],[0,9,5,7],[7,4,0,2],None),
('Kumoi',[0,2,3,3,7,9,9],[0,0,5,7],[7,9,0,2],None)]
ROWD=[2,3,4,5,6,7,8,9,10,11,12]
W=[3,1.2,2.2,1.5,2.5,1.5,1.5]  # how much each step matters
name=lambda p:N[round(p)%12]+str(round(p)//12-1)
def solve(nm,sl,b1,b2,key):
    best=None
    for t10 in ([key*20] if key else range(68*20,78*20+1)):
        t=t10/20; cost=0; rows=[]; drop=0
        have={}
        for d in ROWD:
            p=t-12+sl[d%7]+12*(d//7)
            c=min(((abs(m[0]-p),m) for m in mel if not key or m[2] in G[m[1]]),key=lambda x:x[0])
            have[d]=(p,c)
        lim=.26 if key else .27
        for d in ROWD:
            p,(e,m)=have[d]
            if e>lim:    # out of tune here: the nearest step that is not
                al=[(abs(have[x][0]-p)+(.5 if x>d else 0),x) for x in ROWD if have[x][1][0]<=lim]
                x=min(al)[1]; drop+=1; cost+=.12*W[d%7]; m=have[x][1][1]; e=have[x][1][0]; rows.append((m,have[x][0],d,1))
            else: cost+=W[d%7]*e*e; rows.append((m,p,d,0))
        B=[]
        for group,lo,hi in((b1,40.5,56),(b2,40.5,58),(b1,55,67)):
            for s in group:
                c=min((abs(m[0]-q)+(.02 if m[1]==6 else 0),abs(m[0]-q),m,q) for o in range(-6,1) for q in [t+s+12*o] if lo<=q<=hi for m in bas if m[1]==12 or hi<60 )
                e=c[1]; cost+=e*e*(1.2 if group is b1 else .8)*(1 if e<.28 else 3); B.append((c[2],c[3]))
        if best is None or cost<best[0]: best=(cost,t,rows,B,drop)
    return best
def show(s):
    c,t,rows,B,drop=solve(*s)
    al=[(m[0]-p)*100 for m,p,_,x in rows]; bb=[(m[0]-p)*100 for m,p in B]
    print('%-18s %s%+3d cost %.2f skip %d | %s | bass %s'%(s[0],name(t),(t-round(t))*100,c,drop,' '.join('%s%s%+d'%(name(p),'*' if x else '',e) for (m,p,d,x),e in zip(rows,al)),' '.join('%s%+d'%(name(p),e) for (m,p),e in zip(B,bb))))
    return t,rows,B
if __name__=='__main__':
    for s in OLD+NEW: show(s)
