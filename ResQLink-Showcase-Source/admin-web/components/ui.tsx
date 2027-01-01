"use client";
import { useEffect, useId, useRef, useState } from "react";
import { download, plain } from "@/lib/format";

const TONES: Record<string, string[]> = {
  green: ["active", "verified", "ok", "paid", "fulfilled", "completed", "available", "matched", "accepted", "delivered", "low risk", "succeeded"],
  red: ["suspended", "rejected", "out", "failed", "no_vehicle", "no_match", "expired", "high risk", "unreconciled", "closed_unpaid"],
  amber: ["pending", "low", "awaiting_payment", "refund_pending", "uncertain", "reconciliation", "medium risk", "searching", "offered", "sent"],
};
export function Status({ value, label }: { value: string; label?: string }) {
  const tone = Object.keys(TONES).find((t) => TONES[t].includes(value)) ?? "blue";
  return <span className={`status status-${tone}`}><i aria-hidden />{label ?? plain(value)}</span>;
}
export function Heading({ title, children, actions }: { title: string; children?: React.ReactNode; actions?: React.ReactNode }) {
  return <div className="page-heading"><div><h1>{title}</h1>{children && <p>{children}</p>}</div>{actions && <div className="heading-actions">{actions}</div>}</div>;
}
export function Panel({ title, note, action, children, className = "" }: { title?: string; note?: string; action?: React.ReactNode; children: React.ReactNode; className?: string }) {
  return <section className={`panel ${className}`}>{title && <div className="panel-head"><div><h2>{title}</h2>{note && <p>{note}</p>}</div>{action}</div>}{children}</section>;
}
export function Stat({ label, value, note }: { label: string; value: React.ReactNode; note?: string }) {
  return <div className="stat-card"><div className="stat-label">{label}</div><div className="stat-value">{value}</div>{note && <div className="stat-note">{note}</div>}</div>;
}
/** Shows loading and failure states until the data arrives. */
export function Ready({ of, children }: { of: { data: unknown; error: string; reload(): void }[]; children: React.ReactNode }) {
  const failed = of.find((s) => s.error);
  if (failed) return <div className="notice notice-bad" role="alert"><div><b>This page could not be updated.</b><p>{failed.error}</p></div><button className="button" onClick={() => of.forEach((s) => s.reload())}>Try again</button></div>;
  if (of.some((s) => s.data === null)) return <div className="empty" role="status"><span className="spinner" /> Loading…</div>;
  return <>{children}</>;
}

export type Column<T> = { name: string; cell(row: T): React.ReactNode; text?(row: T): string | number | null | undefined; end?: boolean };
export function Table<T>({ rows, columns, rowKey, empty, search = true, exportAs, tabs, size = 12 }: {
  rows: T[]; columns: Column<T>[]; rowKey(row: T): string; empty: string; search?: boolean; exportAs?: string;
  tabs?: { name: string; test(row: T): boolean }[]; size?: number;
}) {
  const [query, setQuery] = useState("");
  const [tab, setTab] = useState(0);
  const [page, setPage] = useState(0);
  const text = (c: Column<T>, r: T) => { if (c.text) return c.text(r); const v = c.cell(r); return typeof v === "string" || typeof v === "number" ? v : ""; };
  const needle = query.trim().toLowerCase();
  const inTab = tabs ? rows.filter(tabs[tab].test) : rows;
  const found = needle ? inTab.filter((r) => columns.some((c) => String(text(c, r) ?? "").toLowerCase().includes(needle))) : inTab;
  const pages = Math.max(1, Math.ceil(found.length / size));
  const at = Math.min(page, pages - 1);
  return <section className="panel table-panel">
    {(tabs || search || exportAs) && <div className="table-toolbar">
      {tabs && <div className="tabs" role="group" aria-label="Filter">{tabs.map((t, i) => <button key={t.name} aria-pressed={tab === i} onClick={() => { setTab(i); setPage(0); }}>{t.name}<span>{rows.filter(t.test).length}</span></button>)}</div>}
      {search && <label className="search"><span aria-hidden>⌕</span><input type="search" aria-label="Search this table" placeholder="Search" value={query} onChange={(e) => { setQuery(e.target.value); setPage(0); }} /></label>}
      {exportAs && <button className="button push" disabled={!found.length} onClick={() => download(`${exportAs}.csv`, [columns.filter((c) => c.name).map((c) => c.name), ...found.map((r) => columns.filter((c) => c.name).map((c) => text(c, r)))])}>Export CSV</button>}
    </div>}
    {found.length === 0 ? <div className="empty">{needle ? `Nothing matches “${query}”.` : rows.length && tabs ? `Nothing under “${tabs[tab].name}” right now.` : empty}</div> :
      <div className="table-wrap"><table><thead><tr>{columns.map((c, i) => <th key={i} scope="col" className={c.end ? "end" : ""}>{c.name}</th>)}</tr></thead>
        <tbody>{found.slice(at * size, (at + 1) * size).map((r) => <tr key={rowKey(r)}>{columns.map((c, i) => <td key={i} className={c.end ? "end" : ""}>{c.cell(r)}</td>)}</tr>)}</tbody></table></div>}
    {pages > 1 && <div className="table-foot"><span>{at * size + 1}–{Math.min((at + 1) * size, found.length)} of {found.length}</span><div><button disabled={at === 0} onClick={() => setPage(at - 1)}>Previous</button><button disabled={at >= pages - 1} onClick={() => setPage(at + 1)}>Next</button></div></div>}
  </section>;
}

