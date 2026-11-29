import sys
sys.path.insert(0, '../3-on-the-line')
from w2 import *
B = dict(
    belly=(0, 0, 112, 150), head=(28, -166, 78), rest=(34, 146),
    wing=[((-30, -150), (-122, 10)), ((-66, 300), (6, 96)), ((14, -112), None)],
    tail1=[(-96, 120), (-40, 180), (-146, 436)],
    tail2=[(-70, 150), (-20, 170), (-66, 452)],
    throat=(88, -116, 56),
    beak=[(100, -192), (150, -174), (104, -152)],
    eye=(58, -188, 14), pupil=(61, -188, 6.5),
)
build('w3', P=B, sun=(512, 478, 310))
from PIL import Image
im = Image.open(W/'w3.png').convert('RGBA')
sheet = Image.new('RGBA', (700, 220), (236, 238, 243, 255))
x = 20
for sz in (180, 120, 80, 60, 40, 29):
    sheet.alpha_composite(im.resize((sz, sz), Image.LANCZOS), (x, 200 - sz)); x += sz + 20
sheet.save(W/'w3small.png')
