import { importFromRepo } from "./repo-root.mjs";

export const { tempDir } = await importFromRepo("lib/test-tmp.mjs");
