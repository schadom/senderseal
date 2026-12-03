// Serves dist/ on https://localhost:3000 with the Office dev certificate
// (run `npm run certs` once to create and trust it).
//   node scripts/serve.mjs          serve only
//   node scripts/serve.mjs --watch  also rebuild on change
import { spawn } from "node:child_process";
import { createReadStream } from "node:fs";
import { stat } from "node:fs/promises";
import { createServer } from "node:https";
import { dirname, extname, join, normalize, sep } from "node:path";
import { fileURLToPath } from "node:url";
import devCerts from "office-addin-dev-certs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const dist = join(root, "dist");
const port = Number(process.env.PORT ?? 3000);

const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".map": "application/json",
  ".png": "image/png",
  ".xml": "application/xml",
};

if (process.argv.includes("--watch")) {
  spawn(process.execPath, [join(root, "scripts/build.mjs"), "--watch"], { stdio: "inherit" });
}

const tls = await devCerts.getHttpsServerOptions();

createServer(tls, async (req, res) => {
  const path = decodeURIComponent(new URL(req.url ?? "/", "https://localhost").pathname);
  const file = normalize(join(dist, path === "/" ? "taskpane.html" : path));
  if (!file.startsWith(dist + sep)) {
    res.writeHead(403).end();
    return;
  }
  try {
    if (!(await stat(file)).isFile()) throw new Error("not a file");
    res.writeHead(200, {
      "Content-Type": types[extname(file)] ?? "application/octet-stream",
      "Cache-Control": "no-store",
    });
    createReadStream(file).pipe(res);
  } catch {
    res.writeHead(404).end("Not found");
  }
}).listen(port, () => console.log(`SenderSeal add-in served at https://localhost:${port}/`));
