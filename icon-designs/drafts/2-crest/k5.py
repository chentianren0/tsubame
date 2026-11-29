import sys, math, re
sys.path.insert(0, '../../tools')
from iconkit import *
from pathlib import Path
from PIL import Image
W = Path('../2-crest')

def parse(d):
    """Path string -> list of subpaths, each a list of cubic segments (p0,p1,p2,p3)."""
    toks = re.findall(r'[MLQCZ]|-?\d+\.?\d*(?:e-?\d+)?', d)
    i = 0; subs = []; cur = None; pos = None; start = None; cmd = None
    def num():
        nonlocal i
        v = float(toks[i]); i += 1; return v
    def pt():
        return (num(), num())
    while i < len(toks):
        if toks[i] in 'MLQCZ':
            cmd = toks[i]; i += 1
            if cmd == 'Z':
                if pos != start:
                    cur.append((pos, pos, start, start))
                pos = start
                continue
        if cmd == 'M':
            pos = pt(); start = pos; cur = []; subs.append(cur); cmd = 'L'
        elif cmd == 'L':
            q = pt(); cur.append((pos, pos, q, q)); pos = q
        elif cmd == 'Q':
            c = pt(); q = pt()
            c1 = (pos[0] + 2/3*(c[0]-pos[0]), pos[1] + 2/3*(c[1]-pos[1]))
            c2 = (q[0] + 2/3*(c[0]-q[0]), q[1] + 2/3*(c[1]-q[1]))
            cur.append((pos, c1, c2, q)); pos = q
        elif cmd == 'C':
            c1 = pt(); c2 = pt(); q = pt(); cur.append((pos, c1, c2, q)); pos = q
    return subs

def split(seg, t):
    p0, p1, p2, p3 = seg
    l = lambda a, b: (a[0] + (b[0]-a[0])*t, a[1] + (b[1]-a[1])*t)
    a = l(p0, p1); b = l(p1, p2); c = l(p2, p3); d = l(a, b); e = l(b, c); f = l(d, e)
    return (p0, a, d, f), (f, e, c, p3)

def subdivide(seg, n):
    out = []
    rest = seg
    for k in range(n, 1, -1):
        first, rest = split(rest, 1 / k)
        out.append(first)
    out.append(rest)
    return out

def is_line(seg):
    return seg[0] == seg[1] and seg[2] == seg[3]

def warp(d, f, n=6):
    """Map a path through f, point by point, after cutting every segment
    into n pieces so that the curves follow the map closely."""
    out = ""
    for sub in parse(d):
        first = True
        for seg in sub:
            if is_line(seg):
                p0, _, _, p3 = seg
                seg = (p0, (p0[0] + (p3[0]-p0[0])/3, p0[1] + (p3[1]-p0[1])/3), (p0[0] + 2*(p3[0]-p0[0])/3, p0[1] + 2*(p3[1]-p0[1])/3), p3)
            for piece in subdivide(seg, n):
                q = [f(*p) for p in piece]
                if first:
                    out += f"M{fmt(q[0][0])} {fmt(q[0][1])}"; first = False
                out += "C" + " ".join(f"{fmt(x)} {fmt(y)}" for x, y in q[1:])
        out += "Z"
    return out

def straight_bird(s, P):
    head = s.path(circle(0, P['head_y'], P['head_r']))
    hb = P['beak']
    beak = s.path(polygon([(-hb[0], hb[1]), (0, hb[2]), (hb[0], hb[1])]))
    body = s.path(ellipse(0, P['body'][0], P['body'][1], P['body'][2]))
    tail_r = s.path(P['tail'])
    tail_l = s.transform(tail_r, scale(-1, 1))
    wing_o = s.path(P['wing'])
    wing_i = s.transform(wing_o, compose(scale(-1, 1), translate(30, 0), scale(P.get('inner', 1.0), 1), translate(-30, 0)))
    core = s.fillet(s.union(body, tail_r, tail_l, wing_o, wing_i), P.get('fillet', 14))
    core = s.union(core, head, beak)
    core = s.fillet(core, P.get('neck', 6))
    if P.get('soften'):
        core = s.soften(core, P['soften'])
    return core

BIRD = dict(
    head_y=-196, head_r=34, beak=(11, -224, -268), body=(-74, 44, 138),
    tail="M28 10C36 120 70 222 116 304C74 244 36 172 0 112L0 10Z",
    wing="M28 -158C112 -160 176 -24 172 156C146 44 104 -40 36 -76Z",
    inner=1.0, fillet=14, neck=6,
)

def show(name, d, ring=(372, 346), fg='#f6f3ea', bg='#1c2f63'):
    r = f'<path d="{circle(512,512,ring[0])}{circle(512,512,ring[1])}" fill="{fg}" fill-rule="evenodd"/>' if ring else ''
    write_svg(W/f'{name}.svg', f'<rect width="1024" height="1024" fill="#fff"/><path d="{icon_shape()}" fill="{bg}"/>{r}<path d="{d}" fill="{fg}"/>')
    render(W/f'{name}.svg', W/f'{name}.png')

if __name__ == '__main__':
    # A: straight, passing
    s = Shapes()
    b = straight_bird(s, BIRD)
    sc = 0.86
    a1 = s.transform(b, compose(translate(512 - 128, 512 - 6), scale(sc)))
    a2 = s.transform(a1, rotate(180, 512, 512))
    d_pass, d_one = s.solve(s.union(a1, a2), s.transform(b, compose(translate(512, 500), scale(1.25))))
    show('k5pass', d_pass)
    show('k5one', d_one)
    # B: bent round the centre
    (d_straight,) = s.solve(b)
    RHO0, TH0, K = 196, 20, 0.82
    def bend(x, y):
        return polar(512, 512, RHO0 + x * K, TH0 + math.degrees(-y * K / RHO0))
    d_bent = warp(d_straight, bend)
    s2 = Shapes()
    p = s2.path(d_bent)
    (d_chase,) = s2.solve(s2.union(p, s2.transform(p, rotate(180, 512, 512))))
    show('k5chase', d_chase)
    sheet = Image.new('RGB', (3072, 1024), (255,255,255))
    for i, n in enumerate(['k5one', 'k5pass', 'k5chase']):
        sheet.paste(Image.open(W/f'{n}.png').convert('RGB'), (i*1024, 0))
    sheet.save(W/'k5sheet.png')
