import { ToolInputError } from './refusals.mjs';

/**
 * @typedef {{ roots: readonly string[] } | { unresolved: number, count: number }} Fence
 *   An environment's allowedProjectRoots as they resolved when its config was loaded, or how many of them did not.
 * @typedef {(root: string) => string | undefined} ResolveRoot A root's real path; undefined when it is relative or does not resolve.
 * @typedef {(roots: readonly string[]) => { allowed: boolean, projectDir: string }} ProjectInside
 *   Whether the session's project directory, resolved on each call, lies inside one of the resolved roots.
 */

/**
 * The fence of every environment the config lists, its roots resolved once: the environment's own
 * list, else the top-level one; an environment with neither is left out, so it is not fenced.
 *
 * @param {object} config A parsed config.
 * @param {ResolveRoot} [resolve] Without it, every root is unresolved.
 * @returns {ReadonlyMap<string, Fence>}
 */
export function resolveFences(config, resolve) {
  const fences = new Map();
  for (const [name, entry] of Object.entries(config.environments)) {
    const listed = entry.allowedProjectRoots ?? config.allowedProjectRoots;
    if (listed === undefined) continue;
    const roots = listed.map((root) => resolve?.(root));
    const unresolved = roots.filter((root) => root === undefined).length;
    fences.set(name, Object.freeze(unresolved === 0 ? { roots: Object.freeze(roots) } : { unresolved, count: roots.length }));
  }
  return fences;
}

/**
 * Why the session's project directory may not reach the environment, or undefined when it may. A
 * fence with a root that did not resolve refuses every call. It names the project directory and
 * how many roots there are, never the roots.
 *
 * @param {string} environment
 * @param {Fence | undefined} fence
 * @param {ProjectInside} [inside] Without it, a fenced environment refuses.
 */
export function fenceRefusal(environment, fence, inside) {
  if (fence === undefined) return undefined;
  const refuse = (why) => new ToolInputError(`${why}, so nothing was sent`, { code: 'project-not-allowed', environment });
  if (fence.roots === undefined) {
    return refuse(`${fence.unresolved} of the ${fence.count} allowedProjectRoots environment ${environment} lists did not resolve when the config was loaded, so it refuses every call until a config change applies or the server restarts`);
  }
  const verdict = inside?.(fence.roots);
  if (verdict?.allowed === true) return undefined;
  const where = verdict?.projectDir === undefined ? 'the project directory' : `the project directory ${verdict.projectDir}`;
  return refuse(`${where} is not inside any of the ${fence.roots.length} allowedProjectRoots environment ${environment} lists`);
}

/** The first refusal any environment's fence gives the project, or undefined. */
export function anyFenceRefusal(fences, inside) {
  for (const [environment, fence] of fences) {
    const refusal = fenceRefusal(environment, fence, inside);
    if (refusal !== undefined) return refusal;
  }
  return undefined;
}
