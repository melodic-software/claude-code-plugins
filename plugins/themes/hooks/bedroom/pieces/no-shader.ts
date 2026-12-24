import type { Piece } from "../core/piece.js";

export const piece: Piece = {
  name: "no-shader",
  room: (ctx) => {
    const { sun, weather } = ctx.fields();
    return { sun, weather };
  },
};
