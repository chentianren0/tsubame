"""Design 3, on the line: a swallow sitting on telephone wires in front of a
low sun, built from flat geometric shapes in the manner of mid-century
nature illustration.

Back to front: the sun, the swallow's tail and folded wing, the wires, and
the rest of the swallow, which sits on the middle wire.
"""

from iconkit import *

OUT = ROOT / "3-on-the-line"

# Colours: the default is a low sun in an evening sky. The dark appearance
# suggested here turns it into night, with the sun as the moon.
DEFAULT = dict(sky=("#F9B85E", "#EE7A3C"), sun="#FFE6A3", navy="#1C2A4F", rust="#C9482B", cream="#FBF2DF", under="#3A1508")
DARK = dict(sky=("#2A3A78", "#141C44"), sun="#F3E6B4", navy="#090E22", rust="#C9482B", cream="#F4ECDA", under="#02040C")

SUN_DISC = (512, 478, 310)

# The swallow is drawn upright in its own space, facing right, and then
# leaned forward and set down on the wire.
LEAN = 16
BELLY = (0, 0, 112, 150)
HEAD = (28, -166, 78)
THROAT = (66, -116, 38, 54, 20)
BEAK = [(100, -192), (148, -174), (104, -152)]
EYE = (58, -188, 14)
PUPIL = (61, -188, 6.5)
# The folded wing: from the nape down the back to its tip, and up the front
# edge to the shoulder.
WING_BACK = [(-40, -160), (-126, 0), (-66, 300)]
WING_FRONT = [(-66, 300), (6, 96), (14, -112)]
TAIL = [
    [(-96, 120), (-40, 180), (-138, 412)],
    [(-70, 150), (-20, 170), (-64, 428)],
]
REST = (34, 146)     # the point of the belly that rests on the wire
FOOT_X = 548         # where on the canvas the swallow sits
TOES = (-20, 14)


class Wire:
    """A wire across the canvas: its two ends, how far it sags, its width."""

    def __init__(self, left, right, sag, width):
        self.a, self.b, self.width = left, right, width
        self.c = ((left[0] + right[0]) / 2, (left[1] + right[1]) / 2 + 2 * sag)

    def y(self, x):
        t = (x - self.a[0]) / (self.b[0] - self.a[0])
        return (1 - t) ** 2 * self.a[1] + 2 * t * (1 - t) * self.c[1] + t * t * self.b[1]

    def slope(self, x):
        return math.degrees(math.atan((self.y(x + 1) - self.y(x - 1)) / 2))

    def shape(self, s):
        d = f"M{self.a[0]} {self.a[1]}Q{fmt(self.c[0])} {fmt(self.c[1])} {self.b[0]} {self.b[1]}"
        return s.stroke(d, self.width, cap="butt")


# The wires run off both edges and spread toward the right, as wires do that
# come from a pole far off to the left.
PERCH = Wire((-20, 664), (1044, 622), 24, 18)
ABOVE = Wire((-20, 300), (1044, 150), 18, 14)
BELOW = Wire((-20, 892), (1044, 990), 16, 14)


