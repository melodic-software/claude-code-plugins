/** Orders strings by code unit, as sort() without a function does. */
export const byText = (a, b) => (a < b ? -1 : a > b ? 1 : 0);
