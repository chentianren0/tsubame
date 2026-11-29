# Icon designs

Three designs for the app's icon, for the owner to choose from. None of them is in the app yet.

![The three designs, in their default and their dark appearance](overview.png)

| | Design | Idea |
|---|---|---|
| 1 | [Glass swallow](1-glass-swallow/) | One swallow in blue glass, in the style of Apple's own icons. |
| 2 | [Crest](2-crest/) | Two swallows circling in a ring, as a Japanese family crest: one goes out, one comes back. |
| 3 | [On the line](3-on-the-line/) | A swallow sitting on telephone wires in front of a low sun, as a flat geometric illustration. |

## What each folder holds

- `preview.png`: the whole icon as intended, 1024 pixels. The icon's outline and the glass are imitated in it. Icon Composer and the system draw the real ones, so the finished icon will differ a little.
- `preview-dark.png`: a suggestion for the dark appearance.
- `preview-sizes.png`: the default preview at the sizes an icon is shown in, in pixels.
- `layers/`: the artwork for Icon Composer. Each folder is a group and each SVG file a layer. Every file is a 1024 × 1024 canvas with filled paths in one colour, and has no background, no outline mask, no shadow and no blur, as Apple asks for.
- `artwork.svg`: the whole artwork flat in one file, with its background, for reference.
- `README.md`: the idea, and what to set in Icon Composer.

## Building a design in Icon Composer

1. Make a new file and drag the folders inside `layers/` into the sidebar. A folder becomes a group and its files become layers.
2. Check the order. The numbers in the names count from back to front. Icon Composer sorts by name and draws from the bottom of the sidebar to the top, so the highest number belongs at the top. Drag a group or layer if it is not where it should be.
3. Select the icon's name in the sidebar and set the background that the design's README gives. The background is set here and is not a layer.
4. Set the fills and opacities that the README gives, for the default and for the dark appearance.
5. Look at the Mono appearance and at the small sizes before saving.

## Changing a design

The files are generated. `python3 tools/glass_swallow.py`, `tools/crest.py` and `tools/on_the_line.py` each rewrite one design's layers, flat artwork and previews, and `tools/overview.py` rewrites the picture above. They need macOS with the Swift compiler, Google Chrome and Pillow.
