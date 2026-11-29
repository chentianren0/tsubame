# 1 · Glass swallow

<img src="preview.png" width="240" alt="Default appearance"> <img src="preview-dark.png" width="240" alt="Dark appearance">

**The idea.** One swallow, seen from above as it banks upward, in blue glass on a pale sky. This is the design in the style of Apple's own icons: the app's name as a single bold shape in one colour on a quiet gradient. The far wing is see-through and lies behind the body, which is where the glass gets its depth. In the dark appearance the same bird sits on black, as the envelope of Mail does.

**In Icon Composer.** Two groups with one layer each, the far wing behind.

| | Default | Dark |
|---|---|---|
| Background | Gradient, `#FFFFFF` at the top to `#DCE9F8` at the bottom | Gradient, `#262628` to `#111113` |
| `2-swallow` | Fill: gradient, `#35A9FF` at the top to `#0A52DC` at the bottom | `#4DB4FF` to `#0B62F0` |
| `1-far-wing` | The same gradient, and the group's opacity at 50 % | The same |

- The layer files carry one flat blue, `#1B7BF0`. The gradient is put on in Icon Composer, which is where Apple wants it.
- The far wing is its own group so that it gets its own glass and its own opacity.
- Mono needs nothing: the bird is one colour.
