#!/usr/bin/env python3
# K compiles calls with the wrong number of arguments; this flags them.
import re,glob,sys
if len(sys.argv) < 2:
    sys.exit('usage: check-k-arity.py <file.k,file.k,...> [extra .k files with definitions]')
def strip(s):
    s=re.sub(r'"(\\.|[^"\\])*"','""',s)
    return re.sub(r"'(\\.|[^'\\])'","0",s)
defs={}
for f in glob.glob('kernel/**/*.k',recursive=True)+sys.argv[2:]:
    s=strip(open(f).read())
    for m in re.finditer(r'^[a-zA-Z_][\w\*\s]*?\b(\w+)\s*\(([^)]*)\)\s*\{',s,re.M):
        n=0 if m.group(2).strip()=='' else m.group(2).count(',')+1
        defs.setdefault(m.group(1),set()).add(n)
bad=0
for f in sys.argv[1].split(','):
    s=strip(open(f).read())
    for m in re.finditer(r'\b([a-z_]\w*)\s*\(',s):
        name=m.group(1)
        if name not in defs: continue
        i=m.end(); depth=1; commas=0; empty=True
        while depth>0:
            c=s[i]
            if c=='(': depth+=1
            elif c==')': depth-=1
            elif c==',' and depth==1: commas+=1
            if depth>0 and not c.isspace(): empty=False
            i+=1
        n=0 if empty else commas+1
        line=s[:m.start()].count('\n')+1
        if s[max(0,m.start()-30):m.start()].rstrip().endswith(('int','void','bool','char*','u8*','u8','u64')) and re.match(r'^\s*\{',s[i:]) : continue
        if n not in defs[name]:
            bad+=1; print(f"{f}:{line}: {name} called with {n}, defined with {sorted(defs[name])}")
print("arity mismatches:",bad)
sys.exit(1 if bad else 0)