export function Modal({ title, onClose, children, wide }: { title: string; onClose(): void; children: React.ReactNode; wide?: boolean }) {
  const ref = useRef<HTMLDialogElement>(null);
  const id = useId();
  useEffect(() => { const d = ref.current; if (d && !d.open) d.showModal(); return () => d?.close(); }, []);
  return <dialog ref={ref} className={wide ? "modal wide" : "modal"} aria-labelledby={id} onCancel={(e) => { e.preventDefault(); onClose(); }} onMouseDown={(e) => { if (e.target === ref.current) onClose(); }}>
    <div className="modal-body"><div className="modal-head"><h2 id={id}>{title}</h2><button className="close" aria-label="Close" onClick={onClose}>×</button></div>{children}</div></dialog>;
}

export type FieldSpec = { name: string; label: string; type?: string; value?: string | number; options?: { value: string; label: string }[]; required?: boolean; hint?: string; min?: number | string; max?: number; step?: string; autoComplete?: string; half?: boolean; maxLength?: number };
/** A form built from a list of fields. Number fields arrive as numbers and blanks are left out. */
export function Form({ fields, submit, busy, onSubmit, danger, children }: { fields: FieldSpec[]; submit: string; busy?: boolean; danger?: boolean; onSubmit(values: Record<string, string | number>): void; children?: React.ReactNode }) {
  const id = useId();
  return <form className="form" onSubmit={(e) => {
    e.preventDefault();
    const data = new FormData(e.currentTarget);
    onSubmit(Object.fromEntries(fields.flatMap((f) => { const v = String(data.get(f.name) ?? "").trim(); return v === "" ? [] : [[f.name, f.type === "number" ? Number(v) : v]]; })));
  }}>
    {fields.map((f) => {
      const common = { id: id + f.name, name: f.name, required: f.required !== false, defaultValue: f.value, "aria-describedby": f.hint ? `${id + f.name}h` : undefined };
      return <div key={f.name} className={f.half ? "field half" : "field"}><label htmlFor={id + f.name}>{f.label}{f.required === false && <em> (optional)</em>}</label>
        {f.options ? <select {...common}><option value="">Choose…</option>{f.options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}</select>
          : f.type === "textarea" ? <textarea {...common} rows={3} maxLength={f.maxLength ?? 300} />
          : <input {...common} type={f.type ?? "text"} min={f.min} max={f.max} step={f.step} autoComplete={f.autoComplete} maxLength={f.maxLength} />}
        {f.hint && <small id={`${id + f.name}h`}>{f.hint}</small>}</div>;
    })}
    {children}
    <div className="form-foot"><button className={`button ${danger ? "button-red" : "button-dark"}`} disabled={busy}>{busy ? "Please wait…" : submit}</button></div>
  </form>;
}
export function Facts({ items }: { items: [string, React.ReactNode][] }) {
  return <dl className="facts">{items.filter(([, v]) => v !== undefined && v !== null && v !== "").map(([k, v]) => <div key={k}><dt>{k}</dt><dd>{v}</dd></div>)}</dl>;
}
export function Steps({ steps, at }: { steps: string[]; at: number }) {
  return <ol className="steps">{steps.map((s, i) => <li key={s} className={i < at ? "done" : i === at ? "now" : ""} aria-current={i === at ? "step" : undefined}><i aria-hidden>{i < at ? "✓" : i + 1}</i>{s}</li>)}</ol>;
}
