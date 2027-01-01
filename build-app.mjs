/**
 * Builds the ResQLink app for users and puts it where the server offers it:
 *
 *   node build-app.mjs                               the browser version, at /app/
 *   node build-app.mjs https://resqlink.example.com  also the Android app, at /resqlink.apk
 *
 * The Android app always talks to the address given here, so build it again
 * when the address changes. Raise `version` in pubspec.yaml for every update.
 */
import { spawnSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { copyFileSync, cpSync, existsSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const source = join(fileURLToPath(new URL(".", import.meta.url)), "ResQLink-Showcase-Source");
const app = join(source, "ResQLink-Showcase");
const android = join(app, "android");
const site = join(source, "backend", "public");

function run(command, args, options = {}) {
  // Windows runs flutter through its shell. Every argument here is fixed or a checked address.
  const result = spawnSync([command, ...args].join(" "), { cwd: app, stdio: "inherit", shell: true, ...options });
  if (result.status !== 0) { console.error(`This step failed: ${command} ${args[0]}`); process.exit(1); }
}

const given = process.argv[2];
let address;
if (given) {
  try { address = new URL(given); } catch { /* reported below */ }
  if (!/^https?:$/.test(address?.protocol ?? "") || address.pathname !== "/") {
    console.error("Give the server's full address, for example https://resqlink.example.com");
    process.exit(1);
  }
  if (address.protocol === "http:") console.warn("Warning: http:// sends passwords and locations unencrypted. Use it only for testing on your own Wi-Fi.");
}

console.log("\n> Building the browser version");
// The engine files are served by us, so the app also opens on networks that block Google's servers.
run("flutter", ["build", "web", "--base-href", "/app/", "--no-web-resources-cdn"]);
rmSync(join(site, "app"), { recursive: true, force: true });
cpSync(join(app, "build", "web"), join(site, "app"), { recursive: true });

if (address) {
  const properties = join(android, "key.properties");
  if (!existsSync(properties)) {
    if (existsSync(join(android, "release.jks"))) { console.error("release.jks exists but key.properties is missing. Restore it from your backup."); process.exit(1); }
    const password = randomBytes(24).toString("hex");
    run("keytool", ["-genkeypair", "-keystore", "release.jks", "-storetype", "PKCS12", "-alias", "resqlink", "-keyalg", "RSA", "-keysize", "4096", "-validity", "10950", "-dname", "CN=ResQLink", "-storepass:env", "RESQLINK_KEY", "-keypass:env", "RESQLINK_KEY"], { cwd: android, env: { ...process.env, RESQLINK_KEY: password } });
    writeFileSync(properties, `storeFile=release.jks\nstorePassword=${password}\nkeyAlias=resqlink\nkeyPassword=${password}\n`);
    console.log(`\nA new signing key was made. Back up these two files somewhere private:\n  ${join(android, "release.jks")}\n  ${properties}\nWithout them, installed copies of the app can never be updated.`);
  }
  console.log("\n> Building the Android app");
  run("flutter", ["build", "apk", "--release", "--target-platform", "android-arm,android-arm64,android-x64", `--dart-define=API_URL=${address.origin}/api`], { env: { ...process.env, RESQLINK_PLAIN_HTTP: String(address.protocol === "http:") } });
  mkdirSync(site, { recursive: true });
  copyFileSync(join(app, "build", "app", "outputs", "flutter-apk", "app-release.apk"), join(site, "resqlink.apk"));
}
console.log(`\nReady: /app/${address ? ` and /resqlink.apk, for ${address.origin}` : ""}`);
