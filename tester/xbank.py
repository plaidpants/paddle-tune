# every label used in a bank must be defined in that bank, the RAM part or a stub
import re,sys
src=open(sys.argv[1] if len(sys.argv)>1 else 'game.asm').read()
parts=re.split(r'(?m)^(?=        org \$[12345678]000)',src); head,banks=parts[0],parts[1:]
bad=0
defs=[set(re.findall(r'(?m)^([A-Za-z]\w*)',b)) for b in banks]
glob=set(re.findall(r'(?m)^([A-Za-z]\w*)',head))
allb=set().union(*defs)
for n,b in enumerate(banks):
    for l,line in enumerate(b.split('\n')):
        c=line.split(';')[0]
        m=re.match(r'\w*\s+([a-z]{3})\s+(.*)',c)
        if not m: continue
        for t in re.findall(r'[A-Za-z_]\w*',m.group(2)):
            if t in allb and t not in defs[n] and t not in glob: print('bank',n,line.strip()); bad+=1
print('cross-bank problems:',bad)
