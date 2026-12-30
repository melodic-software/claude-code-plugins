import type { Part } from "../lib.js";
import {
  C_BODY,
  C_HEAD,
  CS,
  fall,
  GH,
  GW,
  GX,
  GY,
  HM,
  LV_GLASS,
  lg,
  type Paint,
  rg,
  US,
} from "./tv-paint.js";

const BLOOM_FILTER =
  '<filter id="tv-bf" x="-30%" y="-35%" width="160%" height="170%"><feGaussianBlur stdDeviation="6"/></filter>';

export function sharedDefs({ fur, k }: Paint): Part {
  const defs =
    `<filter id="tv-nf" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency="1.1" numOctaves="2" stitchTiles="stitch"/><feColorMatrix values="2 0 0 0 -.8 2 0 0 0 -.8 2.2 0 0 0 -.8 0 0 0 0 1"/></filter>` +
    `<pattern id="tv-g" width="128" height="128" patternUnits="userSpaceOnUse"><rect width="128" height="128" filter="url(#tv-nf)"/></pattern>` +
    `<filter id="tv-df" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".9" seed="7" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .85 0 0 0 0 .9 0 0 0 0 1 6 0 0 0 -4.1"/></filter>` +
    `<pattern id="tv-du" width="128" height="128" patternUnits="userSpaceOnUse"><rect width="128" height="128" filter="url(#tv-df)"/></pattern>` +
    `<pattern id="tv-gr" width="2.2" height="2.2" patternUnits="userSpaceOnUse"><circle cx="1.1" cy="1.1" r=".62" fill="#04050a"/></pattern>` +
    `<filter id="tv-sf" x="-20%" y="-60%" width="140%" height="220%"${CS}><feGaussianBlur stdDeviation="1.5"/></filter>` +
    `<filter id="tv-fz" x="-5%" y="-10%" width="110%" height="120%"${CS}><feGaussianBlur stdDeviation=".4"/></filter>` +
    `<filter id="tv-fm" x="-10%" y="-20%" width="120%" height="140%"${CS}><feGaussianBlur stdDeviation=".8"/></filter>` +
    `<filter id="tv-ft" filterUnits="userSpaceOnUse" x="1110" y="412" width="32" height="54"${CS}><feGaussianBlur stdDeviation=".4"/></filter>` +
    `<clipPath id="tv-cg"><rect x="${GX}" y="${GY}" width="${GW}" height="${GH}" rx="9"/></clipPath>` +
    `<clipPath id="tv-cc"><path d="${C_BODY}"/><path d="${C_HEAD}" transform="${HM}"/><ellipse cx="1253" cy="414" rx="18" ry="9"/></clipPath>` +
    rg("hl", [
      [0, "#e8eeff", 0.12],
      [1, "#e8eeff", 0],
    ]) +
    lg(
      "ds",
      [0, 0, 0, 1],
      [
        [0, "#000", 0.75],
        [1, "#000", 0],
      ],
    ) +
    lg(
      "dk",
      [0, 0, 1, 0],
      [
        [0, "#000", 0],
        [0.5, "#000", 0],
        [1, "#000", 0.3],
      ],
    ) +
    lg(
      "vh",
      [0, 0, 1, 0],
      [
        [0, "#000", 0.45],
        [0.25, "#000", 0],
        [0.8, "#000", 0],
        [1, "#000", 0.3],
      ],
    ) +
    rg("led", [
      [0, "#c8ffd8"],
      [0.25, "#5dff9a", 0.8],
      [0.6, "#2fbf6a", 0.18],
      [1, "#2fbf6a", 0],
    ]) +
    rg("ck", fall("#3dff8a", 0.09, 1.6)) +
    k(
      rg(
        "cf",
        [
          [0, "#16171d"],
          [0.45, "#111218"],
          [1, "#0a0b10"],
        ],
        ' gradientUnits="userSpaceOnUse" cx="1208" cy="484" r="122"',
      ) +
        lg(
          "sd",
          [0, 0, 1, 0],
          [
            [0, "#0a0b10"],
            [1, "#0f1015"],
          ],
        ) +
        lg(
          "tp",
          [0, 0, 1, 0],
          [
            [0, "#0c0d12"],
            [1, "#08090d"],
          ],
        ) +
        lg(
          "vf",
          [0, 0, 0, 1],
          [
            [0, "#0a0b11"],
            [0.2, "#101118"],
            [0.6, "#121319"],
            [1, "#0c0d12"],
          ],
        ) +
        lg(
          "cs",
          [0, 0, 1, 0],
          [
            [0, "#0f1016"],
            [1, "#0a0b10"],
          ],
        ) +
        lg(
          "cn",
          [0, 0, 1, 0],
          [
            [0, "#111217"],
            [0.12, "#0d0e13"],
            [1, "#08090d"],
          ],
        ) +
        lg(
          "lm",
          [0, 0, 1, 0],
          [
            [0, "#0e0d14"],
            [0.25, "#17151f"],
            [0.45, "#0b0a10"],
            [1, "#060609"],
          ],
        ),
      lg(
        "cf",
        [0, 421, 0, 571],
        [
          [0, "#3c3c42"],
          [0.12, "#323238"],
          [1, "#26262b"],
        ],
        US,
      ) +
        lg(
          "sd",
          [0, 0, 1, 0],
          [
            [0, "#34343a"],
            [1, "#3e3e44"],
          ],
        ) +
        lg(
          "tp",
          [0, 0, 1, 0],
          [
            [0, "#2e2e33"],
            [1, "#232327"],
          ],
        ) +
        lg(
          "vf",
          [0, 0, 0, 1],
          [
            [0, "#4a4b51"],
            [0.14, "#333439"],
            [0.6, "#2e2f34"],
            [1, "#232428"],
          ],
        ) +
        lg(
          "cs",
          [0, 0, 1, 0],
          [
            [0, "#303036"],
            [1, "#26262b"],
          ],
        ) +
        lg(
          "cn",
          [0, 0, 1, 0],
          [
            [0, "#3a3a40"],
            [0.12, "#2a2a2f"],
            [1, "#1d1d21"],
          ],
        ) +
        lg(
          "lm",
          [0, 0, 1, 0],
          [
            [0, "#2a2230"],
            [0.22, "#5e5068"],
            [0.4, "#2c2434"],
            [1, "#120e16"],
          ],
        ),
    ) +
    lg(
      "cw",
      [0, 365, 0, 424],
      fur(k(["#17181f", "#131419", "#0e0f13"], ["#dcd5c8", "#c4bdb0", "#968f84"]), 1),
      US,
    ) +
    lg(
      "tab",
      [0, 365, 0, 424],
      fur(k(["#0e0e12", "#0b0b0e", "#09090c"], ["#5e4a3a", "#433427", "#2a2018"]), 0.35),
      US,
    );
  return { defs };
}

