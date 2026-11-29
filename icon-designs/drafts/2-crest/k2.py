import sys, math
sys.path.insert(0, '../../tools')
from iconkit import *
from pathlib import Path
W = Path('../2-crest')

def arc_edge(P, Q, h):
    """Cubic segments (no move) for the circular arc from P to Q that bulges
    h away from the origin (negative: toward it). h = 0 is a straight line."""
    if abs(h) < 0.01:
        return f"L{fmt(Q[0])} {fmt(Q[1])}"
    mx, my = (P[0] + Q[0]) / 2, (P[1] + Q[1]) / 2
    dx, dy = Q[0] - P[0], Q[1] - P[1]
    c = math.hypot(dx, dy)
    nx, ny = dy / c, -dx / c
    if nx * mx + ny * my < 0:      # make n point away from the origin
        nx, ny = -nx, -ny
    r = (c * c / 4 + h * h) / (2 * abs(h))
    sgn = 1 if h > 0 else -1
    ox, oy = mx + nx * sgn * (abs(h) - r), my + ny * sgn * (abs(h) - r)
    a0 = math.atan2(P[1] - oy, P[0] - ox)
    a1 = math.atan2(Q[1] - oy, Q[0] - ox)
    target = (mx + nx * h, my + ny * h)
    best = None
    for delta in (a1 - a0, a1 - a0 + 2 * math.pi, a1 - a0 - 2 * math.pi):
        if abs(delta) > 2 * math.pi:
            continue
        am = a0 + delta / 2
        pm = (ox + r * math.cos(am), oy + r * math.sin(am))
        err = math.hypot(pm[0] - target[0], pm[1] - target[1])
        if best is None or err < best[0]:
            best = (err, delta)
    delta = best[1]
    n = max(1, math.ceil(abs(delta) / (math.pi / 4)))
    d = ""
    for i in range(n):
        t0 = a0 + delta * i / n
        t1 = a0 + delta * (i + 1) / n
        k = 4 / 3 * math.tan((t1 - t0) / 4)
        p0 = (ox + r * math.cos(t0), oy + r * math.sin(t0))
        p3 = (ox + r * math.cos(t1), oy + r * math.sin(t1))
        p1 = (p0[0] - k * r * math.sin(t0), p0[1] + k * r * math.cos(t0))
        p2 = (p3[0] + k * r * math.sin(t1), p3[1] - k * r * math.cos(t1))
        d += "C" + " ".join(f"{fmt(x)} {fmt(y)}" for x, y in (p1, p2, p3))
    return d

def arcs(vertices):
    """A closed outline: vertices are (point, bulge of the edge that leaves it)."""
    d = f"M{fmt(vertices[0][0][0])} {fmt(vertices[0][0][1])}"
    for i, (p, h) in enumerate(vertices):
        q = vertices[(i + 1) % len(vertices)][0]
        d += arc_edge(p, q, h)
    return d + "Z"

RHO0, TH0 = 200, 30
def mp(u, v):
    """The bird drawn straight (u forward, v outward), bent round the centre."""
    return polar(0, 0, RHO0 + v, TH0 + math.degrees(u / RHO0))

def parts():
    out = {}
    out['head'] = circle(*mp(108, 2), 37)
    out['beak'] = polygon([mp(128, 18), mp(162, -2), mp(128, -18)])
    out['body'] = arcs([(mp(100, 30), 30), (mp(-70, 20), 0), (mp(-70, -20), 6), (mp(100, -30), 0)])
    out['tail'] = arcs([(mp(-60, 22), 86), (mp(-400, 58), 60), (mp(-120, 0), 35), (mp(-400, -52), 56), (mp(-60, -22), 0)])
    out['wing_o'] = arcs([(mp(88, 30), 6), (mp(40, 150), 93.9), (mp(-260, 150), 66), (mp(10, 34), 0)])
    out['wing_i'] = arcs([(mp(88, -30), -34), (mp(-110, -172), 2), (mp(10, -34), 0)])
    return out

s = Shapes()
P = parts()
cols = {'head':'#c22','beak':'#e80','body':'#333','tail':'#06c','wing_o':'#093','wing_i':'#90c'}
body = ''
names = {}
for k, d in P.items():
    names[k] = s.path(d)
place = translate(512, 512)
a = s.union(*names.values())
b = s.transform(a, rotate(180))
solved = s.solve(*[s.transform(n, place) for n in names.values()], s.transform(s.union(a, b), place))
dbg = ''.join(f'<path d="{d}" fill="{cols[k]}" opacity="0.8"/>' for k, d in zip(names, solved[:-1]))
guides = ''.join(f'<circle cx="512" cy="512" r="{r}" fill="none" stroke="#c33" stroke-width="1" opacity="0.4"/>' for r in (350, 200))
write_svg(W/'k2dbg.svg', f'<rect width="1024" height="1024" fill="#fff"/>{dbg}{guides}')
render(W/'k2dbg.svg', W/'k2dbg.png')
write_svg(W/'k2.svg', f'<rect width="1024" height="1024" fill="#fff"/><path d="{icon_shape()}" fill="#e9eef5"/><path d="{solved[-1]}" fill="#111"/>')
render(W/'k2.svg', W/'k2.png')
from PIL import Image
sheet = Image.new('RGBA', (2048, 1024), (255,255,255,255))
sheet.alpha_composite(Image.open(W/'k2dbg.png'), (0,0)); sheet.alpha_composite(Image.open(W/'k2.png'), (1024,0))
sheet.save(W/'k2sheet.png')
