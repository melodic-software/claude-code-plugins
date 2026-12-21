import { ToolInputError } from './refusals.mjs';

/**
 * @typedef {{ roots: readonly string[], unresolved: readonly number[], count: number }} Fence
 *   An environment's allowedProjectRoots as they resolved when its config was loaded: the paths a call compares
 *   against, the 1-based positions of the roots that did not resolve (compared by their text), and how many it lists.
 * @typedef {(root: string) => { path: string, real: boolean } | undefined} ResolveRoot A root's real path, else its
 *   normalized text (real: false); undefined when it is relative, which leaves it out.
 * @typedef {(roots: readonly string[]) => { allowed: boolean, projectDir: string }} ProjectInside
 *   Whether the session's project directory, resolved on each call, lies inside one of the roots.
 */

/**
 * The fence of every environment the config lists, its roots resolved once: the environment's own
 * list, else the top-level one; an environment with neither is left out, so it is not fenced.
 *
 * @param {object} config A parsed config.
 * @param {ResolveRoot} [resolve] Without it, every root is left out, so every fenced environment refuses.
 * @returns {ReadonlyMap<string, Fence>}
 */
export function resolveFences(config, resolve) {
  const fences = new Map();
  for (const [name, entry] of Object.entries(config.environments)) {
    const listed = entry.allowedProjectRoots ?? config.allowedProjectRoots;
    if (listed === undefined) continue;
    const resolved = listed.map((root) => resolve?.(root));
    fences.set(
      name,
      Object.freeze({
        roots: Object.freeze(resolved.filter((root) => root !== undefined).map((root) => root.path)),
        unresolved: Object.freeze(resolved.flatMap((root, index) => (Object.is(root?.real, false) ? [index + 1] : []))),
        count: listed.length,
      }),
    );
  }
  return fences;
}

/**
 * Why the session's project directory may not reach the environment, or undefined when it may. A
 * fence with no root left to compare refuses every call. It names the project directory and how
 * many roots there are, never the roots.
 *
 * @param {string} environment
 * @param {Fence | undefined} fence
 * @param {ProjectInside} [inside] Without it, a fenced environment refuses.
 */
export function fenceRefusal(environment, fence, inside) {
  if (fence === undefined) return undefined;
  const refuse = (why) => new ToolInputError(`${why}, so nothing was sent`, { code: 'project-not-allowed', environment });
  if (fence.roots.length === 0) {
    return refuse(`none of the ${fence.count} allowedProjectRoots environment ${environment} lists can be compared on this machine, so it refuses every call`);
  }
  const verdict = inside?.(fence.roots);
  if (Object.is(verdict?.allowed, true)) return undefined;
  const where = verdict?.projectDir === undefined ? 'the project directory' : `the project directory ${verdict.projectDir}`;
  return refuse(`${where} is not inside any of the ${fence.count} allowedProjectRoots environment ${environment} lists`);
}

/** The first refusal any environment's fence gives the project, or undefined. */
export function anyFenceRefusal(fences, inside) {
  for (const [environment, fence] of fences) {
    const refusal = fenceRefusal(environment, fence, inside);
    if (refusal !== undefined) return refusal;
  }
  return undefined;
}
