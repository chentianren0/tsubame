"""Shared helpers for the icon designs.

Each design is a Python file that describes its shapes, lets `pathops.swift`
do the path arithmetic, and writes three things: the layer files for Icon
Composer, one flat SVG of the whole artwork, and a PNG preview.

The preview is a drawing of the intended result, not the real thing: the
icon's outline and the glass are imitated here, and Icon Composer and the
system draw the real ones.

Needs macOS (swiftc, CoreGraphics), Google Chrome for rendering and Pillow.
"""

import json
import math
import os
import re
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
SIZE = 1024
CHROME = os.environ.get(
    "CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
)
CACHE = Path(tempfile.gettempdir()) / "tsubame-icon-tools"


def fmt(v):
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s == "-0" else s


# ---------------------------------------------------------------- transforms
# A transform is (a, b, c, d, e, f): x' = a x + c y + e, y' = b x + d y + f.

IDENTITY = (1, 0, 0, 1, 0, 0)


def compose(*ms):
    """The transform that applies ms[-1] first and ms[0] last."""
    out = IDENTITY
    for m in ms:
        a1, b1, c1, d1, e1, f1 = out
        a2, b2, c2, d2, e2, f2 = m
        out = (
            a1 * a2 + c1 * b2,
            b1 * a2 + d1 * b2,
            a1 * c2 + c1 * d2,
            b1 * c2 + d1 * d2,
            a1 * e2 + c1 * f2 + e1,
            b1 * e2 + d1 * f2 + f1,
        )
    return out


def translate(x, y):
    return (1, 0, 0, 1, x, y)


def scale(sx, sy=None):
    return (sx, 0, 0, sx if sy is None else sy, 0, 0)


def rotate(deg, cx=0, cy=0):
    """Clockwise on screen, about (cx, cy)."""
    t = math.radians(deg)
    c, s = math.cos(t), math.sin(t)
    return compose(translate(cx, cy), (c, s, -s, c, 0, 0), translate(-cx, -cy))


def apply(m, x, y):
    a, b, c, d, e, f = m
    return (a * x + c * y + e, b * x + d * y + f)


# -------------------------------------------------------------------- shapes
# Shapes are SVG path strings with absolute M L Q C Z only.

KAPPA = 0.5522847498


def circle(cx, cy, r):
    return ellipse(cx, cy, r, r)


def ellipse(cx, cy, rx, ry, rot=0):
    kx, ky = rx * KAPPA, ry * KAPPA
    pts = [
        (rx, 0), (rx, ky), (kx, ry), (0, ry), (-kx, ry), (-rx, ky), (-rx, 0),
        (-rx, -ky), (-kx, -ry), (0, -ry), (kx, -ry), (rx, -ky), (rx, 0),
    ]
    m = compose(translate(cx, cy), rotate(rot))
    p = [apply(m, x, y) for x, y in pts]
    d = f"M{fmt(p[0][0])} {fmt(p[0][1])}"
    for i in range(1, 13, 3):
        d += "C" + " ".join(f"{fmt(x)} {fmt(y)}" for x, y in p[i:i + 3])
    return d + "Z"


def polygon(points):
    return "M" + "L".join(f"{fmt(x)} {fmt(y)}" for x, y in points) + "Z"


def polar(cx, cy, r, deg):
    """A point at angle deg, clockwise from twelve o'clock."""
    t = math.radians(deg)
    return (cx + r * math.sin(t), cy - r * math.cos(t))


def icon_shape(size=SIZE):
    """The outline the system cuts an icon to, measured from macOS 27's own
    icons: straight sides, and corners that are a superellipse of exponent
    2.43 over 30.3 % of the side."""
    s = size
    c = 0.3034 * s
    n = 2.43
    quarter = []
    steps = 48
    for i in range(steps + 1):
        t = (math.pi / 2) * i / steps
        quarter.append((math.cos(t) ** (2 / n), math.sin(t) ** (2 / n)))
    pts = []
    corners = [
        (s - c, c, 1, -1, True), (s - c, s - c, 1, 1, False),
        (c, s - c, -1, 1, True), (c, c, -1, -1, False),
    ]
    for cx, cy, sx, sy, reverse in corners:
        q = quarter[::-1] if reverse else quarter
        pts += [(cx + sx * c * u, cy + sy * c * v) for u, v in q]
    return polygon(pts)


