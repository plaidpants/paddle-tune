# scales and grooves -> tables
P={'F2':(1,23),'A2':(1,18),'B2':(1,16),'C3':(1,15),'D3':(6,6),'E3':(12,31),'G3':(12,26),'A3':(12,23),'B3':(12,20),'C4':(12,19),'D4':(12,17),'E4':(12,15),'F4':(12,14),'A4':(12,11),
 'B4':(4,31),'C5':(4,29),'C#5':(4,27),'D5':(4,26),'Eb5':(4,24),'E5':(4,23),'F#5':(4,20),'G5':(4,19),'G#5':(4,18),'A5':(4,17),'B5':(4,15),'C6':(4,14),'E6':(4,11),'G6':(4,9)}
VB={12:0,1:0x40,4:0x80,6:0xC0}
enc=lambda n:VB[P[n][0]]|P[n][1]
P.update({'C2':(1,31),'F3':(1,11),'F#4':(12,13),'Eb4':(12,16),'G#3':(12,24),'B6':(4,7),'C#3':(1,14),'G#2':(1,19),'C#4':(12,18),'C#6':(4,13)})
# name, chords 0 to 3, bass (root, fifth or so, high), last bass note, and two
# keyboards: rows from the bottom up, | = where it is split, then what the low
# part does: b = bass notes on the beats named, a = answers there
S=[
('C major, 5 notes','C E G,A C E,F A C,G B D','C3 A2 F2 B2','G3 E3 C3 D3','C4 A3 A3 B3','C3',
 'A2 C3 D3 E3 G3 | C5 D5 E5 G5 A5 C6','b','A3 C4 D4 E4 A4 C5 D5 E5 G5 A5 C6',''),
('A minor','A C E,C E G,F A C,E G B','A2 C3 F2 B2','E3 G3 C3 E3','A3 C4 A3 B3','A2',
 'A2 C3 D3 E3 G3 A3 B3 C4 D4 E4 A4','','F2 A2 C3 E3 G3 | A4 B4 C5 E5 G5 A5','a'),
('E phrygian','E G B,C E G,A C E,B D F','E3 C3 A2 D3','B2 G3 E3 A3','E4 C4 A3 D4','E3', # (no F: the chip has none up high)
 'E4 A4 B4 C5 D5 E5 G5 A5 B5 C6 E6','','A2 B2 D3 E3 G3 | E5 G5 A5 B5 C6 E6','a'),
('C major with B','C E G,A C E,F A C,G B D','C3 A2 F2 B2','G3 E3 C3 D3','C4 A3 A3 B3','C3',
 'A2 B2 C3 E3 G3 | C5 D5 E5 G5 B5 C6','b','A3 C4 D4 E4 B4 C5 D5 E5 G5 B5 C6',''),
('A harmonic minor','A C E,D F A,F A C,E G# B','A2 D3 F2 B2','E3 A2 C3 E3','A3 D4 A3 B3','A2',
 'F2 A2 B2 C3 E3 | A4 B4 C5 E5 G#5 A5','b','G#3 A3 B3 C4 E4 A4 B4 C5 D5 E5 G#5',''),
('A minor, 5 notes','A C E,C E G,D A,E G','A2 C3 D3 E3','E3 G3 A2 B2','A3 C4 D4 E4','A2',
 'G3 A3 C4 D4 E4 A4 C5 D5 E5 G5 A5','','A2 C3 D3 E3 G3 | A4 C5 D5 E5 G5 A5','b'),
('G major','G B D,E G B,C E G,D F# A C','G3 E3 C3 D3','D3 B2 G3 A2','D4 B3 C4 D4','G3',
 'B3 D4 E4 B4 D5 G5 A5 B5 C6 E6 G6','','B2 D3 E3 G3 | D5 G5 A5 B5 C6 E6 G6','b'),
('E minor, 5 notes','E G B,G B D,A E,B D','E3 G3 A2 B2','B2 D3 E3 D3','E4 D4 A3 B3','E3',
 'A2 B2 D3 E3 G3 | E4 A4 B4 D5 E5 G5','a','D4 E4 A4 B4 D5 E5 G5 A5 B5 E6 G6',''),
('E mixolydian','E G# B,C# E G#,A C# E,B D F#','E3 C#3 A2 D3','B2 G#2 E3 A3','E4 C#4 A3 D4','E3',
 'E4 A4 B4 C#5 D5 E5 F#5 G#5 A5 B5 C#6','','G#3 A3 B3 C#4 D4 E4 F#4 A4 | E5 G#5 B5','t'),
('A minor, eastern','A C E,C E G#,F A C Eb,E G# B','A2 C3 F2 B2','E3 E3 C3 E3','A3 C4 A3 B3','A2',
 'A2 B2 C3 E3 G#3 | A4 B4 C5 Eb5 E5 G#5','b','G#3 A3 C4 Eb4 E4 A4 B4 C5 Eb5 E5 G#5','')]
