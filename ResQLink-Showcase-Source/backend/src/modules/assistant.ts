import { Router } from "express";
import { z } from "zod";
import { allow, limit, signedIn } from "../auth.js";
import { config, policy } from "../config.js";
import type { Role } from "../types.js";

export type Screen = "ambulance" | "blood" | "donors" | "orders" | "offers" | "profile" | "trips";
type Action = { label: string; screen: Screen };
export type Answer = { intent: string; urgent: boolean; reply: string; actions: Action[]; choices: string[] };

const AMBULANCE: Action = { label: "Request an ambulance", screen: "ambulance" };
const BLOOD: Action = { label: "Find blood", screen: "blood" };
const DONORS: Action = { label: "Ask donors", screen: "donors" };
const CHOICES = ["Request an ambulance", "Find blood", "Can I donate?", "First aid for bleeding", "Track my order"];
const CALL = "If someone is in danger now, call 1122.";
const LIMITS = "This is general guidance and does not replace medical advice.";

// Includes common Roman Urdu words, since many users type that way.
const URGENT =
  /\b(unconscious|not breathing|can'?t breathe|cannot breathe|heart attack|stroke|accident|collapsed|severe(ly)? bleeding|bleeding (a lot|badly|heavily)|chest pain|dying|emergency|behosh|hadsa|saans nahi|seizure|choking|overdose)\b/i;

type Rule = { intent: string; test: RegExp; reply: string; actions?: Action[] };

const RULES: Rule[] = [
  {
    intent: "first_aid_bleeding",
    test: /\b(first aid|stop|control).*\b(bleed|blood|khoon)|\bbleeding\b/i,
    reply: `Press firmly on the wound with a clean cloth and keep the pressure on. If blood soaks through, add more cloth on top without lifting the first one. ${CALL} ${LIMITS}`,
    actions: [AMBULANCE],
  },
  {
    intent: "first_aid_burn",
    test: /\b(burn|burnt|scald|jal)\b/i,
    reply: `Cool the burn under cool running water for 20 minutes. Remove rings or tight items near it. Do not use ice, toothpaste or oil. ${CALL} ${LIMITS}`,
    actions: [AMBULANCE],
  },
  {
    intent: "first_aid_unresponsive",
    test: /\b(cpr|faint|fainted|unconscious|behosh|not breathing)\b/i,
    reply: `Call 1122 first. If the person is not breathing normally, start chest compressions: push hard and fast in the centre of the chest until help arrives. If they are breathing, turn them on their side. ${LIMITS}`,
    actions: [AMBULANCE],
  },
  {
    intent: "eligibility",
    test: /\b(can i|eligib|able to|who can|am i).*\b(donat|give blood)|\bdonat.*\b(again|age|weight|rule|when)/i,
    reply: `ResQLink asks donors who are ${policy.donor.minAge} to ${policy.donor.maxAge}, in good health and at least ${policy.donor.minDaysBetweenDonations} days past their last donation. Clinic staff make the final decision.`,
    actions: [{ label: "Check my donor profile", screen: "profile" }],
  },
  {
    intent: "payment",
    test: /\b(pay|payment|refund|receipt|jazzcash|easypaisa|card|paisa|paise)\b/i,
    reply: "Open the order to see its payment, receipt or refund. If a bank cannot supply a paid order, the refund shows as pending until it is confirmed.",
    actions: [{ label: "My orders", screen: "orders" }],
  },
  {
    intent: "tracking",
    test: /\b(track|where is|status|how long|eta|kahan)\b/i,
    reply: "Open Activity and choose your trip or order. A trip shows the vehicle's last position and the time it was recorded.",
    actions: [{ label: "My trips", screen: "trips" }, { label: "My orders", screen: "orders" }],
  },
  {
    intent: "donor_help",
    test: /\b(donor|donate|donation|volunteer|atiya)\b/i,
    reply: "Ask nearby donors by choosing a blood group, units and hospital. Matching donors get an offer, and you see each reply. To become a donor, register with the Voluntary Donor role.",
    actions: [DONORS],
  },
  {
    intent: "ambulance",
    test: /\b(ambulance|transport|driver|hospital le)\b/i,
    reply: "Choose a pickup point and a hospital. ResQLink offers the trip to the nearest free ambulance and shows it on a map once a driver accepts.",
    actions: [AMBULANCE],
  },
  {
    intent: "find_blood",
    test: /\b(blood|khoon|unit|platelet|bank)\b/i,
    reply: "Choose a blood group and units to compare verified banks by stock, distance and fee. You need a photo or PDF of the hospital requisition to order.",
    actions: [BLOOD, DONORS],
  },
  {
    intent: "profile",
    test: /\b(profile|password|account|phone number|email|cnic)\b/i,
    reply: "Open Profile and choose Edit profile. To change your password, sign out and choose Forgot password.",
    actions: [{ label: "My profile", screen: "profile" }],
  },
];

const ALLOWED: Partial<Record<Role, Screen[]>> = {
  patient: ["ambulance", "blood", "donors", "orders", "trips", "profile"],
  donor: ["offers", "profile"],
  driver: ["trips", "profile"],
};

/** Matches the question to a workflow. It never starts a request: the user confirms that (UC12). */
export function answer(question: string, role: Role): Answer {
  const urgent = URGENT.test(question);
  const rule = RULES.find((r) => r.test.test(question));
  const screens = ALLOWED[role] ?? [];
  const keep = (actions: Action[]) => actions.filter((a) => screens.includes(a.screen));
  if (urgent && (!rule || !rule.intent.startsWith("first_aid"))) {
    return {
      intent: rule?.intent ?? "urgent",
      urgent: true,
      reply: `This sounds urgent. Call 1122 now. You can also request an ambulance here.${rule?.intent === "find_blood" ? ` ${rule.reply}` : ""}`,
      actions: keep([AMBULANCE, ...(rule?.actions ?? []).filter((a) => a !== AMBULANCE)]),
      choices: [],
    };
  }
  if (!rule) {
    return { intent: "unclear", urgent: false, reply: "I'm not sure what you need. Choose one of these, or ask in other words.", actions: [], choices: CHOICES };
  }
  return { intent: rule.intent, urgent, reply: rule.reply, actions: keep(rule.actions ?? []), choices: [] };
}

if (config.assistantProvider !== "rules") {
  throw new Error(`ASSISTANT_PROVIDER "${config.assistantProvider}" has no adapter yet. Add one in src/modules/assistant.ts.`);
}

export const assistant = Router();

assistant.post("/assistant", signedIn, allow(), (req, res) => {
  limit(`assistant:${req.user.id}`, 60, 10);
  const { question } = z.object({ question: z.string().trim().min(1).max(500) }).parse(req.body);
  res.json(answer(question, req.user.role));
});
