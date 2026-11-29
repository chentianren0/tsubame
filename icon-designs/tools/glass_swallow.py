"""Design 1, the glass swallow: one swallow seen from above, banking up and
to the right, in blue glass on a pale sky. In the style of Apple's own icons.

Two layers: the far wing, which is see-through, and the rest of the bird in
front of it.
"""

from iconkit import *

OUT = ROOT / "1-glass-swallow"

BLUE_FLAT = "#1B7BF0"        # the colour in the layer files; Icon Composer puts the gradient on
FAR_WING_OPACITY = 0.5

# Colours of the two previews: sky from top to bottom, the bird's blue from
# top to bottom, and the colour of the shadow or glow under the glass.
DEFAULT = dict(sky=("#FFFFFF", "#DCE9F8"), blue=("#35A9FF", "#0A52DC"), under="#0B3FAE", strength=0.30, edge=0.35)
DARK = dict(sky=("#262628", "#111113"), blue=("#4DB4FF", "#0B62F0"), under="#0A50FF", strength=0.55, edge=0.16)

# The bird is drawn heading straight up, with its middle at the origin, then
# turned and moved into place.
HEADING = 42
SCALE = 1.02
WEIGHT = 4
# Where the middle of the bird's box sits. A little left of and above the
# centre of the canvas: the head and the near wing weigh more than the tail.
MIDDLE = (506, 506)

# A wing: from the shoulder out along the leading edge to a blunt tip, and
# back along the trailing edge.
WING = "M30 -128C130 -186 300 -116 426 126L412 134C332 26 196 -80 40 -22Z"
# Half the tail: one streamer, from the rump out to its tip and back to the fork.
TAIL = "M34 60C42 200 84 300 130 392L115 401C74 322 40 250 0 194L0 60Z"


def swallow(s):
    """The bird's two layers, in its own space."""
    head = s.path(circle(0, -182, 46))
    beak = s.path(polygon([(-13, -218), (0, -284), (13, -218)]))
    body = s.path(ellipse(0, -40, 56, 150))
    tail_right = s.path(TAIL)
    tail_left = s.transform(tail_right, scale(-1, 1))
    # The near wing is swept a little forward and the far wing back and
    # shortened, as they look on a bird that banks.
    near_wing = s.transform(s.path(WING), rotate(-5, 40, -60))
    far_wing = s.transform(
        s.path(WING),
        compose(scale(-1, 1), rotate(8, 40, -60), translate(40, 0), scale(0.86, 1), translate(-40, 0)),
    )
    front = s.fillet(s.union(body, tail_right, tail_left, near_wing), 26)
    front = s.union(front, head, beak)
    # Round every point, then put on a little weight so that the streamers
    # and wingtips hold at small sizes.
    front = s.expand(s.soften(s.fillet(front, 9), 6), WEIGHT)
    far_wing = s.expand(s.soften(far_wing, 6), WEIGHT)
    return front, far_wing


def placed(m):
    s = Shapes()
    front, far_wing = swallow(s)
    return s.solve(s.transform(front, m), s.transform(far_wing, m))


def preview(name, front_d, far_d, c):
    defs = (
        linear_gradient("sky", [(0, c["sky"][0]), (1, c["sky"][1])])
        + linear_gradient("blue", [(0.2, c["blue"][0]), (0.8, c["blue"][1])])
        + glass_filter("far", lift=8, blur=14, shadow=c["strength"] * 0.8, shadow_color=c["under"], rim=0.5)
        + glass_filter("front", lift=12, blur=18, shadow=c["strength"], shadow_color=c["under"], rim=0.5)
    )
    sky = f'<rect width="{SIZE}" height="{SIZE}" fill="url(#sky)"/>'
    layers = [
        f'<g filter="url(#far)" opacity="{FAR_WING_OPACITY}"><path d="{far_d}" fill="url(#blue)"/></g>',
        f'<g filter="url(#front)"><path d="{front_d}" fill="url(#blue)"/></g>',
    ]
    render_preview(OUT, name, preview_svg(sky, layers, defs, edge=c["edge"]))


def main():
    turned = compose(rotate(HEADING), scale(SCALE))
    a, b = (bounds(d) for d in placed(turned))
    box = (min(a[0], b[0]), min(a[1], b[1]), max(a[2], b[2]), max(a[3], b[3]))
    shift = translate(MIDDLE[0] - (box[0] + box[2]) / 2, MIDDLE[1] - (box[1] + box[3]) / 2)
    front_d, far_d = placed(compose(shift, turned))

    write_layer(OUT / "layers" / "1-far-wing" / "far-wing.svg", [(far_d, BLUE_FLAT)])
    write_layer(OUT / "layers" / "2-swallow" / "swallow.svg", [(front_d, BLUE_FLAT)])

    c = DEFAULT
    write_svg(
        OUT / "artwork.svg",
        f'<rect width="{SIZE}" height="{SIZE}" fill="url(#sky)"/>'
        + f'\n<path d="{far_d}" fill="url(#blue)" opacity="{FAR_WING_OPACITY}"/>'
        + f'\n<path d="{front_d}" fill="url(#blue)"/>',
        linear_gradient("sky", [(0, c["sky"][0]), (1, c["sky"][1])])
        + linear_gradient("blue", [(0.2, c["blue"][0]), (0.8, c["blue"][1])]),
    )

    preview("preview", front_d, far_d, DEFAULT)
    preview("preview-dark", front_d, far_d, DARK)
    sizes_sheet(OUT / "preview.png", OUT / "preview-sizes.png")


if __name__ == "__main__":
    main()
