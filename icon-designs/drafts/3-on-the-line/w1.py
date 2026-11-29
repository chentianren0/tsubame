import sys, math
sys.path.insert(0, '../2-crest')
sys.path.insert(0, '../../tools')
from iconkit import *
from k3 import arc3
from pathlib import Path
from PIL import Image
W = Path('../3-on-the-line')

def outline(vertices):
    d = f"M{fmt(vertices[0][0][0])} {fmt(vertices[0][0][1])}"
    for i, (p, via) in enumerate(vertices):
        q = vertices[(i + 1) % len(vertices)][0]
        d += arc3(p, via, q) if via else f"L{fmt(q[0])} {fmt(q[1])}"
    return d + "Z"

NAVY, RUST, CREAM, SUN = '#1c2a4f', '#c9482b', '#fbf2df', '#ffe6a3'

def wire(s, x0, y0, x1, y1, sag, width):
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2 + 2 * sag
    return s.stroke(f"M{x0} {y0}Q{mx} {my} {x1} {y1}", width, cap="butt")

def build(name, turn=24, at=(505, 470), k=1.0):
    s = Shapes()
    m = compose(translate(*at), rotate(turn), scale(k))
    T = lambda n: s.transform(n, m)
    belly = s.path(ellipse(0, 0, 108, 172))
    head = s.path(circle(22, -186, 80))
    wing = s.path(outline([((-48, -228), (-128, 40)), ((-36, 352), (48, 120)), ((58, -96), None)]))
    tail1 = s.path(polygon([(-78, 120), (-22, 150), (-124, 470)]))
    tail2 = s.path(polygon([(-44, 140), (12, 150), (-34, 484)]))
    throat = s.intersect(s.path(circle(66, -136, 64)), s.union(head, belly))
    beak = s.path(polygon([(94, -208), (146, -190), (97, -170)]))
    eye = s.path(circle(52, -206, 14))
    pupil = s.path(circle(55, -206, 6.5))
    cap = s.subtract(head, throat, eye)
    belly_v = s.subtract(belly, wing, head, throat)
    throat_v = s.subtract(throat, wing)
    back = s.union(wing, tail1, tail2)
    wires = s.union(wire(s, -20, 262, 1044, 214, 22, 12), wire(s, -20, 668, 1044, 620, 26, 14), wire(s, -20, 930, 1044, 900, 20, 12))
    out = s.solve(T(back), wires, T(belly_v), T(cap), T(throat_v), T(beak), T(eye), T(pupil))
    back_d, wires_d, belly_d, cap_d, throat_d, beak_d, eye_d, pupil_d = out
    defs = linear_gradient('bg', [(0, '#f9b85e'), (1, '#ee7a3c')])
    bg = f'<rect width="1024" height="1024" fill="url(#bg)"/><circle cx="540" cy="470" r="300" fill="{SUN}"/>'
    layers = [
        f'<path d="{back_d}" fill="{NAVY}"/>',
        f'<path d="{wires_d}" fill="{NAVY}"/>',
        f'<path d="{belly_d}" fill="{CREAM}"/><path d="{cap_d}" fill="{NAVY}"/><path d="{throat_d}" fill="{RUST}"/><path d="{beak_d}" fill="{NAVY}"/><path d="{eye_d}" fill="{CREAM}"/><path d="{pupil_d}" fill="{NAVY}"/>',
    ]
    (W/f'{name}.svg').write_text(preview_svg(bg, layers, defs))
    render(W/f'{name}.svg', W/f'{name}.png')

build('w1')
