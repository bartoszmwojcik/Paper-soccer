import random, sys
W, L = 8, 10                      # house default 10x8: width 8, length 10 (squares)
GL, GH = W//2-1, W//2+1           # goal posts
DIRS = [(-1,-1),(0,-1),(1,-1),(-1,0),(1,0),(-1,1),(0,1),(1,1)]
def in_field(p): return 0<=p[0]<=W and 0<=p[1]<=L
def in_goal(p):  return GL<=p[0]<=GH and p[1] in (-1, L+1)
def wall(a,b):
    (x1,y1),(x2,y2)=a,b
    if x1==x2 and x1 in (0,W): return True                     # side line
    if y1==y2 and y1 in (0,L):                                  # goal line outside the mouth
        return not (GL<=min(x1,x2) and max(x1,x2)<=GH)
    return False
def seg(a,b): return frozenset((a,b))
def free_dirs(p, drawn):
    n=0
    for dx,dy in DIRS:
        q=(p[0]+dx,p[1]+dy)
        if in_goal(q):
            if p[1] in (0,L) and GL<=p[0]<=GH: n+=1             # passes into a goal from its mouth
            continue
        if not in_field(q) or wall(p,q) or seg(p,q) in drawn: continue
        n+=1
    return n
def occupied(p, drawn):            # bounce point: side/post or touched by a drawn segment
    return free_dirs(p, drawn) < 8
def play(seed, passes):
    rnd=random.Random(seed); ball=(W//2,L//2); drawn=[]; s=set()
    for _ in range(passes):
        opts=[]
        for dx,dy in DIRS:
            q=(ball[0]+dx,ball[1]+dy)
            if in_field(q) and not wall(ball,q) and seg(ball,q) not in s: opts.append(q)
        if not opts: break
        q=rnd.choice(opts); drawn.append((ball,q)); s.add(seg(ball,q)); ball=q
    return drawn, s, ball
def matrix(s): return [[free_dirs((x,y),s) for x in range(W+1)] for y in range(L+1)]
def svg(drawn, ball, title, path):
    c=40; ox,oy=30,70
    P=lambda p:(ox+p[0]*c, oy+p[1]*c)
    o=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{2*ox+W*c}" height="{oy+(L+2)*c+10}" font-family="sans-serif">',
       '<rect width="100%" height="100%" fill="#f7f5ee"/>',
       f'<text x="{ox}" y="22" font-size="16" font-weight="bold">{title}</text>']
    for x in range(W+1):
        o.append(f'<line x1="{P((x,0))[0]}" y1="{P((x,0))[1]}" x2="{P((x,L))[0]}" y2="{P((x,L))[1]}" stroke="#cfd8e3"/>')
    for y in range(L+1):
        o.append(f'<line x1="{P((0,y))[0]}" y1="{P((0,y))[1]}" x2="{P((W,y))[0]}" y2="{P((W,y))[1]}" stroke="#cfd8e3"/>')
    border=[(GL,0),(GL,-1),(GH,-1),(GH,0),(W,0),(W,L),(GH,L),(GH,L+1),(GL,L+1),(GL,L),(0,L),(0,0),(GL,0)]
    o.append('<polyline fill="none" stroke="#222" stroke-width="3" points="'+' '.join(f'{P(p)[0]},{P(p)[1]}' for p in border)+'"/>')
    for i,(a,b) in enumerate(drawn):
        col = "#c0392b" if i%2==0 else "#2c6fbb"
        o.append(f'<line x1="{P(a)[0]}" y1="{P(a)[1]}" x2="{P(b)[0]}" y2="{P(b)[1]}" stroke="#444" stroke-width="2.2"/>')
    bx,by=P(ball); o.append(f'<circle cx="{bx}" cy="{by}" r="7" fill="#111"/>')
    o.append('</svg>'); open(path,'w').write('\n'.join(o))
for k,(seed,n) in enumerate([(7,12),(21,30),(42,60)],1):
    drawn,s,ball=play(seed,n)
    title=f"Position {k}: {len(drawn)} segments, ball at x={ball[0]}, y={ball[1]}"
    svg(drawn,ball,title,f"pos{k}.svg")
    M=matrix(s)
    print(title)
    print("      x: "+" ".join(str(x) for x in range(W+1)))
    for y,row in enumerate(M): print(f"  y={y:2d}:  "+" ".join(str(v) for v in row))
    total=sum(free_dirs((x,y),set()) for x in range(W+1) for y in range(L+1))
    print(f"  check: empty-board sum - this sum = {total-sum(map(sum,M))} = 2 x {len(drawn)} segments\n")

html=['<html><body style="margin:0;background:#fff;font-family:sans-serif"><div style="display:flex;flex-direction:column;gap:18px;padding:16px">']
for k,(seed,n) in enumerate([(7,12),(21,30),(42,60)],1):
    drawn,s,ball=play(seed,n); M=matrix(s)
    rows=''.join('<tr><th style="color:#888;padding-right:6px">y=%d</th>'%y+''.join(
        f'<td style="width:24px;text-align:center;{"background:#222;color:#fff;border-radius:50%;" if (x,y)==ball else ""}{"color:#c0392b;font-weight:bold;" if v<8 and (x,y)!=ball else ""}">{v}</td>' for x,v in enumerate(r))+'</tr>' for y,r in enumerate(M))
    head='<tr><th></th>'+''.join(f'<th style="color:#888">{x}</th>' for x in range(W+1))+'</tr>'
    html.append(f'<div style="display:flex;gap:30px;align-items:center">{open(f"pos{k}.svg").read()}<table style="font-family:monospace;font-size:17px;border-collapse:collapse">{head}{rows}</table></div>')
html.append('</div></body></html>')
open('positions.html','w').write(''.join(html))
