"""Makes scaletest.asm from game.asm: the rating ROM (-DRATE=1) with one tune in 20 scales."""
import sys,re,random
from scales import OLD,NEW,solve,name,ROWD
ALL=OLD+NEW
TUNES=eval(open('tunes.txt').read())[:3]   # (no room for the fourth)
src=open(sys.argv[1]).read()
at=lambda x:src.index(chr(10)+x)+1
def rep(a,b,n=1):
    global src
    assert src.count(a)==n,(src.count(a),a); src=src.replace(a,b)
VB={12:0,1:0x40,4:0x80,6:0xC0}; enc=lambda m:VB[m[1]]|m[2]
hx=lambda v:','.join('$%02X'%x for x in v)
sc=[];ba=[];T=[[],[],[]]
for s in ALL:
    c,t,rows,B,d=solve(*s)
    sc.append('; %s: %s\n        .byte %s'%(s[0],' '.join(name(m[0]) for m,*_ in rows),hx(enc(m) for m,*_ in rows)))
    b=[enc(m) for m,_ in B]
    ba.append('        .byte %s, 5,6,7,8,9,5 ; %s'%(hx(b[:4]+b[:1]),s[0]))
    for k in range(3): T[k].append('        .byte '+hx(b[4*k:4*k+4]))
a=at('ScaleF\n; C major'); e=at('VoiTab  .byte 12'); src=src[:a]+'ScaleF\n'+'\n'.join(sc)+'\n'+src[e:]
a=at('BassF\n'); e=at('        .byte 0,0,0,0,0, 1,3,5,7,8,10 ; drums'); src=src[:a]+'BassF\n'+'\n'.join(ba)+'\n'+src[e:]
# the same rows are in chords 1 to 4 in every scale: steps 1 3 5, 6 1 3, 4 6 1, 5 7 2
CH=[{0,2,4},{5,0,2},{3,5,0},{4,6,1}]
bits=[sum(1<<i for i in range(4) if d%7 in CH[i]) for d in ROWD]
a=at('ChordTab\n        .byte 22'); e=at('        .byte 1,9,5,10,10,2,12,5,12,6,1'); src=src[:a]+'ChordTab\n'+('        .byte '+','.join(map(str,bits))+'\n')*20+src[e:]
# no split keyboards
a=at('SplT\n'); e=at('; The groove decides on which steps'); blk=src[a:e]
blk=re.sub(r'\.byte \d,\$[0-9A-F]{2},\$[0-9A-F]{2},\d,\d+,(4|\$0F)','.byte 0,$00,$00,0,5,4',blk); src=src[:a]+blk+src[e:]
a=at('BassT1\n'); e=at('ScNo4      '); src=src[:a]+'BassT1\n'+'\n'.join(T[0])+'\nBassT2\n'+'\n'.join(T[1])+'\nBassT3\n'+'\n'.join(T[2])+'\n'+src[e:]
a=at('ScNo4      '); e=at('; The screen with a song'); z=src[a:e].split('\n'); k=0
for i,l in enumerate(z):
    m=re.fullmatch(r'        \.byte (\d+)',l)
    if m: assert int(m[1])==4*(k%10); z[i]='        .byte %d'%(4*k); k+=1
assert k==20; src=src[:a]+'\n'.join(z)+src[e:]
# which song, and its scale
a=at('RtSong  lda RD+StartLv'); e=at('XSeed   jmp SeedSet')
src=src[:a]+'''RtSong  ldx RD+Batch2           ; the tune, 1 to 4
        lda TuLev-1,x
        sta SongNo
        lda TuHi-1,x
        sta WR+SongSd
        lda TuLo-1,x
        sta WR+SongSd+1
        rts
TuLev   .byte %s
TuHi    .byte %s
TuLo    .byte %s
TuSty   .byte %s
TuOfs   .byte %s
TuPerm
'''%tuple([','.join(str(t[0]) for t in TUNES)]+[hx(t[k] for t in TUNES) for k in(1,2)]+[','.join(str(t[3]) for t in TUNES),','.join(str(20*i) for i in range(len(TUNES)))])
PERM=[]
for i in range(len(TUNES)):
    r=random.Random(70+i)
    while 1:   # old and new ones mixed, never more than 2 of a kind in a row
        p=list(range(20)); r.shuffle(p)
        if all(len({x//10 for x in p[j:j+3]})>1 for j in range(18)) and sum(x<10 for x in p[:10])==5: break
    PERM.append(p)
tail=open(sys.argv[1]).read(); tail=tail[tail.index(chr(10)+'XSeed   jmp SeedSet')+1:]
src=src+'\n'.join('        .byte '+','.join(map(str,p)) for p in PERM)+'\n'+tail
a=at('SeedOk  lda RD+SongSd+1'); e=at('SeedSty txa'); src=src[:a]+'''SeedOk  lda RD+StartLv
        and #$3F
        ldx RD+Batch2
        clc
        adc TuOfs-1,x
        tay
        ldx TuPerm,y
        lda ScNo11,x
        sta WR+ScOfs
        ldx RD+Batch2
        lda TuSty-1,x
        tax
'''+src[e:]
rep('''        bmi RtDigN              ; song, 1 to 30, and then its code
        jmp DigCode
''','''        nop
''')
rep('''RtNew   lda Rand
        jsr SeedBcd
        sta WR+Batch
        lda Rand+1
        jsr SeedBcd
''','''RtNew   lda #0
        sta WR+Batch
        lda RD+Batch2           ; the next tune
        cmp #%d
        bcc *+4
        lda #1
        clc
        adc #1
        cmp #1                  ; (this ROM starts with tune 2)
        bne *+4
        lda #2
'''%len(TUNES))
rep('''        cmp #29
        bcs RtDone''','''        cmp #19
        bcs RtDone''')
rep('''        lda RD+HiScore+1        ; a button: more songs, if all are rated
        and #$0C
''','''        lda Score+4             ; a button: more songs, if all are rated
        and #$C0
''')
# no slides: they depend on the pitches
rep('''        iny
        bne SlurNo
        lda Vol0                ; is the last one still there?''','''        jmp SlurOff
        lda Vol0                ; is the last one still there?''')
open('scaletest2.asm','w').write(src)
if __name__=='__main__':
    open('perm2.txt','w').write(repr(PERM)); print('rows in chords',bits)
