import sys, math
sys.path.insert(0, '../2-crest')
sys.path.insert(0, '../../tools')
from iconkit import *
from k3 import arc3, outline
from pathlib import Path
from PIL import Image
W = Path('../2-crest')

def pp(r, t):
    return polar(0, 0, r, t)

def build(P, name, ring=None, turn=0, fg='#f6f3ea', bg='#1c2f63', scale_=1.0):
    parts = {}
    parts['head'] = circle(*pp(*P['head'][:2]), P['head'][2])
    parts['beak'] = polygon([pp(*p) for p in P['beak']])
    for k in ('body', 'tail', 'wing_o', 'wing_i'):
        parts[k] = outline(P[k], pp)
    s = Shapes()
    cols = {'head':'#c22','beak':'#e80','body':'#333','tail':'#06c','wing_o':'#093','wing_i':'#90c'}
    names = {k: s.path(d) for k, d in parts.items()}
    place = compose(translate(512, 512), rotate(turn), scale(scale_))
    a = s.union(*names.values())
    b = s.transform(a, rotate(180))
    whole = s.transform(s.union(a, b), place)
    if ring:
        whole = s.union(whole, s.transform(s.subtract(s.path(circle(0, 0, ring[0])), s.path(circle(0, 0, ring[1]))), translate(512, 512)))
    solved = s.solve(*[s.transform(n, place) for n in names.values()], whole)
    dbg = ''.join(f'<path d="{d}" fill="{cols[k]}" opacity="0.8"/>' for k, d in zip(names, solved[:-1]))
    write_svg(W/f'{name}dbg.svg', f'<rect width="1024" height="1024" fill="#fff"/>{dbg}<circle cx="512" cy="512" r="350" fill="none" stroke="#c33" opacity="0.4"/>')
    render(W/f'{name}dbg.svg', W/f'{name}dbg.png')
    write_svg(W/f'{name}.svg', f'<rect width="1024" height="1024" fill="#fff"/><path d="{icon_shape()}" fill="{bg}"/><path d="{solved[-1]}" fill="{fg}"/>')
    render(W/f'{name}.svg', W/f'{name}.png')
    sheet = Image.new('RGB', (2048, 1024), (255,255,255))
    sheet.paste(Image.open(W/f'{name}dbg.png').convert('RGB'), (0,0)); sheet.paste(Image.open(W/f'{name}.png').convert('RGB'), (1024,0))
    sheet.save(W/f'{name}sheet.png')
    return solved[-1]

if __name__ == '__main__':
    P = dict(
        head=(206, 66, 34),
        beak=[(226, 74), (203, 89), (186, 74)],
        body=[((236, 60), (246, 30)), ((226, 0), None), ((186, 0), (166, 30)), ((176, 60), None)],
        tail=[((226, 2), (250, -40)), ((300, -82), (238, -52)), ((206, -20), (182, -52)), ((150, -82), (166, -40)), ((186, 2), None)],
        wing_o=[((238, 52), (306, 46)), ((350, 30), (350, -14)), ((350, -58), (306, -20)), ((236, 22), None)],
        wing_i=[((176, 54), (99, 52)), ((46, -30), (97, 23.5)), ((170, 34), None)],
    )
    build(P, 'k4')
