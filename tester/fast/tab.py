
import sys,subprocess,os,random,re
from multiprocessing.pool import ThreadPool
R={'ord':(6,20,9),'exp':(9,14,6),'pro':(12,10,4)}
rom=sys.argv[1]; n=int(sys.argv[2]); L=[int(x) for x in sys.argv[3].split(',')]; rs=(sys.argv[4] if len(sys.argv)>4 else 'ord,exp,pro').split(',')
W=rom; env=dict(os.environ,ONE='1')
def job(a):
    r,l,k=a; q=R[r]; random.seed(l*1000+k); code='0x%d%d%d%d'%tuple(random.randrange(10) for _ in range(4))
    o=subprocess.run(['./fs',W+'/k0.bin',W+'/k0.sym','9000',str(k),'human']+[str(x) for x in q]+[str(l),code],capture_output=True,text=True,env=env).stdout
    m=re.search(r'hit (\d+) miss (\d+) low (\d+) frames (\d+)',o); assert m,o
    return r,l,'LOST' in o,int(m[1]),int(m[2]),int(m[4])
J=[(r,l,k) for r in rs for l in L for k in range(n)]
out={}
for r,l,x,h,m,f in ThreadPool(4).map(job,J): out.setdefault((r,l),[]).append((x,h,m,f))
print('level   '+' '.join('%4d'%l for l in L))
for r in rs:
    print(r,'pass%',' '.join('%4d'%(100*sum(not q[0] for q in out[r,l])/n) for l in L))
    print(r,'miss%',' '.join('%4.1f'%(100*sum(q[2] for q in out[r,l])/max(1,sum(q[1]+q[2] for q in out[r,l]))) for l in L))
