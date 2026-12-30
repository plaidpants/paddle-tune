import sys,subprocess,random,re
from multiprocessing.pool import ThreadPool
R={'ord':(6,20,9),'exp':(9,14,6),'pro':(12,10,4),'mid':(10,12,5)}
rom=sys.argv[1]; n=int(sys.argv[2]); st=sys.argv[3]; rs=sys.argv[4].split(','); W=rom
def job(a):
    r,k=a; random.seed(k); code='0x%d%d%d%d'%tuple(random.randrange(10) for _ in range(4))
    if len(sys.argv)>5: code=sys.argv[5]
    o=subprocess.run(['./fs',W+'/k0.bin',W+'/k0.sym','330000',str(k),'human']+[str(x) for x in R[r]]+[st,code,'q'],capture_output=True,text=True).stdout
    m=re.search(r'L(\d+).* score (\d+)',o); assert m and ('LOST' in o or 'END' in o),o
    return r,int(m[1]) if 'LOST' in o else 100,int(m[2]),int(re.search(r'odd (\d+)',o)[1])
out={}
for r,l,s,o in ThreadPool(4).map(job,[(r,k) for r in rs for k in range(1,n+1)],1): out.setdefault(r,[]).append((l,s,o))
for r in rs:
    q=sorted(out[r]); print(rom,'from',st,r,'levels',[x[0] for x in q],'median',q[n//2][0],'score med',sorted(x[1] for x in q)[n//2],'max',max(x[1] for x in q),'reach50 %d%%'%(100*sum(x[0]>50 for x in q)/n),'odd',sum(x[2] for x in q))