def _circumcenter(p, x, q):
    ax, ay = p
    bx, by = x
    cx, cy = q
    d = 2 * (ax * (by - cy) + bx * (cy - ay) + cx * (ay - by))
    if abs(d) < 1e-9:
        return None
    a2, b2, c2 = ax * ax + ay * ay, bx * bx + by * by, cx * cx + cy * cy
    return (
        (a2 * (by - cy) + b2 * (cy - ay) + c2 * (ay - by)) / d,
        (a2 * (cx - bx) + b2 * (ax - cx) + c2 * (bx - ax)) / d,
    )


def arc_through(p, x, q):
    """Path segments (no move) for the circular arc from p through x to q."""
    o = _circumcenter(p, x, q)
    if o is None:
        return f"L{fmt(q[0])} {fmt(q[1])}"
    r = math.hypot(p[0] - o[0], p[1] - o[1])
    a0 = math.atan2(p[1] - o[1], p[0] - o[0])
    ax = math.atan2(x[1] - o[1], x[0] - o[0])
    a1 = math.atan2(q[1] - o[1], q[0] - o[0])
    turn = (a1 - a0) % (2 * math.pi)
    if (ax - a0) % (2 * math.pi) > turn:
        turn -= 2 * math.pi
    n = max(1, math.ceil(abs(turn) / (math.pi / 4)))
    d = ""
    for i in range(n):
        t0 = a0 + turn * i / n
        t1 = a0 + turn * (i + 1) / n
        k = 4 / 3 * math.tan((t1 - t0) / 4)
        p0 = (o[0] + r * math.cos(t0), o[1] + r * math.sin(t0))
        p3 = (o[0] + r * math.cos(t1), o[1] + r * math.sin(t1))
        p1 = (p0[0] - k * r * math.sin(t0), p0[1] + k * r * math.cos(t0))
        p2 = (p3[0] + k * r * math.sin(t1), p3[1] - k * r * math.cos(t1))
        d += "C" + " ".join(f"{fmt(a)} {fmt(b)}" for a, b in (p1, p2, p3))
    return d


def outline(vertices):
    """A closed shape with straight and circular edges. Each vertex is
    (point, via): the edge that leaves the point is an arc through via, or a
    straight line when via is None."""
    d = f"M{fmt(vertices[0][0][0])} {fmt(vertices[0][0][1])}"
    for i, (p, via) in enumerate(vertices):
        q = vertices[(i + 1) % len(vertices)][0]
        d += arc_through(p, via, q) if via else f"L{fmt(q[0])} {fmt(q[1])}"
    return d + "Z"


# ------------------------------------------------------------- reading paths

def parse_path(d):
    """A path string as a list of closed subpaths, each a list of cubic
    segments (p0, p1, p2, p3). Lines and quadratic curves become cubics."""
    tokens = re.findall(r"[MLQCZ]|-?\d+\.?\d*(?:e-?\d+)?", d)
    subpaths, current, pos, start, command, i = [], None, None, None, None, 0

    def point():
        nonlocal i
        p = (float(tokens[i]), float(tokens[i + 1]))
        i += 2
        return p

    def line(a, b):
        return (a, (a[0] + (b[0] - a[0]) / 3, a[1] + (b[1] - a[1]) / 3),
                (a[0] + 2 * (b[0] - a[0]) / 3, a[1] + 2 * (b[1] - a[1]) / 3), b)

    while i < len(tokens):
        if tokens[i] in "MLQCZ":
            command = tokens[i]
            i += 1
            if command == "Z":
                if pos != start:
                    current.append(line(pos, start))
                pos = start
                continue
        if command == "M":
            pos = start = point()
            current = []
            subpaths.append(current)
            command = "L"
        elif command == "L":
            q = point()
            current.append(line(pos, q))
            pos = q
        elif command == "Q":
            c, q = point(), point()
            c1 = (pos[0] + 2 / 3 * (c[0] - pos[0]), pos[1] + 2 / 3 * (c[1] - pos[1]))
            c2 = (q[0] + 2 / 3 * (c[0] - q[0]), q[1] + 2 / 3 * (c[1] - q[1]))
            current.append((pos, c1, c2, q))
            pos = q
        elif command == "C":
            c1, c2, q = point(), point(), point()
            current.append((pos, c1, c2, q))
            pos = q
    return subpaths


