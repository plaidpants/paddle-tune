for t in 1 2 3 4; do ./st t.bin t.sym $t 20 1500 > o$t & done; wait
python3 - <<'E'
import re
P=eval(open('perm.txt').read())
for t in range(1,5):
    o=open('o%d'%t).read(); runs={}; i0=o.index('N slot0'); print(re.findall('RESULTS.*',o)); o=o[i0:]
    for x in re.findall(r'H (\d+) (\S+) (r\d+ k\d+ se\d+)',o): runs.setdefault(int(x[0]),[]).append(x[1:])
    N=re.findall(r'N slot(\d+) st(\S+) tune(\d+) sc(\d+) sty(\d+) (.*)',o)
    k=min(len(runs[i]) for i in range(1,20)); print(t,'hits',k,'different',[i for i in range(20) if runs[i][:k]!=runs[1][:k]],'order ok',[int(n[3]) for n in N]==P[t-1] or [n[3] for n in N],N[0],N[-1],o.strip().split('\n')[-1])
E
./st t.bin t.sym 1 19 800 tr1 >/dev/null
python3 - <<'E'
# every voice 0 note that sounds is one of the scale's rows, voice 1 bass notes too
import scales as s
P=eval(open('perm.txt').read())[0]; A=s.OLD+s.NEW; cur=None; slot=-1; reg={}; bad={}; seen={}
for l in open('tr1'):
    p=l.split()
    if p[1]=='S': slot=int(p[2]); continue
    a,v=int(p[2]),int(p[3]); reg[a]=v&31
    if a==0x19 and v and slot>=0 and reg.get(0x15) in(4,12): seen.setdefault(slot,{}).setdefault((reg[0x15],reg[0x17]),0); seen[slot][reg[0x15],reg[0x17]]+=1
for k in range(1,20):
    c,t,rows,B,d=s.solve(*A[P[k]]); w={(m[1],m[2]) for m,*_ in rows}; x={q:n for q,n in seen.get(k,{}).items() if q not in w}; print(k+1,A[P[k]][0],'played',len(set(seen.get(k,{}))&w),'of',len(w),'other',x)
E
