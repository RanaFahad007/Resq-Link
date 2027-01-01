/**
 * Runs all of ResQLink on this computer and stops it again with Ctrl+C: the
 * local database, the API, the web portals and the browser version of the app.
 *
 *   node start-demo.mjs            continues with the accounts and orders of the last run
 *   node start-demo.mjs --fresh    forgets them and starts again with sample data
 *   node start-demo.mjs --rebuild  also rebuilds the pages after a code change
 */
import { execFileSync, spawn, spawnSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { connect } from "node:net";
import { networkInterfaces } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const source = join(fileURLToPath(new URL(".", import.meta.url)), "ResQLink-Showcase-Source");
const backend = join(source, "backend");
const web = join(source, "admin-web");
const saved = join(backend, ".local-data");
const windows = process.platform === "win32";
const children = [];
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
const say = (text) => console.log(`\n> ${text}`);

let stopping = false;
async function stop(code = 0) {
  if (stopping) return;
  stopping = true;
  if (ready) { console.log("\nSaving and stopping..."); await save(); }
  for (const child of children) {
    if (child.exitCode !== null) continue;
    if (windows) spawnSync("taskkill", ["/pid", String(child.pid), "/T", "/F"], { stdio: "ignore" });
    else process.kill(-child.pid, "SIGTERM");
  }
  process.exit(code);
}
process.on("SIGINT", () => stop());
process.on("SIGTERM", () => stop());
process.on("SIGHUP", () => stop()); // the window was closed
const fail = (text) => { if (!stopping) console.error(`\n${text}`); void stop(1); };

/** Writes the local database to disk, replacing the last copy only once the new one is complete. */
let ready = false;
async function save() {
  try {
    mkdirSync(saved, { recursive: true });
    const answer = await fetch("http://127.0.0.1:4400/_admin/export", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ path: saved, initiatedBy: "start-demo" }), signal: AbortSignal.timeout(20_000) });
    if (!answer.ok) throw new Error(await answer.text());
  } catch (error) {
    console.error(`The latest changes could not be saved: ${error.message}`);
  }
}

const works = (command) => spawnSync(command, { shell: true, stdio: "ignore" }).status === 0;
const open = (port) => new Promise((done) => {
  const socket = connect(port, "127.0.0.1").on("connect", () => { socket.destroy(); done(true); }).on("error", () => done(false));
});

function run(command, cwd) {
  if (spawnSync(command, { cwd, shell: true, stdio: "inherit" }).status !== 0) fail(`This step failed: ${command}`);
}

/**
 * Starts a program that keeps running. `show` picks the lines worth reading.
 * An `apart` program does not see Ctrl+C itself, so it can still save first.
 */
function start(name, command, cwd, show, apart = false) {
  const child = spawn(command, { cwd, shell: true, detached: apart || !windows, windowsHide: true, stdio: ["ignore", "pipe", "pipe"] });
  children.push(child);
  let recent = "";
  const read = (data) => {
    recent = (recent + data).slice(-3000);
    for (const line of String(data).split(/\r?\n/)) if (line.trim() && show(line)) console.log(`[${name}] ${line}`);
  };
  child.stdout.on("data", read);
  child.stderr.on("data", read);
  child.on("exit", (code) => fail(`${name} stopped (code ${code}).\n${recent}`));
}

async function until(name, ready, seconds) {
  for (let i = 0; i < seconds; i++) {
    if (await ready()) return;
    await wait(1000);
  }
  fail(`${name} did not start within ${seconds} seconds.`);
}
const answers = (url) => fetch(url).then((r) => r.ok, () => false);

// --- Checks ---
if (Number(process.versions.node.split(".")[0]) < 20) fail("Node.js 20 or newer is needed.");
if (!works("java -version")) fail("Java 21 is needed by the local database: https://adoptium.net");
const firebase = works("firebase --version") ? "firebase" : "npx --yes firebase-tools";
for (const port of [8080, 4000, 3000]) {
  if (await open(port)) fail(`Port ${port} is already in use. Close the program that uses it, or an earlier copy of this demo, and try again.`);
}

