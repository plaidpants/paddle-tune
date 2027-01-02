import math
# all chip notes: melody voices 12,4 (plus 1,6 in the low part); pitch in semitones re A4=440
def st(f): return 69+12*math.log2(f/440)
CLK=31440 # NTSC
mel=[(st(5240/(f+1)),12,f) for f in range(8,32)]+[(st(15720/(f+1)),4,f) for f in range(7,32)]
bas=[(st(2096/(f+1)),1,f) for f in range(10,32)]+[(st(1014/(f+1)),6,f) for f in range(3,16)]+[(st(5240/(f+1)),12,f) for f in range(11,32)]
T={'major':[0,2,4,5,7,9,11],'mixolydian':[0,2,4,5,7,9,10],'lydian':[0,2,4,6,7,9,11],'dorian':[0,2,3,5,7,9,10],'minor':[0,2,3,5,7,8,10],
'phrygian':[0,1,3,5,7,8,10],'harm minor':[0,2,3,5,7,8,11],'mel minor':[0,2,3,5,7,9,11],'spanish':[0,1,4,5,7,8,10],'double harm':[0,1,4,5,7,8,11],
'hung minor':[0,2,3,6,7,8,11],'lydian dom':[0,2,4,6,7,9,10],
'minor pent':[0,3,5,7,10],'major pent':[0,2,4,7,9],'hirajoshi':[0,2,3,7,8],'in':[0,1,5,7,8],'insen':[0,1,5,7,10],'egyptian':[0,2,5,7,10],
'blues':[0,3,5,6,7,10],'major blues':[0,2,3,4,7,9],'hex minor':[0,2,3,5,7,10],'hex major':[0,2,4,5,7,9],'kumoi':[0,2,3,7,9],'prometheus':[0,2,4,6,9,10],'harm major':[0,2,4,5,7,8,11]}
N='C C# D Eb E F F# G G# A Bb B'.split()
if __name__=='__main__':
  for nm,s in T.items():
    res=[]
    for k in range(64*10,80*10):
        t0=k/10
        # three notes below the tonic, and 8 above, as many rows as the span 3..6' has
        rows=[t0+12*o+d for o in(-1,0,1) for d in s]
        rows=[r for r in rows if t0-9<=r<=t0+9.5]
        e=[];ok=0
        for r in rows:
            m=min(mel,key=lambda m:abs(m[0]-r)); e.append(m[0]-r)
        res.append((math.sqrt(sum(x*x for x in e)/len(e)),max(map(abs,e)),t0,[round(x*100) for x in e]))
    res.sort(key=lambda r:r[0]+r[1]/3)
    seen=[]
    print(nm)
    for r in res:
        if all(abs(r[2]-q)>.6 for q in seen):
            seen.append(r[2]); print('   rms %3d max %3d  %s%+d %s'%(r[0]*100,r[1]*100,N[round(r[2])%12]+str(round(r[2])//12-1),round((r[2]-round(r[2]))*100),r[3]))
        if len(seen)==3: break
