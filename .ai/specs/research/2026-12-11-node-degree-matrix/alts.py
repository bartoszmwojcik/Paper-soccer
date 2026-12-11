import random
exec(open('count.py').read().split('for k,(seed,n) in enumerate(SEEDS,1):')[0])
def mini(S, ball, title, hl=None, red=False):
    c=24; ox,oy=14,50; P=lambda p:(ox+p[0]*c, oy+p[1]*c)
    o=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{2*ox+W*c}" height="{oy+(L+1)*c+14}" font-family="sans-serif">',
       '<rect width="100%" height="100%" fill="#f7f5ee"/>',
       f'<text x="{ox}" y="18" font-size="12" font-weight="bold" fill="{"#c0392b" if red else "#111"}">{title}</text>']
    for x in range(W+1): o.append(f'<line x1="{P((x,0))[0]}" y1="{P((x,0))[1]}" x2="{P((x,L))[0]}" y2="{P((x,L))[1]}" stroke="#d8dee6"/>')
    for y in range(L+1): o.append(f'<line x1="{P((0,y))[0]}" y1="{P((0,y))[1]}" x2="{P((W,y))[0]}" y2="{P((W,y))[1]}" stroke="#d8dee6"/>')
    border=[(GL,0),(GL,-1),(GH,-1),(GH,0),(W,0),(W,L),(GH,L),(GH,L+1),(GL,L+1),(GL,L),(0,L),(0,0),(GL,0)]
    o.append('<polyline fill="none" stroke="#222" stroke-width="2" points="'+' '.join(f'{P(p)[0]},{P(p)[1]}' for p in border)+'"/>')
    for s in S:
        a,b=tuple(s); col="#e67e22" if hl and s not in hl else "#444"; w=2.6 if hl and s not in hl else 1.6
        o.append(f'<line x1="{P(a)[0]}" y1="{P(a)[1]}" x2="{P(b)[0]}" y2="{P(b)[1]}" stroke="{col}" stroke-width="{w}"/>')
    bx,by=P(ball); o.append(f'<circle cx="{bx}" cy="{by}" r="5" fill="#111"/>')
    ax,ay=P((W//2,L//2)); o.append(f'<circle cx="{ax}" cy="{ay}" r="3.5" fill="none" stroke="#111"/>')
    o.append('</svg>'); return ''.join(o)
html=['<html><body style="margin:0;font-family:sans-serif;background:#fff"><div style="padding:14px">',
      '<p style="margin:0 0 10px;font-size:13px">Orange segments differ from the original. Ring = kick-off point, dot = ball.</p>']
rnd=random.Random(3)
for k,(seed,n) in enumerate(SEEDS,1):
    drawn,s,ball=play(seed,n); M=matrix(s)
    c,E,need=count(M); sols=enum(E,need)
    con=[S for S in sols if connected(S) and S!=frozenset(s)]
    dis=[S for S in sols if not connected(S)]
    picks=rnd.sample(con,3)
    row=[mini(s,ball,f'P{k} original')]+[mini(S,ball,f'P{k} alternative {i+1}',hl=s) for i,S in enumerate(picks)]
    if dis: row.append(mini(dis[0],ball,f'P{k}: same matrix, not playable',hl=s,red=True))
    html.append(f'<h3 style="margin:12px 0 6px;font-size:15px">Position {k}: {c} drawings share this matrix, {len(sols)-len(dis)} of them playable</h3><div style="display:flex;gap:10px">'+''.join(row)+'</div>')
html.append('</div></body></html>'); open('alternatives.html','w').write(''.join(html))
