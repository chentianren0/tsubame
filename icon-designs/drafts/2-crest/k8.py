import sys, math
sys.path.insert(0, '../2-crest')
sys.path.insert(0, '../../tools')
from iconkit import *
from k5 import BIRD
from k6 import chase
from pathlib import Path
from PIL import Image
W = Path('../2-crest')

B = dict(BIRD)
B.update(
    head_y=-194, head_r=35, beak=(11, -222, -260), body=(-74, 46, 138),
    tail="M30 10C38 110 62 200 96 276C60 226 30 168 0 118L0 10Z",
    wing="M28 -158C116 -160 184 -24 178 150C150 44 104 -36 36 -72Z",
)
variants = {
    'k8a': dict(RHO0=198, TH0=-16, K=1.00, kx=0.72),
    'k8b': dict(RHO0=204, TH0=-12, K=1.06, kx=0.68),
    'k8c': dict(RHO0=200, TH0=-10, K=1.10, kx=0.72),
}
for n, v in variants.items():
    chase(B, v['RHO0'], v['TH0'], v['K'], (384, 344), n, kx=v['kx'])
sheet = Image.new('RGB', (3072, 1024 + 200), (255,255,255))
for i, n in enumerate(variants):
    im = Image.open(W/f'{n}.png').convert('RGB')
    sheet.paste(im, (i*1024, 0))
    x = i*1024 + 40
    for sz in (180, 120, 80, 60, 40):
        sheet.paste(im.resize((sz, sz), Image.LANCZOS), (x, 1024 + 190 - sz)); x += sz + 24
sheet.save(W/'k8sheet.png')
