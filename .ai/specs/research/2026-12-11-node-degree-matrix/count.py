import sys
from functools import lru_cache
sys.setrecursionlimit(100000)
exec(open('gen.py').read().split('for k,(seed,n)')[0])   # reuse board + play()
SEEDS=[(7,12),(21,30),(42,60)]
empty={ (x,y):free_dirs((x,y),set()) for x in range(W+1) for y in range(L+1)}
def cands():
    E=[]
    for y in range(L+1):
        for x in range(W+1):
            a=(x,y)
            for d in [(1,0),(-1,1),(0,1),(1,1)]:
                b=(x+d[0],y+d[1])
                if in_field(b) and not wall(a,b): E.append((a,b))
    return E
ALL=cands()
def count(M):
    need={p:empty[p]-M[p[1]][p[0]] for p in empty}
    E=[e for e in ALL if need[e[0]]>0 and need[e[1]]>0]
    last={}
    for i,(a,b) in enumerate(E): last[a]=i; last[b]=i
    if any(need[p]>0 and p not in last for p in need): return 0,E,need
    nodes=sorted({p for e in E for p in e}, key=lambda p:(p[1],p[0]))
    idx={p:i for i,p in enumerate(nodes)}
    @lru_cache(None)
    def go(i, st):
        if i==len(E): return 1 if all(v==0 for v in st) else 0
        a,b=E[i]; ia,ib=idx[a],idx[b]; tot=0
        for take in (0,1):
            if take and (st[ia]==0 or st[ib]==0): continue
            s=list(st)
            if take: s[ia]-=1; s[ib]-=1
            if (last[a]==i and s[ia]) or (last[b]==i and s[ib]): continue
            tot+=go(i+1,tuple(s))
        return tot
    return go(0,tuple(need[p] for p in nodes)),E,need
def enum(E,need,limit=10**7):
    out=[]; rem=dict(need); cur=[]
    last={}
    for i,(a,b) in enumerate(E): last[a]=i; last[b]=i
    def rec(i):
        if len(out)>=limit: return
        if i==len(E): out.append(frozenset(cur)); return
        a,b=E[i]
        for take in (1,0):
            if take and (rem[a]==0 or rem[b]==0): continue
            if take: rem[a]-=1; rem[b]-=1; cur.append(frozenset((a,b)))
            if not ((last[a]==i and rem[a]) or (last[b]==i and rem[b])): rec(i+1)
            if take: rem[a]+=1; rem[b]+=1; cur.pop()
    rec(0); return out
def connected(S):
    adj={}
    for s in S:
        a,b=tuple(s); adj.setdefault(a,[]).append(b); adj.setdefault(b,[]).append(a)
    start=(W//2,L//2)
    if start not in adj: return False
    seen={start}; st=[start]
    while st:
        p=st.pop()
        for q in adj[p]:
            if q not in seen: seen.add(q); st.append(q)
    return len(seen)==len(adj)
for k,(seed,n) in enumerate(SEEDS,1):
    drawn,s,ball=play(seed,n); M=matrix(s)
    c,E,need=count(M)
    odd=[p for p in need if need[p]%2]
    print(f"Position {k}: candidate segments {len(E)}, segment sets with this matrix: {c}; odd-degree nodes {sorted(odd)}")
    if c<=2_000_000:
        sols=enum(E,need)
        con=[S for S in sols if connected(S)]
        print(f"   connected through the kick-off point (reachable in play): {len(con)}")
