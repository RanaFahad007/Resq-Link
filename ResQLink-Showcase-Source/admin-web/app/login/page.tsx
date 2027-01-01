"use client";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { Brand, homeOf } from "@/components/shell";
import { Form } from "@/components/ui";
import { call } from "@/lib/api";
import { useAction, useSession } from "@/lib/session";
import type { User } from "@/lib/types";

type Mode = "sign-in" | "register" | "forgot" | "reset";
const TITLES: Record<Mode, [string, string]> = {
  "sign-in": ["Sign in", "For administrators, blood banks and hospitals."],
  register: ["Register a blood bank", "An administrator checks your licence before patients can see your stock."],
  forgot: ["Reset your password", "We will email you a 6-digit code."],
  reset: ["Choose a new password", "Enter the code we sent to your email."],
};

export default function Login() {
  const { user, ready, start, refresh, signOut, toast } = useSession();
  const { busy, run } = useAction();
  const router = useRouter();
  const [mode, setMode] = useState<Mode>("sign-in");
  const [email, setEmail] = useState("");
  const [files, setFiles] = useState<{ app?: boolean; android?: boolean }>({});
  useEffect(() => { fetch("/downloads.json").then((r) => r.json()).then(setFiles).catch(() => {}); }, []);
  const apps = (files.app || files.android) && <div className="get-app"><p>Patients, donors and drivers use the ResQLink app:</p>
    {files.app && <a className="button" href="/app/">Open in this browser</a>}
    {files.android && <a className="button" href="/resqlink.apk" download>Download for Android</a>}</div>;
  const portal = user ? homeOf(user.role) : "/login";
  useEffect(() => { if (ready && user?.verified && portal !== "/login") router.replace(portal); }, [ready, user, portal, router]);
  const enter = (path: string, body: object) => run(async () => { await start((await call<{ token: string; user: User }>(path, body)).token); });

  let content: React.ReactNode;
  if (user && !user.verified) {
    content = <><h1>Check your email</h1><p>Enter the 6-digit code sent to {user.email}.</p>
      <Form busy={busy} submit="Verify email" fields={[{ name: "code", label: "Code", autoComplete: "one-time-code", maxLength: 6 }]} onSubmit={(v) => void run(async () => { await call("/auth/verify", v); await refresh(); }, "Email verified.")} />
      <div className="links"><button onClick={() => void run(() => call("/auth/resend"), "A new code has been sent.")}>Send a new code</button><button onClick={() => void signOut()}>Use another account</button></div></>;
  } else if (user && portal === "/login") {
    content = <><h1>Use the mobile app</h1><p>{user.name}, {user.role} accounts use the ResQLink app. This page is for administrators, blood banks and hospitals.</p>{apps}<button className="button button-dark" onClick={() => void signOut()}>Sign out</button></>;
  } else {
    const [title, note] = TITLES[mode];
    content = <><h1>{title}</h1><p>{note}</p>
      {mode === "sign-in" && <Form key={mode} busy={busy} submit="Sign in" fields={[{ name: "email", label: "Email", type: "email", value: email, autoComplete: "username" }, { name: "password", label: "Password", type: "password", autoComplete: "current-password" }]} onSubmit={(v) => void enter("/auth/login", v)} />}
      {mode === "register" && <Form key={mode} busy={busy} submit="Create account" fields={[{ name: "name", label: "Your name", autoComplete: "name" }, { name: "email", label: "Work email", type: "email", autoComplete: "username" }, { name: "phone", label: "Phone", type: "tel", hint: "International format, for example +923001234567", autoComplete: "tel" }, { name: "password", label: "Password", type: "password", hint: "At least 8 characters", autoComplete: "new-password" }]} onSubmit={(v) => void enter("/auth/register", { ...v, role: "bank" })} />}
      {mode === "forgot" && <Form key={mode} busy={busy} submit="Send code" fields={[{ name: "email", label: "Email", type: "email", value: email, autoComplete: "username" }]} onSubmit={(v) => void run(async () => { const r = await call<{ message: string }>("/auth/forgot", v); setEmail(String(v.email)); setMode("reset"); toast(r.message); })} />}
      {mode === "reset" && <Form key={mode} busy={busy} submit="Change password" fields={[{ name: "code", label: "Code", autoComplete: "one-time-code", maxLength: 6 }, { name: "password", label: "New password", type: "password", hint: "At least 8 characters", autoComplete: "new-password" }]} onSubmit={(v) => void run(async () => { await call("/auth/reset", { ...v, email }); setMode("sign-in"); }, "Password changed. Sign in with it now.")} />}
      {mode === "sign-in" && apps}<div className="links">{mode === "sign-in" ? <><button onClick={() => setMode("forgot")}>Forgot password?</button><button onClick={() => setMode("register")}>Register a blood bank</button></> : <button onClick={() => setMode("sign-in")}>Back to sign in</button>}</div></>;
  }
  return <div className="login"><div className="login-side"><Brand /><h2>Blood and ambulance care, in one place.</h2><p>Stock, orders, donors and live trips for the teams that answer an emergency.</p></div><main className="login-main"><div className="login-card">{content}</div></main></div>;
}
