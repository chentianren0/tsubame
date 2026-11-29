import sys
sys.path.insert(0, '../../tools')
from iconkit import *
from pathlib import Path
W = Path('../1-glass-swallow')

def bird(s, far_span=0.84, far_sweep=10, near_sweep=-4):
    head = s.path(circle(0, -172, 54))
    beak = s.path(polygon([(-20, -206), (0, -262), (20, -206)]))
    body = s.path(ellipse(0, -40, 62, 156))
    tail_half = "M34 70C40 220 82 330 132 432C84 344 44 262 0 196L0 70Z"
    tail_r = s.path(tail_half)
    tail_l = s.transform(tail_r, scale(-1, 1))
    wing = "M36 -128C120 -182 262 -128 396 112C300 14 176 -14 40 34Z"
    wing_r = s.transform(s.path(wing), rotate(near_sweep, 40, -50))
    wing_l = s.transform(s.path(wing), compose(scale(-1, 1), rotate(far_sweep, 40, -50), translate(40, 0), scale(far_span, 1), translate(-40, 0)))
    core = s.union(head, beak, body, tail_r, tail_l)
    return core, wing_r, wing_l

s = Shapes()
core, wr, wl = bird(s)
whole = s.union(core, wr, wl)
whole = s.soften(whole, 7)
place = compose(translate(512, 512), rotate(40), scale(0.9), translate(0, -85))
whole_p = s.transform(whole, place)
(d,) = s.solve(whole_p)
write_svg(W/'draft1.svg', f'<rect width="1024" height="1024" fill="#fff"/><path d="{icon_shape()}" fill="#e9eef5"/><path d="{d}" fill="#111"/>')
render(W/'draft1.svg', W/'draft1.png')