export function poweredDefs({ ga, k, la, lc, on }: Paint): Part {
  let defs = "";
  if (on) {
    defs +=
      `<pattern id="tv-sl" width="8" height="1.6" patternUnits="userSpaceOnUse"><rect width="8" height=".7" fill="#000510" opacity=".32"/></pattern>` +
      `<filter id="tv-tf" x="-10%" y="-60%" width="120%" height="220%"><feGaussianBlur stdDeviation="1.3"/></filter>` +
      BLOOM_FILTER +
      `<filter id="tv-bw" x="-40%" y="-50%" width="180%" height="200%"><feGaussianBlur stdDeviation="12"/></filter>` +
      rg(
        "cl",
        [
          [0.45, lc, 0.2 * ga * k(1, 0.5)],
          [1, lc, 0],
        ],
        ' gradientUnits="userSpaceOnUse" cx="1208" cy="484" r="122"',
      ) +
      lg(
        "tb",
        [0, 0, 0, 1],
        [
          [0, "#c8d4ff", 0],
          [0.45, "#d8e0ff", 0.2],
          [0.55, "#d8e0ff", 0.22],
          [1, "#c8d4ff", 0],
        ],
      );
  }
  if (la) {
    defs +=
      rg("h", fall(lc, 0.27 * la, 2.2)) +
      rg("hw", fall(lc, 0.08 * la, 1.6)) +
      rg("hn", fall(lc, 0.3 * la, 1.6)) +
      rg("p", fall(lc, 0.2 * la, 2)) +
      lg(
        "el",
        [0, 0, 0, 1],
        [
          [0, lc, 0.3 * la],
          [1, lc, 0],
        ],
      ) +
      lg(
        "tl",
        [0, 0, 0, 1],
        [
          [0, lc, 0.25 * la],
          [1, lc, 0],
        ],
      );
  }
  return { defs };
}

