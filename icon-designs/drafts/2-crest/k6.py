import sys, math
sys.path.insert(0, '../2-crest')
sys.path.insert(0, '../../tools')
from iconkit import *
from k5 import parse, subdivide, is_line, straight_bird, BIRD
from pathlib import Path
from PIL import Image
W = Path('../2-crest')

def warp(d, f, n=4):
    """Map a path through f. Every segment is cut into n pieces; each piece's
    ends are mapped exactly and its handles through the map's local slope, so
    smooth joins stay smooth."""
    eps = 0.01
    def push(p, v):
        a = f(p[0] + eps * v[0], p[1] + eps * v[1])
        b = f(p[0] - eps * v[0], p[1] - eps * v[1])
        return ((a[0] - b[0]) / (2 * eps), (a[1] - b[1]) / (2 * eps))
    out = ""
    for sub in parse(d):
        first = True
        for seg in sub:
            if is_line(seg):
                p0, _, _, p3 = seg
                seg = (p0, (p0[0] + (p3[0]-p0[0])/3, p0[1] + (p3[1]-p0[1])/3), (p0[0] + 2*(p3[0]-p0[0])/3, p0[1] + 2*(p3[1]-p0[1])/3), p3)
            for p0, p1, p2, p3 in subdivide(seg, n):
                q0 = f(*p0); q3 = f(*p3)
                t0 = push(p0, (p1[0] - p0[0], p1[1] - p0[1]))
                t1 = push(p3, (p2[0] - p3[0], p2[1] - p3[1]))
                q1 = (q0[0] + t0[0], q0[1] + t0[1]); q2 = (q3[0] + t1[0], q3[1] + t1[1])
                if first:
                    out += f"M{fmt(q0[0])} {fmt(q0[1])}"; first = False
                out += "C" + " ".join(f"{fmt(x)} {fmt(y)}" for x, y in (q1, q2, q3))
        out += "Z"
    return out

def chase(P, RHO0, TH0, K, ring, name, fg='#f6f3ea', bg='#1c2f63', kx=None):
    s = Shapes()
    (d_straight,) = s.solve(straight_bird(s, P))
    kx = K if kx is None else kx
    def bend(x, y):
        return polar(512, 512, RHO0 + x * kx, TH0 + math.degrees(-y * K / RHO0))
    d_bent = warp(d_straight, bend)
    s2 = Shapes()
    p = s2.path(d_bent)
    whole = s2.union(p, s2.transform(p, rotate(180, 512, 512)))
    r = s2.subtract(s2.path(circle(512, 512, ring[0])), s2.path(circle(512, 512, ring[1])))
    d_birds, d_ring = s2.solve(whole, r)
    write_svg(W/f'{name}.svg', f'<rect width="1024" height="1024" fill="#fff"/><path d="{icon_shape()}" fill="{bg}"/><path d="{d_ring}" fill="{fg}"/><path d="{d_birds}" fill="{fg}"/>')
    render(W/f'{name}.svg', W/f'{name}.png')
    return d_birds, d_ring

if __name__ == '__main__':
    B2 = dict(BIRD)
    B2.update(
        tail="M30 10C40 120 78 214 124 290C76 238 36 172 0 116L0 10Z",
        wing="M28 -158C112 -160 180 -24 176 150C148 44 104 -36 36 -72Z",
    )
    chase(B2, 186, 22, 0.92, (384, 344), 'k6a')
    chase(B2, 176, 24, 0.98, (384, 344), 'k6b', kx=0.92)
    sheet = Image.new('RGB', (2048, 1024), (255,255,255))
    for i, n in enumerate(['k6a', 'k6b']):
        sheet.paste(Image.open(W/f'{n}.png').convert('RGB'), (i*1024, 0))
    sheet.save(W/'k6sheet.png')
