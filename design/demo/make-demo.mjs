// Makes design/demo/demo.gif, the animation at the top of the README, from demo.html.
//
// Needs Node, Playwright with Chromium (npm install playwright && npx playwright install chromium)
// and ffmpeg (brew install ffmpeg). Run it from the repo's folder:
//
//     node design/demo/make-demo.mjs

import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const { chromium } = createRequire(import.meta.url)("playwright");

const FPS = 20;
const pageURL = new URL("demo.html", import.meta.url).href;
const output = fileURLToPath(new URL("demo.gif", import.meta.url));
const frames = mkdtempSync(join(tmpdir(), "verbly-demo-"));

const browser = await chromium.launch();
try {
  const page = await browser.newPage({ viewport: { width: 800, height: 450 }, deviceScaleFactor: 1.5 });
  await page.goto(pageURL);
  const count = Math.round(await page.evaluate(() => window.duration) * FPS);
  for (let i = 0; i < count; i++) {
    await page.evaluate(t => window.render(t), i / FPS);
    await page.screenshot({ path: join(frames, `${String(i).padStart(4, "0")}.png`) });
  }
  // One palette for the whole animation, and only the changed part of each frame is stored.
  execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-framerate", String(FPS), "-i", join(frames, "%04d.png"),
    "-vf", "split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle",
    output]);
  console.log(`${output}: ${count} frames, ${(count / FPS).toFixed(1)} s`);
} finally {
  await browser.close();
  rmSync(frames, { recursive: true, force: true });
}