def main():
    s = Shapes()
    lean = rotate(LEAN)
    rx, ry = apply(lean, *REST)
    sit = compose(translate(FOOT_X - rx, PERCH.y(FOOT_X) - PERCH.width / 2 + 2 - ry), lean)

    belly = s.path(ellipse(*BELLY))
    head = s.path(circle(*HEAD))
    throat = s.path(ellipse(*THROAT))
    beak = s.path(polygon(BEAK))
    eye = s.path(circle(*EYE))
    pupil = s.path(circle(*PUPIL))
    wing = s.path(outline([(WING_BACK[0], WING_BACK[1]), (WING_FRONT[0], WING_FRONT[1]), (WING_FRONT[2], None)]))
    # Everything of the body behind the wing's front edge is covered by the wing.
    behind = s.path(outline([(WING_FRONT[2], None), ((-500, -500), None), ((-500, 500), None), (WING_FRONT[0], WING_FRONT[1])]))
    back = s.union(wing, s.intersect(belly, behind))
    tail = s.union(*[s.path(polygon(t)) for t in TAIL])

    toes = [
        s.transform(s.path(ellipse(0, 0, 10, 14)), compose(translate(FOOT_X + dx, PERCH.y(FOOT_X + dx)), rotate(PERCH.slope(FOOT_X + dx))))
        for dx in TOES
    ]

    def placed(shape):
        return s.transform(shape, sit)

    tail_and_wing = placed(s.union(back, tail))
    wires = s.union(PERCH.shape(s), ABOVE.shape(s), BELOW.shape(s))
    cream = placed(s.union(s.subtract(belly, back, head, throat), eye))
    rust = placed(s.subtract(throat, back))
    navy = s.union(placed(s.union(s.subtract(head, throat, eye), pupil, beak)), *toes)
    sun = s.path(circle(*SUN_DISC))

    sun_d, back_d, wires_d, cream_d, rust_d, navy_d = s.solve(sun, tail_and_wing, wires, cream, rust, navy)
    c = DEFAULT

    layers_dir = OUT / "layers"
    write_layer(layers_dir / "1-sun" / "sun.svg", [(sun_d, c["sun"])])
    write_layer(layers_dir / "2-tail-and-wing" / "tail-and-wing.svg", [(back_d, c["navy"])])
    write_layer(layers_dir / "3-wires" / "wires.svg", [(wires_d, c["navy"])])
    write_layer(layers_dir / "4-swallow" / "1-cream.svg", [(cream_d, c["cream"])])
    write_layer(layers_dir / "4-swallow" / "2-rust.svg", [(rust_d, c["rust"])])
    write_layer(layers_dir / "4-swallow" / "3-navy.svg", [(navy_d, c["navy"])])

    stack = [(sun_d, c["sun"]), (back_d, c["navy"]), (wires_d, c["navy"]), (cream_d, c["cream"]), (rust_d, c["rust"]), (navy_d, c["navy"])]
    write_svg(
        OUT / "artwork.svg",
        f'<rect width="{SIZE}" height="{SIZE}" fill="url(#sky)"/>\n' + paths_svg(stack).replace("/><", "/>\n<"),
        linear_gradient("sky", [(0, c["sky"][0]), (1, c["sky"][1])]),
    )

    def preview(name, c):
        defs = (
            linear_gradient("sky", [(0, c["sky"][0]), (1, c["sky"][1])])
            + glass_filter("sun", lift=4, blur=14, shadow=0.16, shadow_color=c["under"], rim=0.5, shade=0.05)
            + glass_filter("back", lift=6, blur=9, shadow=0.26, shadow_color=c["under"], rim=0.22, shade=0.0)
            + glass_filter("wires", lift=4, blur=5, shadow=0.24, shadow_color=c["under"], rim=0.2, shade=0.0)
            + glass_filter("bird", lift=6, blur=9, shadow=0.28, shadow_color=c["under"], rim=0.3, shade=0.06)
        )
        sky = f'<rect width="{SIZE}" height="{SIZE}" fill="url(#sky)"/>'
        layers = [
            f'<g filter="url(#sun)"><path d="{sun_d}" fill="{c["sun"]}"/></g>',
            f'<g filter="url(#back)"><path d="{back_d}" fill="{c["navy"]}"/></g>',
            f'<g filter="url(#wires)"><path d="{wires_d}" fill="{c["navy"]}"/></g>',
            f'<g filter="url(#bird)"><path d="{cream_d}" fill="{c["cream"]}"/><path d="{rust_d}" fill="{c["rust"]}"/><path d="{navy_d}" fill="{c["navy"]}"/></g>',
        ]
        render_preview(OUT, name, preview_svg(sky, layers, defs, edge=0.3))

    preview("preview", DEFAULT)
    preview("preview-dark", DARK)
    sizes_sheet(OUT / "preview.png", OUT / "preview-sizes.png")


if __name__ == "__main__":
    main()
