// Loaded with node --import and PLANT_FAULT=1: rejects a promise no code handles, once the server is up.
// The test runner also loads every file under test/; without the variable it plants nothing.
if (process.env.PLANT_FAULT === '1') {
  setTimeout(() => {
    Promise.reject(new Error('a planted fault with text the log must not repeat'));
  }, 200);
}
