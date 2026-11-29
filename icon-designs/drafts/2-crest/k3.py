import sys, math
sys.path.insert(0, '../../tools')
from iconkit import *
from pathlib import Path
W = Path('../2-crest')

def circumcenter(P, X, Q):
    ax, ay = P; bx, by = X; cx, cy = Q
    d = 2 * (ax * (by - cy) + bx * (cy - ay) + cx * (ay - by))
    if abs(d) < 1e-9:
        return None
    ux = ((ax*ax + ay*ay) * (by - cy) + (bx*bx + by*by) * (cy - ay) + (cx*cx + cy*cy) * (ay - by)) / d
    uy = ((ax*ax + ay*ay) * (cx - bx) + (bx*bx + by*by) * (ax - cx) + (cx*cx + cy*cy) * (bx - ax)) / d
    return (ux, uy)

def arc3(P, X, Q):
    """Cubic segments (no move) for the circular arc from P through X to Q."""
    O = circumcenter(P, X, Q)
    if O is None:
        return f"L{fmt(Q[0])} {fmt(Q[1])}"
    r = math.hypot(P[0] - O[0], P[1] - O[1])
    a0 = math.atan2(P[1] - O[1], P[0] - O[0])
    ax = math.atan2(X[1] - O[1], X[0] - O[0])
    a1 = math.atan2(Q[1] - O[1], Q[0] - O[0])
    def norm(a):
        return a % (2 * math.pi)
    ccw = norm(a1 - a0)
    if norm(ax - a0) <= ccw:
        delta = ccw
    else:
        delta = ccw - 2 * math.pi
    n = max(1, math.ceil(abs(delta) / (math.pi / 4)))
    d = ""
    for i in range(n):
        t0 = a0 + delta * i / n
        t1 = a0 + delta * (i + 1) / n
        k = 4 / 3 * math.tan((t1 - t0) / 4)
        p0 = (O[0] + r * math.cos(t0), O[1] + r * math.sin(t0))
        p3 = (O[0] + r * math.cos(t1), O[1] + r * math.sin(t1))
        p1 = (p0[0] - k * r * math.sin(t0), p0[1] + k * r * math.cos(t0))
        p2 = (p3[0] + k * r * math.sin(t1), p3[1] - k * r * math.cos(t1))
        d += "C" + " ".join(f"{fmt(x)} {fmt(y)}" for x, y in (p1, p2, p3))
    return d

def outline(vertices, m):
    """vertices: (point, via) in the bird's own space; via is a point the edge
    leaving this vertex passes through, or None for a straight edge. m maps
    the bird's space to the canvas."""
    pts = [(m(*p), m(*v) if v else None) for p, v in vertices]
    d = f"M{fmt(pts[0][0][0])} {fmt(pts[0][0][1])}"
    for i, (p, via) in enumerate(pts):
        q = pts[(i + 1) % len(pts)][0]
        d += arc3(p, via, q) if via else f"L{fmt(q[0])} {fmt(q[1])}"
    return d + "Z"

def make(RHO0=200, TH0=30, ring=None, name='k3', P=None):
    def mp(u, v):
        return polar(0, 0, RHO0 + v, TH0 + math.degrees(u / RHO0))
    parts = {}
    parts['head'] = circle(*mp(*P['head'][:2]), P['head'][2])
    parts['beak'] = polygon([mp(*p) for p in P['beak']])
    for k in ('body', 'tail', 'wing_o', 'wing_i'):
        parts[k] = outline(P[k], mp)
    s = Shapes()
    cols = {'head':'#c22','beak':'#e80','body':'#333','tail':'#06c','wing_o':'#093','wing_i':'#90c'}
    names = {k: s.path(d) for k, d in parts.items()}
    place = translate(512, 512)
    a = s.union(*names.values())
    b = s.transform(a, rotate(180))
    whole = s.union(a, b)
    if ring:
        whole = s.union(whole, s.subtract(s.path(circle(0, 0, ring[0])), s.path(circle(0, 0, ring[1]))))
    solved = s.solve(*[s.transform(n, place) for n in names.values()], s.transform(whole, place))
    dbg = ''.join(f'<path d="{d}" fill="{cols[k]}" opacity="0.8"/>' for k, d in zip(names, solved[:-1]))
    write_svg(W/f'{name}dbg.svg', f'<rect width="1024" height="1024" fill="#fff"/>{dbg}<circle cx="512" cy="512" r="{RHO0}" fill="none" stroke="#c33" opacity="0.4"/>')
    render(W/f'{name}dbg.svg', W/f'{name}dbg.png')
    write_svg(W/f'{name}.svg', f'<rect width="1024" height="1024" fill="#fff"/><path d="{icon_shape()}" fill="#1c2f63"/><path d="{solved[-1]}" fill="#f6f3ea"/>')
    render(W/f'{name}.svg', W/f'{name}.png')
    from PIL import Image
    sheet = Image.new('RGB', (2048, 1024), (255,255,255))
    sheet.paste(Image.open(W/f'{name}dbg.png').convert('RGB'), (0,0)); sheet.paste(Image.open(W/f'{name}.png').convert('RGB'), (1024,0))
    sheet.save(W/f'{name}sheet.png')
    return solved[-1]

if __name__ == '__main__':
    P = dict(
        head=(108, 0, 32),
        beak=[(130, 13), (158, 0), (130, -13)],
        body=[((112, 22), (50, 44)), ((-60, 22), None), ((-60, -22), (50, -44)), ((112, -22), None)],
        tail=[((-50, 24), (-190, 56)), ((-330, 72), (-220, 36)), ((-120, 0), (-220, -34)), ((-330, -64), (-190, -52)), ((-50, -24), None)],
        wing_o=[((92, 30), (20, 132)), ((-230, 152), (-60, 96)), ((0, 38), None)],
        wing_i=[((92, -30), (40, -112)), ((-120, -170), (-30, -92)), ((0, -38), None)],
    )
    make(P=P)
