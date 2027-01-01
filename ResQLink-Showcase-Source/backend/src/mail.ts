import nodemailer from "nodemailer";
import { config } from "./config.js";

const transport = config.smtpUrl ? nodemailer.createTransport(config.smtpUrl) : null;

/** Emails sent in this process, kept only for the automated tests. */
export const sentInTests: { to: string; code: string }[] = [];

export async function sendCode(to: string, purpose: "verify" | "reset", code: string) {
  const subject = purpose === "verify" ? "Your ResQLink verification code" : "Your ResQLink password reset code";
  if (process.env.VITEST) {
    sentInTests.push({ to, code });
    return;
  }
  if (!transport) {
    console.log(`\n  [email not configured] ${subject} for ${to}: ${code}\n`);
    return;
  }
  await transport.sendMail({
    from: config.mailFrom,
    to,
    subject,
    text: `${subject}: ${code}\n\nIt expires in 10 minutes. If you did not ask for it, ignore this email.`,
  });
}
