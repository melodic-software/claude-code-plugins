import type { Event } from "./observer-machine.js";

// @ts-expect-error about is required, so every auto_sent row names the finding it delivered
export const deliveredWithoutAbout: Event = {
  kind: "delivered",
  cardId: 1,
  delivery: "append",
  chars: 10,
};
