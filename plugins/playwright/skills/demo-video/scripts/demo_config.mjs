import fs from 'node:fs';

const DEFAULTS = new URL('./defaults.json', import.meta.url);

/** defaults.json with the keys of an override file (same shape) replacing the defaults, refusing unknown ones. */
export function loadConfig(override) {
  const cfg = JSON.parse(fs.readFileSync(DEFAULTS, 'utf8'));
  for (const [section, values] of Object.entries(override ? JSON.parse(fs.readFileSync(override, 'utf8')) : {})) {
    if (!Object.hasOwn(cfg, section)) throw new Error(`config: unknown section '${section}' in ${override}`);
    const unknown = Object.keys(values).filter((k) => !Object.hasOwn(cfg[section], k)).sort();
    if (unknown.length) throw new Error(`config: unknown keys ${unknown.join(', ')} in section '${section}' of ${override}`);
    Object.assign(cfg[section], values);
  }
  const { fps } = cfg.output;
  if (!Number.isInteger(fps) || fps < 1 || fps > 240) throw new Error(`config: output.fps must be a whole number from 1 to 240, got ${fps}`);
  return cfg;
}

/** The slow-down factor for page animations: DEMO_ANIMATION_SLOW, else capture.animation_slow. */
export function animationSlow(cfg, env = process.env) {
  const f = Number(env.DEMO_ANIMATION_SLOW || cfg.capture.animation_slow);
  if (!Number.isFinite(f) || f < 1 || f > 1e6)
    throw new Error(`DEMO_ANIMATION_SLOW (or capture.animation_slow) must be a number from 1 to 1000000, got ${env.DEMO_ANIMATION_SLOW || cfg.capture.animation_slow}`);
  return f;
}
