import { createHmac, timingSafeEqual } from "node:crypto";
import { config } from "./config.js";
import { col, find } from "./firebase.js";
import { newId } from "./util.js";

export type PaymentResult = "pending" | "succeeded" | "failed" | "uncertain";

/** The verification and refund interface from the design class diagram (Figure 2.2). */
export interface GatewayAdapter {
  readonly name: string;
  readonly isTest: boolean;
  start(amount: number): Promise<{ ref: string }>;
  verify(ref: string): Promise<{ result: PaymentResult; amount: number }>;
  requestRefund(ref: string): Promise<void>;
  refundConfirmed(ref: string): Promise<boolean>;
}

type SandboxRecord = { ref: string; amount: number; result: PaymentResult; refundRequestedAt?: number };
const REFUND_DELAY_MS = process.env.VITEST ? 0 : 5_000;

/** Stands in for a provider's test environment. No money moves. */
export const sandbox: GatewayAdapter & { authorise(ref: string, result: PaymentResult): Promise<void> } = {
  name: "ResQLink test gateway",
  isTest: true,
  async start(amount) {
    const ref = newId("sbx");
    const record: SandboxRecord = { ref, amount, result: "pending" };
    await col.gateway.doc(ref).set(record);
    return { ref };
  },
  async authorise(ref, result) {
    await col.gateway.doc(ref).update({ result });
  },
  async verify(ref) {
    const record = await find<SandboxRecord>(col.gateway.doc(ref));
    return record ? { result: record.result, amount: record.amount } : { result: "failed", amount: 0 };
  },
  async requestRefund(ref) {
    await col.gateway.doc(ref).update({ refundRequestedAt: Date.now() });
  },
  async refundConfirmed(ref) {
    const record = await find<SandboxRecord>(col.gateway.doc(ref));
    return Boolean(record?.refundRequestedAt && Date.now() - record.refundRequestedAt >= REFUND_DELAY_MS);
  },
};

if (config.paymentProvider !== "sandbox") {
  throw new Error(`PAYMENT_PROVIDER "${config.paymentProvider}" has no adapter yet. Add one in src/gateway.ts.`);
}
export const gateway: GatewayAdapter = sandbox;

export const sign = (ref: string) => createHmac("sha256", config.callbackSecret).update(ref).digest("hex");

export function validSignature(ref: string, signature: string) {
  if (!config.callbackSecret) return false;
  const expected = Buffer.from(sign(ref));
  const actual = Buffer.from(signature);
  return expected.length === actual.length && timingSafeEqual(expected, actual);
}
