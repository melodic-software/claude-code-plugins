import { isMainModule } from "@melodic-software/video-digestion/shared/main-module";
import { writeStderr } from "@melodic-software/video-digestion/shared/terminal";

/**
 * @param {string} moduleUrl
 * @param {(argv: string[]) => Promise<number>} cli
 * @returns {void}
 */
export function runMain(moduleUrl, cli) {
  if (!isMainModule(moduleUrl)) return;
  cli(process.argv)
    .then((code) => {
      process.exitCode = code;
    })
    .catch((error) => {
      writeStderr(error instanceof Error ? error.message : String(error));
      process.exitCode = 1;
    });
}
