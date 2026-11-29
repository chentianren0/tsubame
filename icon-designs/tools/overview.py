"""One picture of the three designs, default above and dark below, for the
README. Run it after the three design files."""

from iconkit import *

DESIGNS = ["1-glass-swallow", "2-crest", "3-on-the-line"]
ICON, GAP = 480, 40


def main():
    width = len(DESIGNS) * ICON + (len(DESIGNS) + 1) * GAP
    sheet = Image.new("RGBA", (width, 2 * (ICON + 2 * GAP)), (0, 0, 0, 255))
    draw = ImageDraw.Draw(sheet)
    rows = [("preview.png", (236, 238, 243, 255)), ("preview-dark.png", (28, 30, 36, 255))]
    for row, (name, ground) in enumerate(rows):
        top = row * (ICON + 2 * GAP)
        draw.rectangle([0, top, width, top + ICON + 2 * GAP], fill=ground)
        for i, design in enumerate(DESIGNS):
            icon = Image.open(ROOT / design / name).convert("RGBA").resize((ICON, ICON), Image.LANCZOS)
            sheet.alpha_composite(icon, (GAP + i * (ICON + GAP), top + GAP))
    sheet.convert("RGB").save(ROOT / "overview.png")


if __name__ == "__main__":
    main()
