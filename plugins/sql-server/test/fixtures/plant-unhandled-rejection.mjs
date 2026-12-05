if (process.env.PLANT_FAULT === '1') {
  setTimeout(() => {
    Promise.reject(new Error('a planted fault with text the log must not repeat'));
  }, 200);
}