const env = join(backend, ".env");
if (!existsSync(env)) {
  copyFileSync(join(backend, ".env.example"), env);
  // The full path is stored because Windows has a "python" that only opens the Store.
  const local = join(process.env.LOCALAPPDATA ?? "", "Programs", "Python");
  const installed = windows && existsSync(local) ? readdirSync(local).filter((d) => existsSync(join(local, d, "python.exe"))).map((d) => `"${join(local, d, "python.exe")}"`) : [];
  const python = ["py -3", "python3", "python", ...installed].map((p) => spawnSync(`${p} -c "import sys; print(sys.executable)"`, { shell: true, encoding: "utf8" })).find((r) => r.status === 0)?.stdout.trim();
  if (!python) console.warn("Python 3 was not found, so the demand forecast will not run.");
  const text = readFileSync(env, "utf8")
    .replace(/^CALLBACK_SECRET=.*$/m, `CALLBACK_SECRET=${randomBytes(24).toString("hex")}`)
    .replace(/^PYTHON=.*$/m, `PYTHON=${(python ?? "python").replaceAll("\\", "/")}`);
  writeFileSync(env, text);
}
for (const folder of [backend, web]) {
  if (!existsSync(join(folder, "node_modules"))) { say(`Installing packages in ${folder}`); run("npm ci --no-audit --no-fund", folder); }
}

// --- Start ---
say("Starting the local database (the first start downloads it)");
const resume = !process.argv.includes("--fresh") && existsSync(join(saved, "firebase-export-metadata.json"));
start("database", `${firebase} emulators:start --only firestore --project demo-resqlink${resume ? " --import .local-data" : ""}`, backend, (line) => /error|download/i.test(line), true);
await until("The database", () => open(8080), 300);

if (resume) say("Continuing with the data of the last run (--fresh starts again)");
else { say("Adding sample data"); run("npm run -s seed", backend); }
ready = true;
setInterval(() => void (stopping || save()), 120_000);

start("api", "npm run -s start", backend, () => true);
await until("The API", () => answers("http://localhost:4000/api/health"), 60);

const rebuild = process.argv.includes("--rebuild");
if (rebuild || !existsSync(join(web, ".next", "BUILD_ID"))) { say("Building the web portals"); run("npm run build", web); }
if (rebuild || !existsSync(join(backend, "public", "app", "index.html"))) {
  if (works("flutter --version")) run("node build-app.mjs", join(source, ".."));
  else console.warn("Flutter was not found, so the browser version of the app is not available.");
}
start("web", "npm run -s start", web, (line) => /error/i.test(line));
await until("The web portals", () => answers("http://localhost:4000/login"), 60);

// A phone connected by USB reaches this computer as its own port 4000.
let devices = [];
try {
  devices = execFileSync("adb", ["devices"], { encoding: "utf8" }).split(/\r?\n/).slice(1).filter((l) => l.endsWith("\tdevice")).map((l) => l.split("\t")[0]);
  for (const device of devices) execFileSync("adb", ["-s", device, "reverse", "tcp:4000", "tcp:4000"], { stdio: "ignore" });
} catch { /* adb is only needed for the phone app */ }

const nearby = Object.values(networkInterfaces()).flat().filter((n) => n.family === "IPv4" && !n.internal).map((n) => `http://${n.address}:4000`);
say(`ResQLink is running.

  On this computer   http://localhost:4000       administrators, blood banks and hospitals
                     http://localhost:4000/app/  patients, donors and drivers
  Same Wi-Fi         ${nearby.join("  or  ") || "not connected"}
  Android over USB   ${devices.length ? `connected for ${devices.join(", ")}` : "no device found. Connect one, then run: adb reverse tcp:4000 tcp:4000"}

  Email codes for new accounts appear in this window.
  Press Ctrl+C to stop everything.
`);
