// Bundles the task pane and copies static files to dist/.
//   node scripts/build.mjs          one-off build
//   node scripts/build.mjs --watch  rebuild on change
import { cp, mkdir, rm } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import * as esbuild from "esbuild";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const dist = join(root, "dist");
const watch = process.argv.includes("--watch");

async function copyStatic() {
  await mkdir(dist, { recursive: true });
  await cp(join(root, "src/taskpane/taskpane.html"), join(dist, "taskpane.html"));
  await cp(join(root, "src/taskpane/taskpane.css"), join(dist, "taskpane.css"));
  await cp(join(root, "src/commands/commands.html"), join(dist, "commands.html"));
  await cp(join(root, "assets"), join(dist, "assets"), { recursive: true });
}

const options = {
  entryPoints: [join(root, "src/taskpane/taskpane.ts")],
  outfile: join(dist, "taskpane.js"),
  bundle: true,
  format: "iife",
  // Classic Outlook on Windows may still use an older WebView; ES2020 is supported by WebView2 and WKWebView.
  target: ["es2020"],
  sourcemap: true,
  logLevel: "info",
  plugins: [{ name: "static", setup: (build) => build.onEnd(copyStatic) }],
};

if (!watch) await rm(dist, { recursive: true, force: true });

if (watch) {
  const ctx = await esbuild.context(options);
  await ctx.watch();
} else {
  await esbuild.build(options);
}
