import sys, math
sys.path.insert(0, '../3-on-the-line')
from w2 import *

def build4(name, turn=16, foot_x=548, P=None, sun=(512, 478, 310), bgc=('#f9b85e', '#ee7a3c'), W3=None):
    s = Shapes()
    perch, top, bottom = W3
    rest = P['rest']
    m0 = rotate(turn)
    rx, ry = apply(m0, *rest)
    fy = perch.at_x(foot_x) - perch.width / 2 + 2
    m = compose(translate(foot_x - rx, fy - ry), m0)
    T = lambda n: s.transform(n, m)
    belly = s.path(ellipse(*P['belly']))
    head = s.path(circle(*P['head']))
    edge = P['wing'][1]   # the wing's front edge: tip, via, shoulder
    wing = s.path(outline(P['wing']))
    behind = s.path(outline([(P['wing'][2][0], None), ((-500, -500), None), ((-500, 500), None), (edge[0], edge[1])]))
    tail1 = s.path(polygon(P['tail1']))
    tail2 = s.path(polygon(P['tail2']))
    throat = s.path(circle(*P['throat']))
    beak = s.path(polygon(P['beak']))
    eye = s.path(circle(*P['eye']))
    pupil = s.path(circle(*P['pupil']))
    back_body = s.union(wing, s.intersect(belly, behind))
    cap = s.subtract(head, throat, eye)
    belly_v = s.subtract(belly, back_body, head, throat)
    throat_v = s.subtract(throat, back_body)
    back = s.union(back_body, tail1, tail2)
    wires_n = s.union(perch.shape(s), top.shape(s), bottom.shape(s))
    sl = math.degrees(math.atan(perch.slope(foot_x)))
    toes = []
    for dx in (-20, 14):
        x = foot_x + dx
        toes.append(s.transform(s.path(ellipse(0, 0, 10, 14)), compose(translate(x, perch.at_x(x)), rotate(sl))))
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

B = dict(
    belly=(0, 0, 112, 150), head=(28, -166, 78), rest=(34, 146),
    wing=[((-30, -150), (-122, 10)), ((-66, 300), (6, 96)), ((14, -112), None)],
    tail1=[(-96, 120), (-40, 180), (-138, 412)],
    tail2=[(-70, 150), (-20, 170), (-64, 428)],
    throat=(72, -118, 50),
    beak=[(100, -192), (150, -174), (104, -152)],
    eye=(58, -188, 14), pupil=(61, -188, 6.5),
)
fan = (Wire(-20, 664, 1044, 620, 24, 18), Wire(-20, 318, 1044, 138, 18, 14), Wire(-20, 884, 1044, 1000, 16, 14))
flat = (Wire(-20, 676, 1044, 628, 26, 18), Wire(-20, 196, 1044, 150, 22, 14), Wire(-20, 962, 1044, 936, 18, 14))
build4('w4a', P=B, W3=fan)
build4('w4b', P=B, W3=flat)
from PIL import Image
sheet = Image.new('RGB', (2048, 1024 + 210), (236, 238, 243))
for i, n in enumerate(['w4a', 'w4b']):
    im = Image.open(W/f'{n}.png').convert('RGBA')
    sheet.paste(im, (i*1024, 0), im)
    x = i*1024 + 30
    for sz in (180, 120, 80, 60, 40, 29):
        sm = im.resize((sz, sz), Image.LANCZOS); sheet.paste(sm, (x, 1024 + 195 - sz), sm); x += sz + 20
sheet.save(W/'w4sheet.png')
