# 3 · On the line

<img src="preview.png" width="240" alt="Default appearance"> <img src="preview-dark.png" width="240" alt="Dark appearance">

**The idea.** A swallow sitting on telephone wires in front of a low sun. The line is the connection, and the bird on it gives the app its name. It is built from flat geometric shapes, in the manner of mid-century nature illustration. In the dark appearance the evening turns to night and the sun to the moon.

**In Icon Composer.** Four groups, from back to front: the sun, the tail and folded wing, the wires, the rest of the swallow.

| | Default | Dark |
|---|---|---|
| Background | Gradient, `#F9B85E` at the top to `#EE7A3C` at the bottom | Gradient, `#2A3A78` to `#141C44` |
| `1-sun` | `#FFE6A3` | `#F3E6B4` |
| `2-tail-and-wing`, `3-wires`, `4-swallow/3-navy` | `#1C2A4F` | `#090E22` |
| `4-swallow/1-cream` | `#FBF2DF` | `#F4ECDA` |
| `4-swallow/2-rust` | `#C9482B` | The same |

- The order is what seats the bird: the wires lie in front of the tail and wing and behind the body. The feet are in the navy layer of the last group, on top of the wire.
- Every file has one colour, so each can be given another colour for an appearance.
- In Mono the three colours become greys. Check there that the belly stays clearly lighter than the wing and the head.
- The wires are 14 to 18 pixels wide on the 1024 canvas. At 40 pixels and below they fade, and the bird and the sun carry the icon.
