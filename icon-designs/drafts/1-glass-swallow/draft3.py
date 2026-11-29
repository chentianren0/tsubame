import sys
sys.path.insert(0, '../../tools')
from iconkit import *
from pathlib import Path
W = Path('../1-glass-swallow')

def bird(s, far_span=0.86, far_sweep=8, near_sweep=-5):
    head = s.path(circle(0, -182, 46))
    beak = s.path(polygon([(-12, -218), (0, -272), (12, -218)]))
    body = s.path(ellipse(0, -40, 56, 150))
    tail_half = "M34 60C42 220 92 344 150 458C92 362 46 272 0 204L0 60Z"
    tail_r = s.path(tail_half)
    tail_l = s.transform(tail_r, scale(-1, 1))
    wing = "M30 -128C130 -186 296 -116 420 130C336 24 196 -80 40 -22Z"
    near = s.transform(s.path(wing), rotate(near_sweep, 40, -60))
    far = s.transform(s.path(wing), compose(scale(-1, 1), rotate(far_sweep, 40, -60), translate(40, 0), scale(far_span, 1), translate(-40, 0)))
    core = s.fillet(s.union(body, tail_r, tail_l, near), 26)
    core = s.union(core, head, beak)
    core = s.soften(s.fillet(core, 9), 6)
    far = s.soften(far, 6)
    return core, far

s = Shapes()
core, far = bird(s)
place = compose(translate(512, 512), rotate(42), scale(1.12), translate(8, -78))
core_d, far_d = s.solve(s.transform(core, place), s.transform(far, place))

def variant(name, bg, core_fill, far_fill, far_op, defs, shadow_color="#000", shadow=0.22, rim=0.6):
    d = defs + glass_filter("g1", lift=8, blur=12, shadow=shadow*0.8, shadow_color=shadow_color, rim=rim) + glass_filter("g2", lift=12, blur=16, shadow=shadow, shadow_color=shadow_color, rim=rim)
    layers = [
        f'<g filter="url(#g1)" opacity="{far_op}"><path d="{far_d}" fill="{far_fill}"/></g>',
        f'<g filter="url(#g2)"><path d="{core_d}" fill="{core_fill}"/></g>',
    ]
    (W/f'{name}.svg').write_text(preview_svg(bg, layers, d))
    render(W/f'{name}.svg', W/f'{name}.png')

variant('d3a', '<rect width="1024" height="1024" fill="url(#bg)"/>', '#fff', '#fff', 0.72,
        linear_gradient('bg', [(0, '#41B4FF'), (1, '#0B62EA')]), shadow_color="#062a7a", shadow=0.35)
variant('d3b', '<rect width="1024" height="1024" fill="url(#bg)"/>', 'url(#bird)', 'url(#bird)', 0.55,
        linear_gradient('bg', [(0, '#FFFFFF'), (1, '#DDEAF8')]) + linear_gradient('bird', [(0.2, '#2FA4FF'), (0.8, '#0A56E0')]), shadow_color="#0b3fae", shadow=0.3, rim=0.5)
from PIL import Image
a = Image.open(W/'d3a.png'); b = Image.open(W/'d3b.png')
sheet = Image.new('RGBA', (2048+60, 1024+40), (120,124,132,255))
sheet.alpha_composite(a, (20,20)); sheet.alpha_composite(b, (1064,20))
sheet.save(W/'d3.png')
