import sys,collections,os
from py65.devices.mpu6502 import MPU
E=lambda k,d=0:int(os.environ.get(k,d))
bnd_=[0]
rom=open(sys.argv[1],'rb').read(); N=int(sys.argv[2]); seed=int(sys.argv[3]); mode=sys.argv[4]; V=int(sys.argv[5]) if len(sys.argv)>5 else 6
S={}
for l in open(sys.argv[1].replace('.bin','.sym')):
    p=l.split()
    try:S[p[0]]=int(p[1],16)
    except:pass
S.setdefault('WaveC',100)
SEL=int(os.environ.get('SEL',0)); HS=0xff4 if len(rom)>16384 else 0xff6 if len(rom)>8192 else 0xff8; BTN=int(os.environ.get('BTN',20))
TWO=E('TWO')
class Mem:
    def __init__(s): s.ram=bytearray(128); s.sc=bytearray([0x5a]*128); s.b=0; s.tim=(0,0); s.cyc=0; s.w=False; s.lines=[]; s.vs=0; s.last=0; s.rel=0; s.btn=0; s.pad=90; s.pad2=60; s.v0=0; s.au=[0]*6; s.late=0; s.bad=0
    def __getitem__(s,a):
        if a&0x1000:
            a&=0xfff
            if HS<=a<=(0xffb if len(rom)>16384 else 0xff9): s.b=a-HS
            if a<0x80: s.bad+=1; return 0
            if a<0x100: return s.sc[a-0x80]
            return rom[s.b*4096+a]
        if a&0x80:
            if a&0x200:
                if a==0x284:
                    e=s.cyc-1-s.tim[1]
                    if e<1: return s.tim[0]
                    if e<=s.tim[0]*64: return s.tim[0]-1-(e-1)//64
                    s.late+=1; return (255-(e-s.tim[0]*64-1))&255
                return (0xbf if TWO else 0x7f) if a==0x280 and s.btn else (0x3d if SEL and len(s.lines)>SEL else 0x37 if TWO==1 else 0x3f) if a==0x282 else 0xff
            return s.ram[a&0x7f]
        if a&15==9: return 0x80 if (s.cyc//76-s.rel)>=176-s.pad2 else 0
        if a&15==8: return 0x80 if (s.cyc//76-s.rel)>=s.pad else 0
        return 0
    def __setitem__(s,a,v):
        if a&0x1000:
            a&=0xfff
            if HS<=a<=(0xffb if len(rom)>16384 else 0xff9): s.b=a-HS
            if a<0x80: s.sc[a]=v
            elif a<0x100: s.bad+=1
            return
        if a&0x80:
            if a&0x200:
                if a==0x296: s.tim=(v,s.cyc)
                return
            s.ram[a&0x7f]=v; return
        if a==2: s.w=True
        elif a==0:
            if v&2 and not s.vs: s.lines.append(s.cyc//76-s.last); s.last=s.cyc//76
            s.vs=v&2
        elif 0x15<=a<=0x1a:
            s.au[a-0x15]=v
            if a==0x19: s.v0=v&15
        elif a==1 and not v&128: s.rel=s.cyc//76
tt_={S[k]:k for k in 'GameDone NoLook RowsIni RowNext WaitOS Overscan Game Judge VJudge JudgeOk Sound Fliers GameRob GameX XHit LateIn Backing GameNoD RowsVB'.split() if k in S}; lab_={}; cost_=collections.Counter(); cs_=None; calls_={}; late_=[]; dset=collections.Counter(); colr=collections.Counter(); low=[]; own={}; aud=[]; tb=[]; vt=[None,None]; vk=[0,0]; vs_=[0,0]; va=[90,90]; cred=[0,0]; prs=[]; sing=[]; pay=[0,0]; f_=0; clash={}; wrap=[]; badsh=[]; odd={}; lastv=[0,0]; bars3=0; wv={}; import random; rng=random.Random(seed); aim=None; tgt=None; since=0; vel=0; err=0
REACT=E('REACT',12); AIM=E('AIM',5)
m=Mem(); c=MPU(memory=m,pc=S['Start']); c.sp=255
r=lambda n,i=0:m.ram[S[n]-128+i]
def w(n,v): m.ram[S[n]-128]=v
sg=lambda v:v-256 if v>127 else v
nxb=lambda i:0<=i<11 and r('Kind',i)&15==5 and r('Dist',i)<=1
held=lambda i:r('Kind',i)&0x8f==0x88 and not nxb(i-1) and not nxb(i+1)
KK=lambda i:5 if held(i) else r('Kind',i)&15
def DD():
    d=sg(r('DiagD'))
    if r('DiagD')==128 or r('ArcMode')==3: return 200
    n=m.sc[S['DiagS']]&3 if r('ArcMode')==0 else 0
    while d<0 and n: d+=1; n-=1
    return d if d>=0 else 200
rowy=[5+16*(10-i) for i in range(11)]
hits=misses=0; states=[]; spare={}; minsp=255; done=0; prev=0; mx=collections.Counter(); vanish=[]; old=None; trace=[]; seq=[]; tempo=[]; hitrow=set(); wait={S['WaitVB']:0,S['WaitOS']:0}
snd=[]; drums_={}; lastd=0; dr_={S[k]-S['DrCV']:k[1:] for k in 'cKick cTomL cTomM cTomH cSnare cClap cRim cBell cHat cOpen cCrash'.split()} if 'cKick' in S else {}
skip_=collections.Counter(); shapes={}; arps={}; spl=collections.Counter()
while len(m.lines)<N:
    pc=c.pc
    if m.b==0 and pc==S['Start'] and len(m.lines)>5: print('RESTARTED at frame',len(m.lines)); break
    if E('TT') and len(m.lines)==E('TT') and pc in tt_: print('T',tt_[pc],m.b,m.tim[0]*64-(c.processorCycles-m.tim[1]),r('Phase'),c.a)
    if E('CALLS'):
        if m.b==4 and pc in(S['Extras'],S['ExtraVB']): cs_=(c.processorCycles,pc==S['Extras'],c.y)
        elif m.b in(0,1) and cs_: calls_.setdefault(cs_[1:],[]).append((c.processorCycles-cs_[0],len(m.lines),r('Phase'))); cs_=None
    if m.b==1:
        if pc==S['HitSpl']: spl[('split',r('Kind',r('PendRow'))>>7,sg(r('Dist',r('PendRow'))))]+=1
        if pc==S['Miss'] and r('Pend')&15==14: spl[('missed',len(m.lines),r('Pend')>>7,hex(r('Kind',r('PendRow'))),sg(r('Dist',r('PendRow'))),r('Phase'))]+=1
        if pc==S['SndSkip'] and prev==S['SndSkip']-5: skip_[(r('Playing'),r('Phase'))]+=1
        if pc==S['LateIn']: late_.append((len(m.lines),m.sc[S['LateR']]))
        if pc==S['Hit']: aud.append([len(m.lines),r('PendRow'),r('Pend'),0]);hits+=1; wv.setdefault(m.sc[S['WaveC']]//8,[0,0])[1]+=1; hitrow.add(r('PendRow')); seq.append((r('BBar'),r('BStep'),r('PendRow'),r('Pend')))
        elif pc==S.get('Credit') and TWO==2: cred[c.x]+=1
        elif pc==S.get('VSecond') and TWO==2: prs.append(len(m.lines))
        elif pc==S.get('VNew') and TWO==2 and r('Pend'): sing.append(1)
        elif pc==S['Miss']: misses+=1; a_=wv.setdefault(m.sc[S['WaveC']]//8,[0,0]); a_[0]+=1; a_[1]+=1; hitrow.add(r('PendRow')); seq.append((r('BBar'),r('BStep'),'miss',r('Pend')))
    elif m.b==2 and pc==S['VPay'] and TWO==2: pay[c.x]+=1
    elif m.b==0 and pc in wait and not(pc<prev<=pc+4):
        cart=lambda n,i=0:m.sc[S[n]+i]; k=(('VB','OS')[pc==S['WaitOS']],r('Playing'));v_=m.tim[0]*64-(c.processorCycles-m.tim[1]); low.append((v_,k[0],r('Phase'),len(m.lines),r('BStep'),r('BBar'),m.sc[S['WaveC']]//8,[hex(r('Kind',i)) for i in range(11) if r('Kind',i)])) if k[1]==1 else None; spare[k]=min(spare.get(k,9999),m.tim[0]*64-(c.processorCycles-m.tim[1]))
    elif m.b==0 and pc==S['MainLoop']:
        if E('SND')<=len(m.lines)<E('SND')+E('SN'): snd.append((r('BBar'),r('BStep'),*[v&k for v,k in zip(m.au,(15,15,31,31,15,15))]))
        if m.sc[S['DrumL']] and r('Playing')==1 and 0<=r('BBar')<8:
            q_=m.sc[S['Drum0']]
            if q_-1 in dr_ and q_-1!=lastd: drums_.setdefault(r('BStep')&7,collections.Counter())[dr_[q_-1]]+=1
            lastd=q_-1
        if E('EV') and len(m.lines)>=E('EV') and len(m.lines)<E('EV')+E('EN',60):
            print('E%d st%d.%d ph%d D%d S%02x row%02x P0 %d,%d pic%d M0 %d,%d au %d/%d/%d dec%d pad%d h%d wh%d sn%x sc%x'%(len(m.lines),r('BBar'),r('BStep'),r('Phase'),sg(r('DiagD')),m.sc[S['DiagS']],r('DiagRow'),m.sc[S['P0X']],m.sc[S['P0Y']],m.sc[S['P0G']],m.sc[S['M0X']],m.sc[S['M0Y']],m.au[0],m.au[2],m.au[4]&15,r('Dec0'),r('PadTop'),r('PadH'),cart('WideH'),cart('ShNew'),cart('ShCur')),' '.join('%d:%x@%d'%(i,r('Kind',i),sg(r('Dist',i))) for i in range(11) if r('Kind',i)))
        for q in aud[-3:]: q[3]=max(q[3],m.v0) if q[0]>=len(m.lines)-3 else q[3]
        if r('Playing')==1:
            x_=cart('TempoB')
            if tb and tb[-1][0]!=x_ and r('BBar')<8: tb.append((x_,r('BBar'),r('BStep'),r('Dec0')))
            elif not tb: tb.append((x_,0,0,9))
            elif r('BBar')>=8 : tb[-1]=(x_,)+tb[-1][1:]
        if E('WAVE') and r('Playing')==1: m.sc[S['WaveC']]=E('WAVE')*8
        f=len(m.lines); m.btn=BTN+seed<=f<BTN+4+seed and not E('IDLE')
        st=(r('Playing'),r('SongNo'))
        if not states or states[-1][1:]!=st: states.append((f,)+st)
        if st[0]==1:
            if E('START') and not done: done=1; w('SongNo',E('START')-1); w('Playing',3); w('Timer',0)
            if E('HUM2'): m.sc[S['Comp']]=0
            if E('SHORT') and r('Sects')<128: w('Sects',0)
            now=[(r('Kind',i),sg(r('Dist',i))) for i in range(11)]
            if old:
                for i in range(11):
                    a,b=old[i],now[i]
                    if a[0] and a[0]&15!=8 and (b[0]==0 or b[0]&15!=a[0]&15 and b[0]&15!=8) and i not in hitrow and a[1]>0: vanish.append((f,i,a,b))
            old=now; hitrow=set()
            if tempo[-1:]!=[r('Tempo')]: tempo.append(r('Tempo'))
        else: old=None
        if r('DiagD')==9 and r('Phase')==5: dset[m.sc[S['DiagS']]]+=1
        if E('TRACE') and r('DiagD')!=0x80: trace.append((f,r('ArcMode'),r('DiagX'),r('DiagY'),sg(r('DiagD'))))
        if mode=='bad': m.pad=5
        else:
            best=None
            for i in range(11):
                k=KK(i); d=0 if held(i) else sg(r('Dist',i))
                if k and k not in(8,12) and d+(k if k<5 else 1)>0 and (best is None or d<best[0]): best=(d,rowy[i])
            d=DD()
            if d<128 and r('ArcMode')!=3 and (best is None or d<best[0]): best=(d,rowy[r('DiagRow')&15])
            if best and mode=='bot' and not TWO: t=best[1]+5; m.pad+=max(-V,min(V,t-m.pad))
            if TWO==2 and st[0]==1 and mode!='bad':
                # both players go for the next note; of two at once, one each
                L=[]
                for i in range(11):
                    k=KK(i); d=0 if held(i) else sg(r('Dist',i))
                    if k and k not in(8,12) and d+(k if k<5 else 1)>0: L.append((max(0,d) if k==5 or k<5 else d,rowy[i]+5))
                if DD()<128: L.append((DD(),rowy[r('DiagRow')&15]+5))
                L.sort()
                if m.sc[S['ColL']] and mode!='sloppy' and m.sc[S['Alive']]==3:
                    for q_,nm in((0,'pad'),(1,'pad2')):
                        M_=sorted((max(0,sg(r('Dist',i))),rowy[i]+5) for i in range(11) if r('Kind',i)&15 not in(0,8,12) and sg(r('Dist',i))+(r('Kind',i)&15 if r('Kind',i)&15<5 else 1)>0 and (r('Kind',i)&15==5 or r('Kind',i)>>6&1==q_))
                        if M_: setattr(m,nm,getattr(m,nm)+max(-V,min(V,M_[0][1]-getattr(m,nm))))
                elif L:
                    if L[0][0]==0 and r('Phase')>4 and len(L)>1: pass
                    T=[y for d,y in L if d==L[0][0]]; y0=min(T,key=lambda y:abs(y-m.pad)); T2=[y for y in T if y!=y0]; y1=T2[0] if T2 else y0
                    if mode=='sloppy':
                        for q_ in(0,1):
                            if rng.random()<.02: vt[q_]=rng.randrange(8,170) if rng.random()<.4 else None
                        y0=vt[0] or y0; y1=vt[1] or y1
                        if E('GOD',1):
                            for q_ in(0,1):
                                if m.ram[S['Meter']-128+q_]<8: m.ram[S['Meter']-128+q_]=12
                    if mode=='human':
                        for q_,y_ in((0,y0),(1,y1)):
                            if vk[q_]!=y_: vk[q_]=y_; vs_[q_]=0
                            vs_[q_]+=1
                            if vs_[q_]==REACT: va[q_]=y_+rng.gauss(0,AIM)
                        y0=va[0]; y1=va[1]
                    m.pad+=max(-V,min(V,y0-m.pad))
                    if not E('P2BAD'): m.pad2+=max(-V,min(V,y1-m.pad2))
            elif TWO==1 and st[0]==1 and mode in('bot','human','sloppy'):
                L=[]
                for i in range(11):
                    k=KK(i); d=0 if held(i) else sg(r('Dist',i))
                    if k and k not in(8,12) and d+(k if k<5 else 1)>0: L.append((max(0,d) if k==5 or k<5 else d,rowy[i],i,k))
                if DD()<128: L.append((DD(),rowy[r('DiagRow')&15],-1,0))
                if m.sc[S['ColL']] and mode!='sloppy':
                    for q_,nm in((0,'pad'),(1,'pad2')):
                        M_=sorted((max(0,sg(r('Dist',i))),rowy[i]+5) for i in range(11) if r('Kind',i)&15 not in(0,8,12) and sg(r('Dist',i))+(r('Kind',i)&15 if r('Kind',i)&15<5 else 1)>0 and (r('Kind',i)&15==5 or r('Kind',i)>>6&1==q_))
                        if M_: setattr(m,nm,getattr(m,nm)+max(-V,min(V,M_[0][1]-getattr(m,nm))))
                    L=[]
                L.sort(); hp=r('PadH')/2; tg=[None,None]
                # each new ball goes to the free paddle that is nearer, and stays with it
                for d_,y_,i_,k_ in L:
                    if d_>8: continue
                    t_=y_+5
                    a_=own.get((i_,y_))
                    if a_ is None or i_==-1 and False: 
                        c0=abs(t_-(tg[0] if tg[0] is not None else m.pad)); c1=abs(t_-(tg[1] if tg[1] is not None else m.pad2))
                        busy=[tg[0] is not None and abs(t_-tg[0])>hp, tg[1] is not None and abs(t_-tg[1])>hp]
                        a_=0 if busy[1] and not busy[0] else 1 if busy[0] and not busy[1] else int(c1<c0)
                    if tg[a_] is None: tg[a_]=t_
                sp_=V if mode!='sloppy' else V*rng.random()
                for p_,nm in((0,'pad'),(1,'pad2')):
                    if tg[p_] is not None: setattr(m,nm,getattr(m,nm)+max(-sp_,min(sp_,tg[p_]-getattr(m,nm))))
                if mode=='sloppy' and E('GOD',1) and r('Meter')<8: w('Meter',12)
            elif mode=='sloppy':
                if rng.random()<.03: tgt=rng.randrange(8,170) if rng.random()<.5 else None
                w_=tgt if tgt is not None else (best[1]+5 if best else m.pad)
                m.pad+=max(-V,min(V,w_-m.pad))
                if E('GOD',1) and r('Meter')<8: w('Meter',12)
            if E('LATE'):
                for i in range(11):
                    if r('Kind',i)&15==14 and sg(r('Dist',i)) in(2,1,0,-1):
                        wd=r('Kind',i)>>7; d_=sg(r('Dist',i))
                        m.pad=rowy[i]+5 if (d_==-1 and r('Phase')>1 or d_==0 and not wd and r('Phase')>5) else (rowy[i]+90)%170
                        if TWO: m.pad2=m.pad
            if mode=='human' and not TWO:
                # notices a new target after REACT frames, aims with some error,
                # and closes in like a hand on a mouse, at most V lines a frame
                key=best and (best[1])
                if key!=tgt: tgt=key; since=0
                since+=1
                if since==REACT and best: aim=best[1]+5+rng.gauss(0,AIM)
                if aim is not None:
                    want=max(-V,min(V,(aim-m.pad)*.3)); vel+=max(-2.5,min(2.5,want-vel)); m.pad+=vel
    if E('RDUMP') and pc==S['MainLoop'] and m.b==0 and E('RDUMP')-E('RN',100)<=len(m.lines)<=E('RDUMP') and len(m.lines)%4==0: print('R',len(m.lines),r('BStep'),r('Phase'),'rob',cart('Rob1'),cart('Rob2'),'e',cart('RobE'),'comp',cart('Comp'),'two',cart('Two'),'pad',r('PadTop'),cart('PadTop2'),'h',r('PadH'),r('PadH2'),'tmp',[(rowy[i],hex(r('Kind',i)),sg(r('Dist',i))) for i in range(11) if r('Kind',i)])
    if E('KDUMP') and pc==S['MainLoop'] and m.b==0 and E('KDUMP')-130<=len(m.lines)<=E('KDUMP') and len(m.lines)%10==0: print('K',len(m.lines),r('BStep'),r('Phase'),[(i,hex(r('Kind',i)),sg(r('Dist',i))) for i in range(11) if r('Kind',i)])
    if pc==S['WaitVB'] and m.b==0 and r('Playing')==1 and prev!=pc and f_!=len(m.lines):
        f_=len(m.lines)
        if E('TRI') and m.sc[S['DiagS']]&3==2 and f_%8==0: print('TRI',f_,'P0',m.sc[S['P0X']],m.sc[S['P0Y']],hex(m.sc[S['P0G']]),'M0',m.sc[S['M0X']],m.sc[S['M0Y']],'D',sg(r('DiagD')),hex(r('DiagRow')))
        if m.sc[S['ColL']] and m.sc[S['Alive']]==3:
            for i in range(11):
                k=r('Kind',i); c_=m.sc[S['ColR']+i]
                if k&15 in(1,2,3,4,9,10,11,13) and sg(r('Dist',i))<8:
                    colr[(k>>6&1,hex(c_))]+=1
        nb=[(i,sg(r('Dist',i)),r('Kind',i)) for i in range(11) if r('Kind',i)&15==5 and -3<sg(r('Dist',i))<=8]
        if E('BND'):
            kk=[(i,hex(r('Kind',i)),sg(r('Dist',i))) for i in range(11) if r('Kind',i)&15==5 or r('Kind',i)&0x8f==0x88]
            if any(q[0]+1==p[0] for q in kk for p in kk) or bnd_[0]:
                bnd_[0]=bnd_[0]-1 if not any(q[0]+1==p[0] for q in kk for p in kk) else 14
                if f_%3==0: print('BND',f_,r('BBar'),r('BStep'),r('Phase'),kk,'pad',m.pad if 0 else r('PadTop'),'au',m.au[0]&15,m.au[2]&31,m.au[4]&15)
        ks=[r('Kind',i) for i in range(11)]; ds=[sg(r('Dist',i)) for i in range(11)]
        for i in range(11):
            k=ks[i]&15
            if k==0 and ks[i]: odd.setdefault('empty',(f_,i,ks[i]))
            if k in(6,7): odd.setdefault('kind',(f_,i,ks[i]))
            if k and k!=8 and ds[i]<-6: odd.setdefault('ghost',(f_,i,ks[i],ds[i]))
            if k==12:
                ok=ds[i]<-1 or any(ks[c]&0x4f==0x45 and ds[c] in(ds[i],ds[i]-1) for c in range(max(0,i-6),i)) or any(ks[c]&15==8 for c in range(max(0,i-6),i))
                if not ok: odd.setdefault('orphan',[]).append((f_,list(zip(ks,ds))))
        for i in range(11):
            if ks[i]&0x4f==0x45 and ds[i]>0:
                sh_=tuple((j-i,ds[j]-ds[i],ks[j]>>4&3) for j in range(i+1,min(11,i+7)) if ks[j]&15==12 and ds[j]-ds[i] in(0,1))
                if ds[i]==4: shapes.setdefault((ks[i]>>4&3,)+sh_,set()).add(f_//40)
                if not sh_: odd.setdefault('alone',[]).append((f_,i))
        nb.sort(key=lambda q:q[1])
        for k in range(1,len(nb)):
            if nb[k][1]-nb[k-1][1]<4: clash[(f_,tuple(nb))]=1
        ext=[]
        for i in range(11):
            if 'ShapeTb' not in S: break
            cp=m.sc[22+i]; p=m.sc[i]; sh=((m.sc[33+i]|S['ShapeTb']&0xff00)+rowy[i]-S['ShapeTb'])
            if sh%11 or not 0<=sh<143: badsh.append((f_,i,sh)); continue
            sh//=11
            if sh and cp&7==7 and sh<9:
                y=[q for q in range(160) if rom[S['PTab']-0xf000+q]==p][:1]
                if y and y[0]+4*sh>161: wrap.append((f_,i,y[0],'wide',sh))
            if not sh or cp&7==7: continue
            y=[q for q in range(160) if rom[S['PTab']-0xf000+q]==p][:1]
            n=[1,2,2,3][cp&3] if cp&7<4 else 1
            if cp&7==5 and y and y[0]>145: wrap.append((f_,i,y[0],'dbl'))
            if y and y[0]+16*(n-1)+(8 if sh>7 else sh)>160: wrap.append((f_,i,y[0],n,r('Kind',i)))
        bars3=max(bars3,len(nb))
    if m.b==0 and pc==S['MainLoop'] and r('Playing')==1 and m.sc[S['Arp']]<128 and any(r('Kind',i)&15==8 for i in range(11)):
        q_=arps.setdefault((len(m.lines)-1)//60,[]); z_=m.sc[S['ArpI']]&7
        if q_ and q_[-1][0]==z_: q_[-1][1]+=1
        else: q_.append([z_,1])
    if E('PROF') and len(m.lines)==E('PROF')-0:
        if not lab_:
            lst=open(sys.argv[1].replace('.bin','.lst')).read().split('\n'); import re as re_
            bk=-1
            for l_ in lst:
                q_=l_[7:].split() if len(l_)>8 else []
                t_=re_.match(r'\s*\d+\s+([0-9a-fU]{4,5})\s+(?:(?:[0-9a-f]{2} ){1,}[0-9a-f]{0,2}\*?)?\s*\t*([A-Za-z]\w*)',l_)
                u_=re_.search(r'BANK (\d):',l_)
                if u_: bk=int(u_.group(1))
                if t_ and t_.group(2) in S and S[t_.group(2)]&0xf000==0xf000: lab_[(bk,S[t_.group(2)])]=t_.group(2)
        pb_=m.b; pp_=pc
    prev=pc; b=c.processorCycles; m.cyc=b; c.step(); m.cyc=c.processorCycles
    if E('PROF') and len(m.lines)==E('PROF') and lab_:
        z_=max((q for q in lab_ if q[0]==pb_ and q[1]<=pp_),default=None); cost_[(pb_,lab_.get(z_))]+=c.processorCycles-m0_ if False else m.cyc-b
    if len(m.lines)>2: minsp=min(minsp,c.sp)
    if c.processorCycles-lastv[0]>76*3000: print('HANG pc',hex(c.pc),'bank',m.b,'frame',len(m.lines),'x',c.x,'y',c.y,'sp',c.sp,bytes(m.ram).hex()); break
    if len(m.lines)!=lastv[1]: lastv=[c.processorCycles,len(m.lines)]
    if m.w:
        x=c.processorCycles%76; mx[x or 76]+=1
        if x: c.processorCycles+=76-x
        m.w=False
print([(q,z) for q,z in enumerate(m.lines) if z!=262]);print(mode,seed,'lines',dict(collections.Counter(m.lines[2:])),'spare',spare,'sp',hex(minsp),'hits',hits,'miss',misses,'late',m.late,'badSC',m.bad,'maxline',max(mx))
print(' states',states,'CREDITS',cred,'score %02X%02X%02X'%(r('Score',2),r('Score',1),r('Score')),'tempo',tempo,'VANISH',vanish[:4],len(vanish))
if E('SEQ'): print(' '.join('%s.%s:%s/%s'%q for q in seq[-E('SEQ'):]))
if E('TRACE'): print(trace[:E('TRACE')])

print('CLASH',len(clash),list(clash)[:3],'WRAP',len(wrap),wrap[:4],'maxbars',bars3,'BADSHAPE',badsh[:3])
print('WAVES',{k:'%d/%d'%tuple(v) for k,v in sorted(wv.items())})

if E('BITS'):
    for r_ in range(11): print(''.join('#' if q else '.' for b in range(6) for q in ([m.sc[b*11+r_]>>(4+k)&1 for k in range(4)] if b%3==0 else [m.sc[b*11+r_]>>(7-k)&1 for k in range(8)] if b%3==1 else [m.sc[b*11+r_]>>k&1 for k in range(8)])))

for k_,v_ in odd.items(): print('ODD',k_,len(v_),str(v_[:2] if isinstance(v_,list) else v_)[:400])

if E('LOW'):
  for q in ('OS','VB'):
    for z in sorted([x for x in low if x[1]==q],key=lambda x:x[0])[:E('LOW')]: print(z)

print('LATE',len(late_),late_[:6],'SETS',dict(dset),'COLOUR',dict(colr)); print('SILENT',[q for q in aud if q[3]<5][:5],'of',len(aud)); print('BEAT',tb[:40])

if TWO==2: print('PLAYERS caught',cred,'paid',pay,'scores',['%02X%02X%02X'%tuple(m.ram[S['Score']-128+o+k] for k in(2,1,0)) for o in(0,3)],'energy',r('Meter'),r('Meter',1),'pairs',len(prs),'of',len(sing),prs[:6],'alive',m.sc[S['Alive']])

print('SHAPES',{k:len(v) for k,v in shapes.items()}); print('SPLITS',dict(spl)); print('ARPS',[' '.join('%d:%d'%tuple(q) for q in v) for v in list(arps.values())[:14]])

if E('CALLS'):
  for k_,v_ in sorted(calls_.items()): print('CALL',k_,len(v_),sorted(v_)[-4:])

if E('PROF'): print(' '.join('%s:%s=%d'%(k_[0],k_[1],v_) for k_,v_ in cost_.most_common(60)))

if drums_: print('DRUMS',{k:dict(v) for k,v in sorted(drums_.items())})
if E('SND'):
    print('bar.step: voice0 wave/pitch/volume | voice1')
    for q in snd: print('%d.%d %2d/%2d/%2d | %2d/%2d/%2d'%(q[0],q[1],q[2],q[4],q[6],q[3],q[5],q[7]))
print('SOUND SKIPPED',dict(skip_))