def _split(segment, t):
    p0, p1, p2, p3 = segment

    def mix(a, b):
        return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)

    a, b, c = mix(p0, p1), mix(p1, p2), mix(p2, p3)
    d, e = mix(a, b), mix(b, c)
    f = mix(d, e)
    return (p0, a, d, f), (f, e, c, p3)


def _pieces(segment, n):
    out, rest = [], segment
    for k in range(n, 1, -1):
        first, rest = _split(rest, 1 / k)
        out.append(first)
    return out + [rest]


def bounds(d):
    """The box around a path: (left, top, right, bottom)."""
    xs, ys = [], []
    for sub in parse_path(d):
        for segment in sub:
            for piece in _pieces(segment, 8):
                xs += [piece[0][0], piece[3][0]]
                ys += [piece[0][1], piece[3][1]]
    return (min(xs), min(ys), max(xs), max(ys))


def warp(d, f, n=4):
    """A path carried through the map f(x, y). Every segment is cut into n
    pieces; a piece's ends are mapped exactly and its handles through the
    map's local slope, so joins that were smooth stay smooth."""
    eps = 0.01

    def push(p, v):
        a = f(p[0] + eps * v[0], p[1] + eps * v[1])
        b = f(p[0] - eps * v[0], p[1] - eps * v[1])
        return ((a[0] - b[0]) / (2 * eps), (a[1] - b[1]) / (2 * eps))

    out = ""
    for sub in parse_path(d):
        first = True
        for segment in sub:
            for p0, p1, p2, p3 in _pieces(segment, n):
                q0, q3 = f(*p0), f(*p3)
                t0 = push(p0, (p1[0] - p0[0], p1[1] - p0[1]))
                t1 = push(p3, (p2[0] - p3[0], p2[1] - p3[1]))
                q1 = (q0[0] + t0[0], q0[1] + t0[1])
                q2 = (q3[0] + t1[0], q3[1] + t1[1])
                if first:
                    out += f"M{fmt(q0[0])} {fmt(q0[1])}"
                    first = False
                out += "C" + " ".join(f"{fmt(x)} {fmt(y)}" for x, y in (q1, q2, q3))
        out += "Z"
    return out


# ------------------------------------------------------------ path arithmetic

def _pathops_binary():
    source = TOOLS / "pathops.swift"
    binary = CACHE / "pathops"
    if not binary.exists() or binary.stat().st_mtime < source.stat().st_mtime:
        CACHE.mkdir(parents=True, exist_ok=True)
        subprocess.run(["swiftc", "-O", str(source), "-o", str(binary)], check=True)
    return binary


