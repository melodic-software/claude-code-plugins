import { readdirSync, statSync } from "node:fs";
import { join } from "node:path";

export function filesUnder(target) {
  if (!statSync(target).isDirectory()) return [target];
  return readdirSync(target).flatMap((entry) => filesUnder(join(target, entry)));
}
