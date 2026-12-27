# ui.py rom frames "frame:act ..." acts: B button (4 frames), S select n frames 'S30', P pad line 'P80', D dump
import sys,os
rom_,N_,scr=sys.argv[1:4]; sys.argv=['x',rom_,N_,'5','bot','9']
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'tester.py')).read(); src=src[:src.index("while len(m.lines)<N:")]
exec(compile(src,'s','exec'))
class M2(Mem):
    sel=0
    def __getitem__(s,a):
        if a==0x282 and s.sel: return 0x3d
        if a==0x280 and getattr(s,'b2',0): return Mem.__getitem__(s,a)&0xBF
        return Mem.__getitem__(s,a)
import re
FB=sum([[0]*4,[11]*8,[22]*8,[33]*4,[44]*8,[55]*8],[]); FM=[16,32,64,128,128,64,32,16,8,4,2,1,1,2,4,8,16,32,64,128]*2
m=M2(); c.memory=m
ev=[(int(x.split(':')[0]),x.split(':')[1]) for x in scr.split()]
bu=se=bt=0; last=None; f0=-1; bad=0; sk=[]; auto=0
FR=[]; SQ=[]; OL=[0]*11
while len(m.lines)<N:
    f=len(m.lines)
    if f!=f0:
        f0=f; bu-=1; se-=1
        for g,a in ev:
            if g==f:
                if a[0]=='B': bu=4
                if a[0]=='T': bt=4
                if a[0]=='S': se=int(a[1:])
                if a[0]=='P': m.pad=int(a[1:])
                if a[0]=='A': auto=int(a[1:])
                if a[0]=='X': w('Sects',0); 
                if a[0]=='K': w('Meter',0)
                if a[0]=='D': print(f,'DUMP',[hex(r('Kind',i)) for i in range(11)],r('PadTop'),r('PadH'))
        m.btn=bu>0; m.b2=bt>0; bt-=1; m.sel=se>0
        digs=''.join('0123456789L '[m.sc[S['Digs']+i]] if m.sc[S['Digs']+i]<12 else '?' for i in range(6))
        if r('Playing')==1 and (m.sc[S['StartLv']],r('SongNo'))!=getattr(m,'z',0) and m.sc[S['Style']]<10 and f>40 and r('BBar')>127 and m.sc[S['StartLv']]<30:
            m.z=(m.sc[S['StartLv']],r('SongNo')); print('SONG %d %02d%02X%02X %d %d batch %02X%02X'%(m.z[0]+1,m.z[1]+1,m.sc[S['SongSd']],m.sc[S['SongSd']+1],m.sc[S['ScOfs']]//11,m.sc[S['Style']],m.sc[S['Batch']],m.sc[S['Batch2']]))
        st=(r('Playing'),r('SongNo'),'%02X%02X'%(m.sc[S['SongSd']],m.sc[S['SongSd']+1]),hex(m.sc[S['Comp']]),m.sc[S['Style']],m.sc[S['ScOfs']]//11,digs if digs.strip() and r('Playing')!=1 else '')
        key=st[:6]+((digs.replace(' ','')),) if r('Playing')!=1 else st
        if key!=last: print(f,*st, 'pad',r('PadTop'),'au',m.au[0],m.au[2],m.au[4]&15); last=key
        if auto>=2: w('Meter',16)
        if r('Playing')==1:
            now=[(r('Kind',i),r('Dist',i)) for i in range(11)]
            for i in range(11):
                if now[i][1]==9 and now[i][0] and now[i]!=OL[i]: SQ.append((r('Sects'),r('CBar'),r('CStep'),i,now[i][0]))
            OL[:]=now
        if auto in(1,3) and r('Playing')==1:
            i=min((r('Dist',i),i) for i in range(11) if r('Kind',i))[1] if any(r('Kind',i) for i in range(11)) else 5
            HN=(r('BStep')+16*r('BBar'))
            m.pad=rowy[i]+5 if auto!=3 or (HN*7+HN//5)%16>1 else (rowy[i]+90)%170
    if m.b==0 and c.pc==S['Start'] and f>5: print('RESTART',f); break
    m.cyc=c.processorCycles; c.step(); m.cyc=c.processorCycles
    if m.w:
        x=c.processorCycles%76
        if x: c.processorCycles+=76-x
        m.w=False
open('/tmp/sq%s'%auto,'w').write('\n'.join(map(str,SQ)))
print("RATES","".join(str((([r("Score",k) for k in range(6)]+[m.sc[S["HiScore"]],m.sc[S["HiScore"]+1]])[i//4]>>(2*(i%4)))&3) for i in range(30)))
for q in range(11): print("".join(".#"[bool(m.sc[int(FB[x])+q]&int(FM[x]))] for x in range(40)))
print('not 262:',[(q,z) for q,z in enumerate(m.lines) if z!=262][:8], 'score %02X%02X%02X'%(r('Score',2),r('Score',1),r('Score')))
