import "dotenv/config"; // values already in the environment win

const env = process.env;

export const config = {
  port: Number(env.PORT ?? 4000),
  projectId: env.FIREBASE_PROJECT_ID ?? "demo-resqlink",
  usingEmulator: Boolean(env.FIRESTORE_EMULATOR_HOST),
  /** Where the portals run. Their pages are served through this server's own address. */
  portalUrl: env.PORTAL_URL ?? "http://127.0.0.1:3000",
  /** How many proxies stand in front of this server, such as a host's HTTPS one. */
  trustProxy: Number(env.TRUST_PROXY ?? 0),
  /** Other addresses that may call the API. Pages on this server's address always can. */
  webOrigins: (env.WEB_ORIGINS ?? "http://localhost:3000").split(",").map((s) => s.trim()),
  callbackSecret: env.CALLBACK_SECRET ?? "",
  python: env.PYTHON ?? "python",
  smtpUrl: env.SMTP_URL ?? "",
  mailFrom: env.MAIL_FROM ?? "ResQLink <no-reply@resqlink.local>",
  paymentProvider: env.PAYMENT_PROVIDER ?? "sandbox",
  mapsProvider: env.MAPS_PROVIDER ?? "osrm",
  assistantProvider: env.ASSISTANT_PROVIDER ?? "rules",
  pushProvider: env.PUSH_PROVIDER ?? "none",
  osrmUrl: env.OSRM_URL ?? "https://router.project-osrm.org",
  /** The test gateway would let real people order blood without paying. */
  testPayments: Boolean(env.FIRESTORE_EMULATOR_HOST) || env.ALLOW_TEST_PAYMENTS === "true",
};

/** What must be set before real people use this server. Empty means ready. */
export function liveProblems(c: Pick<typeof config, "usingEmulator" | "callbackSecret" | "smtpUrl" | "mailFrom">) {
  if (c.usingEmulator) return [];
  return [
    ...(c.callbackSecret.length < 32 ? ["CALLBACK_SECRET must be a random text of at least 32 characters."] : []),
    ...(c.smtpUrl ? [] : ["SMTP_URL is missing, so nobody would receive their verification code."]),
    ...(c.mailFrom.includes(".local") ? ["MAIL_FROM must be a real address."] : []),
  ];
}

/**
 * Demo values the project team still has to agree (specification section 1.6).
 * They are settings for the prototype, not medical policy.
 */
export const policy = {
  donor: {
    minDaysBetweenDonations: 90,
    minAge: 18,
    maxAge: 60,
    radiiKm: [5, 10, 25],
    enoughCandidates: 3,
    maxOffersPerRound: 5,
    offerMinutes: 10,
    weights: { distance: 0.7, exactGroup: 0.3 },
  },
  ambulance: {
    radiiKm: [5, 10, 25],
    offerSeconds: 60,
    weights: { eta: 0.7, distance: 0.3 },
  },
  bankSearch: {
    radiusKm: 25,
    widerRadiusKm: 100,
    weights: { distance: 0.5, fee: 0.3, stock: 0.2 },
  },
  order: { holdMinutes: 15, maxUnits: 10 },
  lowStockUnits: 5,
  forecast: { horizonDays: 14, minHistoryDays: 56 },
  session: { days: 30 },
  challenge: { minutes: 10, maxAttempts: 5 },
  upload: { maxBytes: 5 * 1024 * 1024 },
  averageSpeedKmh: 28,
};
