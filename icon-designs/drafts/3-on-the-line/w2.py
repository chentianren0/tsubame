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

class Wire:
    def __init__(self, x0, y0, x1, y1, sag, width):
        self.a = (x0, y0); self.b = (x1, y1); self.c = ((x0 + x1) / 2, (y0 + y1) / 2 + 2 * sag); self.width = width
    def at_x(self, x):
        t = (x - self.a[0]) / (self.b[0] - self.a[0])
        for _ in range(8):   # the control point is mid-way in x, so x is linear in t
            pass
        y = (1 - t) ** 2 * self.a[1] + 2 * t * (1 - t) * self.c[1] + t * t * self.b[1]
        return y
    def slope(self, x):
        return (self.at_x(x + 1) - self.at_x(x - 1)) / 2
    def shape(self, s):
        return s.stroke(f"M{self.a[0]} {self.a[1]}Q{fmt(self.c[0])} {fmt(self.c[1])} {self.b[0]} {self.b[1]}", self.width, cap="butt")

def build(name, turn=16, foot_x=548, k=1.0, P=None, sun=(540, 470, 300), bgc=('#f9b85e', '#ee7a3c'), wires=None, show_bottom=True):
    s = Shapes()
    perch = Wire(-20, 676, 1044, 628, 26, 16)
    top = Wire(-20, 196, 1044, 150, 22, 13)
    bottom = Wire(-20, 932, 1044, 902, 20, 13)
    # the point of the belly that rests on the wire, in the bird's own space
    rest = P['rest']
    m0 = compose(rotate(turn), scale(k))
    rx, ry = apply(m0, *rest)
    fy = perch.at_x(foot_x) - perch.width / 2 + 2
    m = compose(translate(foot_x - rx, fy - ry), m0)
    T = lambda n: s.transform(n, m)
    belly = s.path(ellipse(*P['belly']))
    head = s.path(circle(*P['head']))
    wing = s.path(outline(P['wing']))
    tail1 = s.path(polygon(P['tail1']))
    tail2 = s.path(polygon(P['tail2']))
    throat = s.intersect(s.path(circle(*P['throat'])), s.union(head, belly))
    beak = s.path(polygon(P['beak']))
    eye = s.path(circle(*P['eye']))
    pupil = s.path(circle(*P['pupil']))
    cap = s.subtract(head, throat, eye)
    belly_v = s.subtract(belly, wing, head, throat)
    throat_v = s.subtract(throat, wing)
    back = s.union(wing, tail1, tail2)
    wire_list = [perch.shape(s), top.shape(s)] + ([bottom.shape(s)] if show_bottom else [])
    wires_n = s.union(*wire_list)
    # feet: two toes over the wire
    sl = math.degrees(math.atan(perch.slope(foot_x)))
    toes = []
    for dx in (-20, 14):
        x = foot_x + dx
        y = perch.at_x(x)
        toes.append(s.transform(s.path(ellipse(0, 0, 11, 15)), compose(translate(x, y), rotate(sl))))
    feet = s.union(*toes)
    out = s.solve(T(back), wires_n, T(belly_v), T(cap), T(throat_v), T(beak), T(eye), T(pupil), feet)
    back_d, wires_d, belly_d, cap_d, throat_d, beak_d, eye_d, pupil_d, feet_d = out
    defs = linear_gradient('bg', [(0, bgc[0]), (1, bgc[1])])
    bg = f'<rect width="1024" height="1024" fill="url(#bg)"/><circle cx="{sun[0]}" cy="{sun[1]}" r="{sun[2]}" fill="{SUN}"/>'
    layers = [
        f'<path d="{back_d}" fill="{NAVY}"/>',
        f'<path d="{wires_d}" fill="{NAVY}"/>',
        f'<path d="{belly_d}" fill="{CREAM}"/><path d="{cap_d}" fill="{NAVY}"/><path d="{throat_d}" fill="{RUST}"/><path d="{beak_d}" fill="{NAVY}"/><path d="{eye_d}" fill="{CREAM}"/><path d="{pupil_d}" fill="{NAVY}"/>',
        f'<path d="{feet_d}" fill="{NAVY}"/>',
    ]
    (W/f'{name}.svg').write_text(preview_svg(bg, layers, defs))
    render(W/f'{name}.svg', W/f'{name}.png')

BIRD = dict(
    belly=(0, 0, 112, 150), head=(28, -166, 78), rest=(34, 146),
    wing=[((-58, -196), (-124, 0)), ((-66, 300), (6, 96)), ((14, -112), None)],
    tail1=[(-104, 150), (-58, 200), (-150, 452)],
    tail2=[(-84, 180), (-36, 196), (-62, 470)],
    throat=(78, -124, 58),
    beak=[(100, -190), (150, -172), (102, -150)],
    eye=(58, -186, 14), pupil=(61, -186, 6.5),
)
if __name__ == '__main__':
    build('w2', P=BIRD)
