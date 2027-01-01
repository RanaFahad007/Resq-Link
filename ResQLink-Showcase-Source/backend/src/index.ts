import { createServer } from "node:http";
import { createApp } from "./app.js";
import { config } from "./config.js";
import { sweepOffers } from "./modules/donors.js";
import { forecastAll } from "./modules/forecast.js";
import { sweepOrders } from "./modules/orders.js";
import { sweepTrips } from "./modules/trips.js";
import { startRealtime } from "./realtime.js";

const server = createServer(createApp());
startRealtime(server);

/** Runs a job repeatedly, never overlapping with itself. */
function every(seconds: number, name: string, job: () => Promise<unknown>) {
  let running = false;
  setInterval(async () => {
    if (running) return;
    running = true;
    try {
      await job();
    } catch (error) {
      console.error(`${name}:`, (error as Error).message);
    } finally {
      running = false;
    }
  }, seconds * 1000);
}

every(10, "Trip offers", sweepTrips);
every(15, "Orders", sweepOrders);
every(30, "Donor offers", sweepOffers);
every(24 * 3600, "Forecast", forecastAll);

server.listen(config.port, () => {
  console.log(`ResQLink API on http://localhost:${config.port}/api (${config.usingEmulator ? "Firestore emulator" : `Firestore project ${config.projectId}`})`);
  if (!config.callbackSecret) console.warn("CALLBACK_SECRET is not set: payments will not work. Copy .env.example to .env.");
  if (!config.smtpUrl) console.log("Email is not configured: verification codes are printed here.");
});
