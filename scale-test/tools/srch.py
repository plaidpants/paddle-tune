import subprocess,random,re,os,sys
from multiprocessing.pool import ThreadPool
random.seed(5)
bcd=lambda:random.randrange(10)*16+random.randrange(10)
def run(a):
    o=subprocess.run(['./st','t.bin','t.sym','1','0','1500'],capture_output=True,text=True,env=dict(os.environ,P='%d,%d,%d,%d'%a)).stdout
    H=[tuple(map(int,x)) for x in re.findall(r'H 0 (\d+)\.(\d+) r(\d+) k(\d+) se1',o)]
    H=[h for h in H if h[0]<8]
    if len(H)<22: return None
    R=[h[2] for h in H]; deg=[(r+2)%7+1 for r in R]; n=len(H)
    cov=len(set(deg)); v=[d for h,d in zip(H,deg) if h[0]<4]; covv=len(set(v))
    st=[abs(x-y) for x,y in zip(R,R[1:])]; small=sum(s in(1,2) for s in st)/len(st); big=sum(s>4 for s in st)/len(st); rept=sum(s==0 for s in st)/len(st)
    hist=max(deg.count(d) for d in set(deg))/n
    low=min(deg.count(d) for d in range(1,8))/n
    ton=(deg.count(1)+deg.count(5)+deg.count(3))/n
    s=cov+covv*.7+3*small-4*big-2*rept+8*min(low,.08)+2*min(ton,.5)-abs(n-34)*.05-(6 if max(h[3] for h in H)==13 else 0)
    return s,a,n,cov,covv,round(small,2),round(big,2),' '.join('%d.%d:%d%s'%(h[0],h[1],d,'' if h[3]==1 else 'k%d'%h[3]) for h,d in zip(H,deg))
for sty in(7,2,5,0,4):
    L=[(random.choice((0,1,2,3)),bcd(),bcd(),sty) for _ in range(350)]
    r=sorted([x for x in ThreadPool(8).map(run,L) if x],reverse=True)
    print('== groove',sty)
    for x in r[:3]: print('%.2f'%x[0],(x[1][0],hex(x[1][1]),hex(x[1][2]),sty),*x[2:])