class Shapes:
    """Collects shapes and operations, then solves them in one run."""

    def __init__(self):
        self.ops = []

    def _add(self, op, **fields):
        name = f"s{len(self.ops)}"
        self.ops.append({"name": name, "op": op, **fields})
        return name

    def path(self, d):
        return self._add("path", d=d)

    def union(self, first, *rest):
        out = first
        for other in rest:
            out = self._add("union", a=out, b=other)
        return out

    def subtract(self, a, *others):
        out = a
        for other in others:
            out = self._add("subtract", a=out, b=other)
        return out

    def intersect(self, a, b):
        return self._add("intersect", a=a, b=b)

    def stroke(self, d, width, cap="round", join="round"):
        return self._add("stroke", d=d, width=width, cap=cap, join=join)

    def expand(self, src, r):
        return self._add("expand", src=src, r=r)

    def shrink(self, src, r):
        return self._add("shrink", src=src, r=r)

    def soften(self, src, r):
        """Round every outward corner to radius r."""
        return self.expand(self.shrink(src, r), r)

    def fillet(self, src, r):
        """Round every inward corner to radius r."""
        return self.shrink(self.expand(src, r), r)

    def transform(self, src, m):
        return self._add("transform", src=src, m=list(m))

    def solve(self, *names):
        recipe = json.dumps({"ops": self.ops, "out": list(names)})
        result = subprocess.run(
            [str(_pathops_binary())], input=recipe.encode(), capture_output=True
        )
        if result.returncode != 0:
            raise RuntimeError(result.stderr.decode())
        solved = json.loads(result.stdout)
        return [solved[n] for n in names]


# ---------------------------------------------------------------------- files

SVG_OPEN = (
    f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" '
    f'viewBox="0 0 {SIZE} {SIZE}">'
)


def paths_svg(items):
    """items: (d, fill) pairs, drawn in order."""
    return "".join(f'<path d="{d}" fill="{fill}"/>' for d, fill in items)


def write_layer(path, items):
    """One layer for Icon Composer: filled paths on a clear 1024 canvas."""
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(SVG_OPEN + "\n" + paths_svg(items).replace("/><", "/>\n<") + "\n</svg>\n")


def write_svg(path, body, defs=""):
    path.parent.mkdir(parents=True, exist_ok=True)
    head = SVG_OPEN + (f"\n<defs>{defs}</defs>" if defs else "")
    path.write_text(head + "\n" + body + "\n</svg>\n")


def linear_gradient(name, stops, x1=0, y1=0, x2=0, y2=SIZE):
    inner = "".join(
        f'<stop offset="{fmt(o)}" stop-color="{c}"'
        + (f' stop-opacity="{fmt(a[0])}"' if a else "") + "/>"
        for o, c, *a in stops
    )
    return (
        f'<linearGradient id="{name}" gradientUnits="userSpaceOnUse" '
        f'x1="{fmt(x1)}" y1="{fmt(y1)}" x2="{fmt(x2)}" y2="{fmt(y2)}">{inner}</linearGradient>'
    )


def glass_filter(name, lift=10, blur=14, shadow=0.26, shadow_color="#000", rim=0.55, shade=0.10):
    """An imitation of how Liquid Glass sets a layer off: a soft shadow below,
    a light rim on the upper left edge, a faint shade on the lower right."""
    return f"""<filter id="{name}" x="-20%" y="-20%" width="140%" height="140%" color-interpolation-filters="sRGB">
<feGaussianBlur in="SourceAlpha" stdDeviation="{fmt(blur)}" result="b"/>
<feOffset in="b" dy="{fmt(lift)}" result="bo"/>
<feFlood flood-color="{shadow_color}" flood-opacity="{fmt(shadow)}"/><feComposite in2="bo" operator="in" result="shadow"/>
<feOffset in="SourceAlpha" dx="2.5" dy="4" result="o1"/>
<feComposite in="SourceAlpha" in2="o1" operator="out" result="edge1"/>
<feGaussianBlur in="edge1" stdDeviation="1.2" result="edge1b"/>
<feFlood flood-color="#fff" flood-opacity="{fmt(rim)}"/><feComposite in2="edge1b" operator="in" result="rimraw"/>
<feComposite in="rimraw" in2="SourceAlpha" operator="in" result="rim"/>
<feOffset in="SourceAlpha" dx="-2.5" dy="-4" result="o2"/>
<feComposite in="SourceAlpha" in2="o2" operator="out" result="edge2"/>
<feGaussianBlur in="edge2" stdDeviation="2.5" result="edge2b"/>
<feFlood flood-color="#000" flood-opacity="{fmt(shade)}"/><feComposite in2="edge2b" operator="in" result="shaderaw"/>
<feComposite in="shaderaw" in2="SourceAlpha" operator="in" result="shade"/>
<feMerge><feMergeNode in="shadow"/><feMergeNode in="SourceGraphic"/><feMergeNode in="shade"/><feMergeNode in="rim"/></feMerge>
</filter>"""