export function screenDefs({ k, scr }: Paint): Part {
  let defs = "";
  if (scr === "blue") {
    defs +=
      rg(
        "gl",
        [
          [0, "#4264f4"],
          [0.35, "#3253ea"],
          [0.68, "#2238c2"],
          [0.88, "#16268c"],
          [1, "#0c1552"],
        ],
        ' cx=".5" cy=".46" r=".72"',
      ) +
      rg(
        "lip",
        [
          [0.62, "#2a3a9a"],
          [0.8, "#1a2566"],
          [1, "#0b0e22"],
        ],
        ' cx=".5" cy=".5" r=".72"',
      );
  } else if (scr === "tape") {
    defs +=
      rg(
        "lip",
        [
          [0.62, "#4c4250"],
          [0.8, "#2a2430"],
          [1, "#0d0c12"],
        ],
        ' cx=".5" cy=".5" r=".72"',
      ) +
      lg(
        "vs",
        [0, 425, 0, 505],
        [
          [0, "#24346a"],
          [0.42, "#5e5486"],
          [0.78, "#bb7f6c"],
          [1, "#dc9e62"],
        ],
        US,
      ) +
      lg(
        "vl",
        [0, 0, 0, 1],
        [
          [0, "#26331f"],
          [1, "#121a10"],
        ],
      ) +
      rg("sun", fall("#ffc27a", 0.5, 1.5)) +
      `<filter id="tv-vb" x="-10%" y="-20%" width="120%" height="140%"><feGaussianBlur stdDeviation=".9"/></filter>`;
  } else if (scr === "game") {
    defs +=
      rg(
        "lip",
        [
          [0.62, "#1e2450"],
          [0.8, "#141834"],
          [1, "#0a0b16"],
        ],
        ' cx=".5" cy=".5" r=".72"',
      ) +
      rg(
        "gb",
        [
          [0, "#141a3a"],
          [0.6, "#0a0d1e"],
          [1, "#05060c"],
        ],
        ' cx=".5" cy=".45" r=".75"',
      ) +
      rg("g1", fall("#2ab8c4", 0.4, 1.6)) +
      rg("g2", fall("#8a5cff", 0.36, 1.6));
  } else {
    defs +=
      rg(
        "lip",
        k(
          [
            [0.62, "#1a1d1b"],
            [0.8, "#121413"],
            [1, "#09090a"],
          ],
          [
            [0.62, "#3a3d3a"],
            [0.8, "#2a2c2a"],
            [1, "#18191a"],
          ],
        ),
        ' cx=".5" cy=".5" r=".72"',
      ) +
      rg(
        "gl",
        k(
          [
            [0, "#141715"],
            [0.6, "#0f1110"],
            [1, "#090a0a"],
          ],
          [
            [0, "#3c423e"],
            [0.55, "#2c312d"],
            [1, "#161917"],
          ],
        ),
        ' cx=".42" cy=".38" r=".8"',
      ) +
      rg("sb", [
        [0, "#ff8a70"],
        [0.3, "#ff3a28", 0.6],
        [1, "#ff3a28", 0],
      ]);
  }
  return { defs };
}

export function lavaDefs({ L, PC, k, on, pa, state }: Paint): Part {
  let defs = "";
  if (state.lava) {
    defs +=
      `<clipPath id="tv-lv"><path d="${LV_GLASS}"/></clipPath>` +
      lg(
        "lq",
        [0, 0, 0, 1],
        [
          [0, "#3a1468"],
          [0.6, "#6a28b8"],
          [1, "#a24ef0"],
        ],
      ) +
      rg(
        "wx",
        [
          [0, "#f2c4ff"],
          [0.6, "#d070ff"],
          [1, "#a048e8", 0.85],
        ],
        ' cx=".4" cy=".35" r=".8"',
      ) +
      rg(
        "pt",
        fall(PC, 0.3 * pa, 1.5),
        ' gradientUnits="userSpaceOnUse" cx="1376" cy="604" r="50"',
      ) +
      lg(
        "pb",
        [0, 0, 0, 1],
        [
          [0, PC, 0.26 * pa],
          [0.14, PC, 0.05 * pa],
          [0.32, PC, 0],
        ],
      ) +
      rg("pw", fall("#9440f0", 0.26 * pa, 1.7)) +
      rg("lavaglow", fall("#b468ff", 0.2 * pa, 1.4));
    if (!on) defs += BLOOM_FILTER;
  } else {
    defs += lg(
      "lq",
      [0, 0, 0, 1],
      k(
        [
          [0, "#0c0a12"],
          [1, "#100c17"],
        ],
        [
          [0, "#2e1a44"],
          [1, "#3e2258"],
        ],
      ),
    );
  }
  if (L)
    defs += `<filter id="tv-wf" x="-30%" y="-20%" width="160%" height="140%"><feGaussianBlur stdDeviation="6"/></filter>`;
  defs += `<filter id="tv-tg" x="-10%" y="-60%" width="120%" height="220%"><feGaussianBlur stdDeviation="1.2"/></filter>`;
  return { defs };
}