SETS=[(x[0],x[6+2*v].split(),x[7+2*v],x) for v in (0,1) for x in S]
def layout(r):
    if '|' in r: return {3:'split near the bottom',4:'split near the bottom',5:'split in the middle',8:'split near the top'}[r.index('|')]
    return 'low' if r[-1] in('A4',) else 'high' if r[-1] in('C6','G6','B5') else 'middle'
# steps where the low part plays, for 16 steps; with 12 only the first count
HAND={'b':('X.......X.......',1),'a':('........XXXXXX..',0),'t':('XXXXXX......XXXX',0),'':('................',0)}
pc=lambda n:n.rstrip('0123456789')
def scales():
    f=[];c=[];b=[];sp=[];g=[[],[],[]]
    for k,(nm,r,how,x) in enumerate(SETS):
        cut=r.index('|') if '|' in r else 0
        r=[n for n in r if n!='|']; assert len(r)==11,(nm,len(r))
        chs=[y.split() for y in x[1].split(',')]
        assert pc(r[5])==chs[0][0],(nm,r[5])
        f.append('; %s, %s: %s\n        .byte %s'%(nm,layout(SETS[k][1]),' '.join(SETS[k][1]),','.join('$%02X'%enc(n) for n in r)))
        bits=[sum(1<<i for i in range(4) if pc(n) in chs[i]) for n in r]
        for i in range(4):
            assert sum(b_>>i&1 for b_ in bits)>=3,(nm,i,bits)
            for part in ((bits[:cut],bits[cut:]) if cut else (bits,)): assert any(b_>>i&1 for b_ in part),(nm,how,i)
        c.append('        .byte %s'%','.join(map(str,bits)))
        T=[i for i in range(11) if bits[i]&1]
        q=T[-6:] if len(T)>=6 else (T+[5]*6)[:6]
        if pc(r[q[-1]])!=pc(r[5]): q=q[1:]+[5] if len(T)>=6 else q
        b.append('        .byte %s ; %s'%(','.join('$%02X'%enc(n) for n in x[2].split()+[x[5]])+', '+','.join(map(str,q)),nm))
        m,one=HAND[how]; m=int(''.join('01'[z=='X'] for z in reversed(m)),2)
        sp.append('%d,$%02X,$%02X,%d'%(cut,m&255,m>>8,one))
        if k<10:
            for j in range(3): g[j].append('        .byte %s'%','.join('$%02X'%enc(n) for n in x[2+j].split()))
    b.append('        .byte 0,0,0,0,0, 1,3,5,7,8,10 ; drums'); sp.append('0,0,0,0')
    return '\n'.join(f),'\n'.join(c),'\n'.join(b),['\n'.join(x) for x in g],sp