def preview_svg(background, layers, defs="", edge=0.35):
    """The whole icon as intended: background and layers cut to the icon's
    outline, with a light rim along the edge as the system draws one.

    background and layers are SVG fragments; a layer that should look like
    glass carries its own filter attribute."""
    shape = icon_shape()
    all_defs = (
        defs
        + f'<clipPath id="icon"><path d="{shape}"/></clipPath>'
        + linear_gradient("edge", [(0, "#fff", edge), (0.5, "#fff", edge * 0.25), (1, "#fff", edge * 0.5)], 0, 0, SIZE, SIZE)
    )
    body = (
        '<g clip-path="url(#icon)">'
        + background
        + "".join(layers)
        + f'<path d="{shape}" fill="none" stroke="url(#edge)" stroke-width="5"/>'
        + "</g>"
    )
    return SVG_OPEN + f"\n<defs>{all_defs}</defs>\n" + body + "\n</svg>\n"


def render(svg_path, png_path, size=SIZE):
    """Render an SVG file to a PNG with a clear background."""
    profile = CACHE / "chrome-profile"
    CACHE.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            CHROME, "--headless=new", "--disable-gpu", f"--user-data-dir={profile}",
            "--hide-scrollbars", "--force-device-scale-factor=1",
            "--default-background-color=00000000", f"--window-size={size},{size}",
            f"--screenshot={png_path}", svg_path.resolve().as_uri(),
        ],
        check=True, capture_output=True,
    )


def render_preview(folder, name, svg):
    """Write folder/name.png from the text of a preview SVG."""
    CACHE.mkdir(parents=True, exist_ok=True)
    source = CACHE / f"{folder.name}-{name}.svg"
    source.write_text(svg)
    render(source, folder / f"{name}.png")


def sizes_sheet(preview_png, out_png):
    """The icon at the sizes it is shown in, in pixels, on a light and a dark
    ground. The first row is iPhone and iPad, where the icon fills the
    square. The second row is the Mac, where the system leaves a margin
    around the icon, so the icon is drawn smaller inside each square."""
    icon = Image.open(preview_png).convert("RGBA")
    phone = [180, 120, 87, 80, 60, 58, 40, 29]
    mac = [256, 128, 64, 32, 16]
    pad, label = 28, 18
    row1, row2 = max(phone), max(mac)
    width = max(sum(phone) + pad * (len(phone) + 1), sum(mac) + pad * (len(mac) + 1))
    half = pad * 3 + row1 + row2 + 2 * label
    sheet = Image.new("RGBA", (width, half * 2), (0, 0, 0, 255))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=12)
    grounds = [((236, 238, 243, 255), (90, 94, 104, 255)), ((28, 30, 36, 255), (150, 154, 164, 255))]
    for i, (ground, ink) in enumerate(grounds):
        top = i * half
        draw.rectangle([0, top, width, top + half], fill=ground)
        x = pad
        base = top + pad + row1
        for s in phone:
            sheet.alpha_composite(icon.resize((s, s), Image.LANCZOS), (x, base - s))
            draw.text((x, base + 4), str(s), fill=ink, font=font)
            x += s + pad
        x = pad
        base = top + pad * 2 + row1 + label + row2
        for s in mac:
            inner = max(1, round(s * 824 / 1024))
            off = (s - inner) // 2
            sheet.alpha_composite(icon.resize((inner, inner), Image.LANCZOS), (x + off, base - s + off))
            draw.text((x, base + 4), f"Mac {s}", fill=ink, font=font)
            x += s + pad
    sheet.convert("RGB").save(out_png)
