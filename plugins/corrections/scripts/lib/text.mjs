export const UNSAFE = /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/gu;

export const show = (value) =>
  JSON.stringify(value).replace(UNSAFE, (c) =>
    c
      .split("")
      .map((unit) => `\\u${unit.charCodeAt(0).toString(16).padStart(4, "0")}`)
      .join(""),
  );

export const plural = (n, word) => `${n} ${word}${n === 1 ? "" : "s"}`;
