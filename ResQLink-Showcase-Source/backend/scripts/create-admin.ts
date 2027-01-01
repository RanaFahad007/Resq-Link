/**
 * Creates the first administrator of a new database:
 *
 *   npm run create-admin -- "Full name" name@example.com +923001234567
 *
 * No password is set here. The person chooses one with "Forgot password?" on
 * the sign-in page, which also proves that the email address is theirs.
 */
import { z } from "zod";
import { config } from "../src/config.js";
import { createUser } from "../src/modules/accounts.js";
import * as s from "../src/schemas.js";

const [name, email, phone] = process.argv.slice(2);
const input = z.object({ name: s.text(100), email: s.email, phone: s.phone }).safeParse({ name, email, phone });
if (!input.success) {
  console.error('Use: npm run create-admin -- "Full name" name@example.com +923001234567');
  for (const issue of input.error.issues) console.error(`  ${issue.path.join(".")}: ${issue.message}`);
  process.exit(1);
}
try {
  await createUser({ ...input.data, role: "admin", verified: true });
  console.log(`Administrator created in ${config.usingEmulator ? "the local database" : config.projectId}.`);
  console.log(`Open the sign-in page, choose "Forgot password?" and enter ${input.data.email}.`);
  process.exit(0);
} catch (error) {
  console.error((error as Error).message);
  process.exit(1);
}