D='.KShcTMLorbCQN'
# name, steps, partner, tempo, mask, then 6 patterns (thin, main, main 2, full, full 2, fill): drums / bass
G=[
('pop',16,2,0,'xxxxxxxxxxxxxxxx',
 'K...h...S...h...','1.....1.1.......',
 'K.h.S.h.K.h.S.h.','1...1.1.1.1.2...',
 'K.h.S.h.K.KhS.h.','1...1.1.1.1.2.2.',
 'K.hhS.hKK.hhS.h.','1.1.2.1.1.1.2.3.',
 'K.hhS.hKKKhhS.o.','1.1.2.1.1.1.2.3.',
 'K.h.S.S.TTMMLLNS','1...1.1.1...2...'),
('samba',16,5,0,'x..x..x.x..x..x.',
 'K..r..K...r.....','1.....2.1.....2.',
 'K.hr.hK.K.hr.hK.','1.....2.1.....3.',
 'K.hrShK.K.hrShr.','1..1..2.1..1..3.',
 'KhhrShKhKhhrShrh','1..1..2.1..1.23.',
 'KhhrShKhKhhrSrro','1..3..2.1..1.23.',
 'K.hrShK.TTMMLLNc','1.....2.1.......'),
('disco',16,7,0,'x...x.x.x...x.x.',
 'K...S...K...S...','1...1...1...1...',
 'K.o.S.o.K.o.S.o.','1.3.1.3.1.3.1.3.',
 'K.o.ShohK.o.S.oh','1.3.1.3.2.3.1.3.',
 'KhohShohKhohShoh','1.3.1.321.3.1.32',
 'KhohSKohKhohSKoh','1.3.113.1.3.223.',
 'K.o.S.o.K.S.TMLN','1.3.1.3.1...2...'),
('waltz',12,3,0,'x.x.x.x.x.x.....',
 'K...h...h...','1...........',
 'K...h.h.h...','1...2...2...',
 'K..hS.h.S...','1...2...3...',
 'K.h.S.h.S.hh','1.1.2.3.2.1.',
 'K.hhS.K.S.h.','1...3.2.3...',
 'K...S.S.TMLN','1...2...1...'),
('habanera',16,9,1,'x..xx.x.x..xx.x.',
 'K..r..r.K..r..r.','1..1..2.1..1..2.',
 'K..rS.r.K..rS.r.','1..1..2.1..1..3.',
 'K.hrS.rhK.hrS.rh','1..12.2.1..12.3.',
 'KhhrShrhKhhrShrh','1..12.3.1..12.3.',
 'KhhrShKhKhhrSKro','1..12.321..11.3.',
 'K..rS.r.TTMMLLNS','1..1..2.1.......'),
('bossa',16,1,0,'x..x..x...x..x..',
 'r..r..r...r..r..','1.....2.2.....1.',
 'K.hrh.r.K.r.hr..','1..12..22..11...',
 'K.hrh.rhK.rhhr.h','1..12..22..11.3.',
 'KhhrhhrKKhrhhrhK','1..12.322..11.3.',
 'KhrhhrhKKhhrhrhK','1..12.322..13.1.',
 'K.hrh.r.TTMMLLc.','1..12..22.......'),
('slow 12/8',12,8,1,'x..x.xx..x.x....',
 'K..h..S..h..','1.....1.....',
 'K.hh.hS.hh.h','1.....2..1..',
 'K.hh.KS.hh.h','1....12...3.',
 'KhhhhKShhKhh','1..3.12..13.',
 'KhhhhKShKKhh','1.23..2.11.3',
 'K.hh.hSTTMLN','1.....1.....'),
('house',16,2,-1,'x.x.x.x.x.x.x.x.',
 'K...h...K...h...','..1...1...1...1.',
 'K.h.K.h.K.h.K.h.','..1...1...1...1.',
 'K.o.c.o.K.o.c.o.','..11..1...11..2.',
 'Khohchohkhohchoh'.replace('k','K'),'.11..11..11..23.',
 'KhohchohKKohchhK','.11..13..11..32.',
 'K.K.K.K.KKKKSSSN','..1...1.1...2...'),
('ballad 12/8',12,6,2,'x..x..x..x.x....',
 'K..h..S..h..','1........1..',
 'K..h.hS..h.h','1.....1..2..',
 'K..h.hS.Kh.h','1..2..1..3..',
 'K.hh.hS.hh.h','1..2..1..3.2',
 'K.hh.KS.Kh.o','1..2.31..3.2',
 'K..h.hTTMMLN','1.....1.....'),
('dembow',16,4,1,'x..x..x.x..x..x.',
 'K...K..S....K..S'.replace('K..S....K','K..S....K'),'1.......1.......',
 'K..SK.S.K..SK.S.','1..1....1..2....',
 'Kh.SKhShKh.SKhSh','1..1..2.1..2..3.',
 'KhhSKhSKKhhSKhSh','1..12.2.1..12.3.',
 'KhhSKcShKhKSKhcS','1..13.2.1..12.3.',
 'K..SK.S.TTTSMMLN','1..1....1.......')]
def grooves():
    o=[]
    for nm,n,par,t,mask,*pt in G:
        assert len(pt)==12
        for k in range(6):
            d,b=pt[2*k],pt[2*k+1]; assert len(d)==n==len(b),(nm,k,len(d),len(b))
            v=[D.index(x)|(0 if y=='.' else int(y)<<4) for x,y in zip(d,b)]+[0]*(16-n)
            o.append('        .byte '+','.join('$%02X'%x for x in v)+(' ; '+nm if k==0 else ''))
    T=lambda f:','.join(str(f(g)) for g in G)
    m=[int(''.join('1' if c=='x' else '0' for c in reversed(g[4].ljust(16,'.')[:16])),2) for g in G]
    return '\n'.join(o),dict(BarTab=T(lambda g:g[1]),Partner=T(lambda g:g[2]),StyTmp=T(lambda g:g[3]),MaskLo=','.join('$%02X'%(x&255) for x in m),MaskHi=','.join('$%02X'%(x>>8) for x in m))
if __name__=='__main__':
    for x in scales(): print(x)
    print(grooves()[1])
