export const bowSide = (from, to) =>
  (Math.floor(from.x) + Math.floor(from.y) + Math.floor(to.x) + Math.floor(to.y)) % 2 === 0 ? 1 : -1;

export function cursorPoint(from, to, bow, u) {
  u = Math.min(Math.max(u, 0), 1);
  const e = u < 0.5 ? 4 * u * u * u : 1 - ((-2 * u + 2) * (-2 * u + 2) * (-2 * u + 2)) / 2;
  const s = 1 - e;
  const dx = to.x - from.x, dy = to.y - from.y;
  const [b0, b1] = bow ?? [0, 0];
  const p1 = { x: from.x + dx / 3 - b0 * dy, y: from.y + dy / 3 + b0 * dx };
  const p2 = { x: from.x + (2 * dx) / 3 - b1 * dy, y: from.y + (2 * dy) / 3 + b1 * dx };
  const at = (k) => s * s * s * from[k] + 3 * s * s * e * p1[k] + 3 * s * e * e * p2[k] + e * e * e * to[k];
  return { x: at('x'), y: at('y') };
}

/** The signed bow for a move on a `width` x `height` page: bowSide's, the other side when that path leaves the
 *  page, and a straight line when both do. */
export function bowInside(from, to, [start, end], width, height) {
  const side = bowSide(from, to);
  for (const k of [side, -side]) {
    const bow = [k * start, k * end];
    const inside = Array.from({ length: 31 }, (_, i) => cursorPoint(from, to, bow, (i + 1) / 32))
      .every((p) => p.x >= 0 && p.x < width && p.y >= 0 && p.y < height);
    if (inside) return bow;
  }
  return [0, 0];
}
