"use client";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { call } from "@/lib/api";
import { when } from "@/lib/format";
import { useLive, useSession } from "@/lib/session";
import type { Notice, Role } from "@/lib/types";

export type Section = { slug: string; name: string; icon: string; view: React.ComponentType; hidden?: boolean };
const PLACE: Record<string, string> = { admin: "Administration", bank: "Blood bank portal", hospital: "Hospital portal" };
export const homeOf = (role: Role) => (role in PLACE ? `/${role}` : "/login");

export function Brand() {
  return <div className="brand"><span className="brand-mark" aria-hidden>+</span><div>ResQ<span className="brand-red">Link</span></div></div>;
}
export function Toast() {
  const { notice } = useSession();
  return <div aria-live="polite">{notice && <div className={`toast ${notice.bad ? "toast-bad" : ""}`} role={notice.bad ? "alert" : "status"}><span aria-hidden>{notice.bad ? "!" : "✓"}</span>{notice.message}</div>}</div>;
}
function Notices() {
  const [open, setOpen] = useState(false);
  const { listen, toast } = useSession();
  const list = useLive<Notice[]>("/notifications");
  const unread = list.data?.filter((n) => !n.read).length ?? 0;
  const { reload } = list;
  useEffect(() => listen((event, payload) => { if (event === "notification") { void reload(); toast((payload as unknown as Notice).title); } }), [listen, reload, toast]);
  return <div className="notices"><button className="icon-btn" aria-expanded={open} aria-label={`Notifications, ${unread} unread`} onClick={() => { setOpen(!open); if (!open && unread) void call("/notifications/read").then(reload, () => {}); }}>🔔{unread > 0 && <i>{unread}</i>}</button>
    {open && <div className="notice-list">{list.data?.length ? list.data.slice(0, 15).map((n) => <div key={n.id}><b>{n.title}</b><p>{n.body}</p><time>{when(n.createdAt)}</time></div>) : <p className="empty">No notifications yet.</p>}</div>}</div>;
}

/** The frame around every signed-in page. The API enforces access; this only routes people to their own portal. */
export function Shell({ role, sections }: { role: "admin" | "bank" | "hospital"; sections: Section[] }) {
  const { user, ready, error, live, signOut, refresh, bank } = useSession();
  const router = useRouter();
  const params = useParams<{ view?: string[] }>();
  const [menu, setMenu] = useState(false);
  const slug = params.view?.[0] ?? "";
  const section = sections.find((s) => s.slug === slug);
  const wrong = ready && !error && (!user || user.role !== role || !user.verified);
  useEffect(() => { if (wrong) router.replace(user && user.verified ? homeOf(user.role) : "/login"); }, [wrong, user, router]);
  useEffect(() => setMenu(false), [slug]);
  useEffect(() => { document.title = `${section?.name ?? "Not found"} | ResQLink`; }, [section]);
  if (ready && error && !user) return <main className="center"><div className="notice notice-bad" role="alert"><div><b>ResQLink is not available.</b><p>{error}</p></div><button className="button" onClick={() => void refresh()}>Try again</button><Link className="button" href="/login">Sign in</Link></div></main>;
  if (!ready || wrong || !user) return <main className="center empty" role="status"><span className="spinner" /> Loading…</main>;
  const View = section?.view;
  return <div className="shell">
    <a className="skip" href="#content">Skip to content</a>
    {menu && <button className="scrim" aria-label="Close menu" onClick={() => setMenu(false)} />}
    <aside className={`sidebar sidebar-${role} ${menu ? "open" : ""}`}>
      <Brand /><div className="workspace">{role === "bank" ? bank?.name ?? "Blood bank portal" : PLACE[role]}</div>
      <nav aria-label="Main">{sections.filter((s) => !s.hidden).map((s) => <Link key={s.slug} href={`/${role}${s.slug && `/${s.slug}`}`} className={`nav-item ${s.slug === slug ? "selected" : ""}`} aria-current={s.slug === slug ? "page" : undefined}><span className="nav-icon" aria-hidden>{s.icon}</span>{s.name}</Link>)}</nav>
      <div className="sidebar-bottom"><div className="admin-profile"><div className="avatar avatar-admin" aria-hidden>{user.name.split(" ").map((w) => w[0]).slice(0, 2).join("")}</div><div><b>{user.name}</b><span>{user.email}</span></div></div><button className="nav-item" onClick={() => void signOut()}><span className="nav-icon" aria-hidden>⎋</span>Sign out</button></div>
    </aside>
    <div className="main"><header className="topbar"><button className="mobile-menu" aria-label="Open menu" onClick={() => setMenu(true)}>☰</button><div className="crumb">{PLACE[role]}<span>/</span><b>{section?.name ?? "Not found"}</b></div>
      <div className="top-actions"><div className={`connection ${live ? "connected" : "preview"}`} role="status"><i aria-hidden />{live ? "Live" : "Reconnecting…"}</div><Notices /></div></header>
      <main className="page-content" id="content">{View ? <View key={slug} /> : <div className="empty">This page does not exist. <Link href={`/${role}`}>Go to the dashboard</Link></div>}</main></div>
  </div>;
}
