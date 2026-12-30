import sys
i,o,a,b=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]); g=open(o,'w'); bar=-9; st={}
on=False
for l in open(i):
    p=l.split()
    if p[1]=='F': bar=int(p[2])
    if a<=bar<b:
        if not on:
            on=True
            for k,x in sorted(st.items()): g.write('%s W %s %s\n'%(p[0],k,x))
        g.write(l)
    elif on: break
    elif p[1]=='W': st[p[2]]=p[3]
