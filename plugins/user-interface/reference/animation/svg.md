# Animated SVG

How to author an SVG whose parts move, so the animation works on any size. The project's own icon set
and illustration rules win over this file. Drawing an icon that stands still is
[`../types/web/icons.md`](../types/web/icons.md). The CSS is in `/user-interface:write-css`: the recipe
`rotate-or-scale-an-svg-part-about-its-own-center` for a part that turns or grows, and
`line-that-draws-itself` for a stroke. Whether two shapes can morph is `behaviors.md` `path-morph`.

Contents: `one-fixed-viewbox`, `close-the-path`, `shapes-that-vanish`, `pan-and-zoom`, `read-a-path`.

## One fixed viewBox: `one-fixed-viewbox`

- Draw the whole animation under one fixed `viewBox`, and write every moving value (a distance, a
  pivot, a radius) in its units. The drawing then scales to any box and the motion scales with it.
- The default `preserveAspectRatio`, `xMidYMid meet`, keeps the whole `viewBox` visible and leaves
  empty space when the box has a different ratio. Give the box the drawing's ratio to avoid the gap.
- A stroke scales with the drawing too, unless the shape sets `vector-effect: non-scaling-stroke`. How
  thick a scaled icon's stroke should be is [icons, section
  2](../types/web/icons.md#2-iconography).

- **Pointer**: MDN, `preserveAspectRatio`,
  <https://developer.mozilla.org/en-US/docs/Web/SVG/Reference/Attribute/preserveAspectRatio>, and
  `vector-effect`,
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/vector-effect>.

## Close the path: `close-the-path`

End a closed outline with `Z`; `z` is the same command. `Z` joins the last segment to the first with
the path's `stroke-linejoin`. A path that only returns to its start point has two loose ends, each
finished with `stroke-linecap`, so the corner shows a notch. The two look the same only when the cap
and the join do, as with round caps and round joins.

## Shapes that vanish: `shapes-that-vanish`

- A shape with zero width, height or radius is not drawn and catches no pointer. An animation that
  starts from zero therefore has no hit area at its first frame.
- A line or path of zero length is not drawn either, unless its caps are round or square: those paint
  a dot or a square.
- Invisible is not gone. A shape at `opacity: 0`, or with `fill: transparent`, still catches the
  pointer. `fill: none` stops the inside of the shape from catching it. To take a shape out of
  pointing altogether, set `pointer-events: none`.

## Pan and zoom: `pan-and-zoom`

Animating the `viewBox` moves the camera instead of the drawing: the first two numbers pan, and the
last two zoom, where a smaller width and height brings the drawing closer. `viewBox` is an attribute,
not a CSS property, so a stylesheet cannot animate it.

## Read a path: `read-a-path`

- What each path command does: **Pointer**: MDN, "Paths",
  <https://developer.mozilla.org/en-US/docs/Web/SVG/Tutorials/SVG_from_scratch/Paths>.
- Sketch a path in absolute commands, then adjust and move it with relative ones. Relative
  coordinates are measured from the current point, so a path that is relative after its first `M`
  moves as a whole when only that `M` changes.
