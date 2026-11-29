import sys, math
sys.path.insert(0, '../../tools')
from iconkit import *
from pathlib import Path
W = Path('../2-crest')

BIG = 4000
def pol(r, deg):
    return polar(0, 0, r, deg)

def crescent(s, R, t, phi, beta, center=(0, 0)):
    """Inside the circle of radius R, thickness t at angle phi, tapering to
    nothing at phi +- beta."""
    cb = math.cos(math.radians(beta))
    e = (R * R - (R - t) ** 2) / (2 * ((R - t) - R * cb))
    u = pol(1, phi)
    cw = (center[0] - e * u[0], center[1] - e * u[1])
    return s.subtract(s.path(circle(center[0], center[1], R)), s.path(circle(cw[0], cw[1], R - t + e)))

def sector(a0, a1, r=BIG):
    """A wedge from angle a0 to a1, clockwise."""
    pts = [(0, 0)]
    n = max(2, int(abs(a1 - a0) / 10) + 1)
    for i in range(n + 1):
        pts.append(pol(r, a0 + (a1 - a0) * i / n))
    return polygon(pts)

def arc_through(P, Q, h):
    """Circle through P and Q whose arc bulges h to the left of P->Q."""
    mx, my = (P[0] + Q[0]) / 2, (P[1] + Q[1]) / 2
    dx, dy = Q[0] - P[0], Q[1] - P[1]
    c = math.hypot(dx, dy)
    nx, ny = dy / c, -dx / c   # left of P->Q on screen (y down)
    r = (c * c / 4 + h * h) / (2 * abs(h))
    k = (h - r) if h > 0 else (h + r)
    return (mx + nx * k, my + ny * k, r)

def halfplane(P, Q):
    """Everything to the left of P->Q."""
    dx, dy = Q[0] - P[0], Q[1] - P[1]
    c = math.hypot(dx, dy)
    ux, uy = dx / c, dy / c
    nx, ny = uy, -ux
    a = (P[0] - ux * BIG, P[1] - uy * BIG)
    b = (P[0] + ux * BIG, P[1] + uy * BIG)
    return polygon([a, b, (b[0] + nx * BIG, b[1] + ny * BIG), (a[0] + nx * BIG, a[1] + ny * BIG)])

def blade(s, P, Q, h1, h2):
    """The scythe between two arcs from P to Q bulging h1 and h2 (h1 > h2 > 0)
    to the left."""
    H = s.path(halfplane(P, Q))
    c1 = arc_through(P, Q, h1)
    seg1 = s.intersect(s.path(circle(*c1)), H)
    if h2 > 0:
        c2 = arc_through(P, Q, h2)
        return s.subtract(seg1, s.path(circle(*c2)))
    c2 = arc_through(P, Q, h2)
    H2 = s.path(halfplane(Q, P))
    return s.union(seg1, s.intersect(s.path(circle(*c2)), H2))

def bird(s):
    R = 352
    # outer wing: on the outer circle, thick at the shoulder, tip trailing
    wing_o = crescent(s, R, 104, 42, 100)
    wing_o = s.intersect(wing_o, s.path(sector(-70, 50)))
    # body and outer tail streamer: one comma
    body = crescent(s, 262, 96, 44, 132)
    body = s.intersect(body, s.path(sector(-100, 62)))
    # inner tail streamer
    tail_i = blade(s, pol(214, 4), pol(146, -84), 34, 12)
    # inner wing
    wing_i = blade(s, pol(196, 50), pol(36, -70), 78, 26)
    head = s.path(circle(*pol(220, 58), 43))
    beak = s.path(polygon([pol(238, 66), pol(206, 80), pol(196, 66)]))
    return s.union(wing_o, body, tail_i, wing_i, head, beak)

s = Shapes()
a = bird(s)
b = s.transform(a, rotate(180))
both = s.transform(s.union(a, b), translate(512, 512))
(d,) = s.solve(both)
guides = ''.join(f'<circle cx="512" cy="512" r="{r}" fill="none" stroke="#c33" stroke-width="1" opacity="0.4"/>' for r in (352, 262, 166))
write_svg(W/'k1.svg', f'<rect width="1024" height="1024" fill="#fff"/><path d="{icon_shape()}" fill="#e9eef5"/><path d="{d}" fill="#111"/>{guides}')
render(W/'k1.svg', W/'k1.png')
