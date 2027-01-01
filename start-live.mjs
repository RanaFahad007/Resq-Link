/**
 * Runs ResQLink on a server for real users, with the real Firebase database.
 * The settings come from backend/.env or the host's environment variables.
 * If a part stops, this stops too, so that the host restarts everything.
 *
 *   npm run build   once, and after every update
 *   npm start
 */
import { spawn } from "node:child_process";
import { existsSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const source = join(fileURLToPath(new URL(".", import.meta.url)), "ResQLink-Showcase-Source");
const backend = join(source, "backend");
const web = join(source, "admin-web");
if (!existsSync(join(web, ".next", "BUILD_ID"))) { console.error("Run `npm run build` first."); process.exit(1); }

const children = [];
function stop(code) {
  for (const child of children) child.kill();
  process.exit(code);
}
function start(name, cwd, args, env = {}) {
  const child = spawn(process.execPath, args, { cwd, stdio: "inherit", env: { ...process.env, NODE_ENV: "production", ...env } });
  child.on("exit", (code) => { console.error(`${name} stopped (code ${code}).`); stop(1); });
  children.push(child);
}
process.on("SIGINT", () => stop(0));
process.on("SIGTERM", () => stop(0));

start("The server", backend, ["--import", "tsx", "src/index.ts"], { PORTAL_URL: "http://127.0.0.1:3000" });
start("The portals", web, [join("node_modules", "next", "dist", "bin", "next"), "start", "-p", "3000", "-H", "127.0.0.1"]);
