/** @type {import('../../kernel/ports/ports.mjs').Driver} */
export const tediousDriver = Object.freeze({
  async load() {
    try {
      const module = await import('tedious');
      return module.default ?? module;
    } catch (error) {
      throw new Error(`cannot load the tedious driver; install the plugin's dependencies: ${error.message}`);
    }
  },
});
