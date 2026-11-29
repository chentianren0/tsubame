"""Design 2, the crest: two swallows chasing each other round a ring, drawn
as a Japanese family crest (kamon), off-white on indigo.

One swallow is drawn straight, seen from above with its wings swept back.
It is then bent round the centre of the canvas, and the second swallow is
the first turned by half a circle.
"""

from iconkit import *

OUT = ROOT / "2-crest"

INDIGO = "#1C2F63"
INDIGO_DARK = "#111B3D"      # the ground suggested for the dark appearance
WHITE = "#F6F3EA"

CENTRE = (512, 512)
RING_OUTER, RING_INNER = 384, 344

# The straight swallow, heading up, its middle near the origin.
HEAD = (0, -194, 35)
BEAK = [(-12, -222), (0, -254), (12, -222)]
BODY = (0, -74, 46, 138)
WING = "M28 -158C116 -160 184 -24 178 150C150 44 104 -36 36 -72Z"
TAIL = "M30 10C38 110 62 200 96 276C60 226 30 168 0 118L0 10Z"

# The bend. The swallow's length runs along a circle of this radius, and its
# width runs across it. The outer wing is stretched by the bend and the inner
# one squeezed, as on a bird in a tight turn.
RADIUS = 200
START = -10          # where the swallow's middle sits, in degrees clockwise from twelve o'clock
ALONG = 1.10         # scale along the circle
ACROSS = 0.72        # scale across it


def straight_swallow(s):
    head = s.path(circle(*HEAD))
    beak = s.path(polygon(BEAK))
    body = s.path(ellipse(*BODY))
    tail_right = s.path(TAIL)
    tail_left = s.transform(tail_right, scale(-1, 1))
    wing_right = s.path(WING)
    wing_left = s.transform(wing_right, scale(-1, 1))
    bird = s.fillet(s.union(body, tail_right, tail_left, wing_right, wing_left), 14)
    return s.fillet(s.union(bird, head, beak), 6)


def bend(x, y):
    return polar(*CENTRE, RADIUS + x * ACROSS, START + math.degrees(-y * ALONG / RADIUS))


def preview(name, ring_d, swallows_d, ground_colour):
    ground = f'<rect width="{SIZE}" height="{SIZE}" fill="{ground_colour}"/>'
    defs = glass_filter("crest", lift=6, blur=10, shadow=0.26, shadow_color="#060D26", rim=0.5, shade=0.08)
    crest = f'<g filter="url(#crest)"><path d="{ring_d}" fill="{WHITE}"/><path d="{swallows_d}" fill="{WHITE}"/></g>'
    render_preview(OUT, name, preview_svg(ground, [crest], defs, edge=0.25))


def main():
    s = Shapes()
    (straight,) = s.solve(straight_swallow(s))
    first = warp(straight, bend)

    s = Shapes()
    one = s.path(first)
    pair = s.union(one, s.transform(one, rotate(180, *CENTRE)))
    ring = s.subtract(s.path(circle(*CENTRE, RING_OUTER)), s.path(circle(*CENTRE, RING_INNER)))
    swallows_d, ring_d = s.solve(pair, ring)

    write_layer(OUT / "layers" / "1-crest" / "1-ring.svg", [(ring_d, WHITE)])
    write_layer(OUT / "layers" / "1-crest" / "2-swallows.svg", [(swallows_d, WHITE)])
    write_svg(
        OUT / "artwork.svg",
        f'<rect width="{SIZE}" height="{SIZE}" fill="{INDIGO}"/>'
        + f'\n<path d="{ring_d}" fill="{WHITE}"/>\n<path d="{swallows_d}" fill="{WHITE}"/>',
    )

    preview("preview", ring_d, swallows_d, INDIGO)
    preview("preview-dark", ring_d, swallows_d, INDIGO_DARK)
    sizes_sheet(OUT / "preview.png", OUT / "preview-sizes.png")


if __name__ == "__main__":
    main()
