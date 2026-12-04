const FAMILY = "pr-unblock";

export const laneFamily = (lane) => (String(lane).startsWith(`${FAMILY}-`) ? FAMILY : lane);
