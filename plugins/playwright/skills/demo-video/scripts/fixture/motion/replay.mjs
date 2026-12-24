export default async (demo) => {
  await demo.goto(new URL("index.html", import.meta.url).href, { clock: true });

  await demo.animate("slide", { target: "#slide button", ms: 400, block: "#slide" });
  await demo.settle("slide");
  await demo.wait(500);

  await demo.hover("hint", "#hint button", { block: "#hint", hold: 2 });
};
