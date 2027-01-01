import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    testTimeout: 30_000,
    hookTimeout: 30_000,
    // Each worker gets its own database, so files run side by side and never touch the demo data.
    setupFiles: ["./test/setup.ts"],
    env: { FIRESTORE_EMULATOR_HOST: "127.0.0.1:8080" },
  },
});
