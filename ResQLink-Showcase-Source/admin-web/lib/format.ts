const ZONE = "Asia/Karachi";
export const when = (iso?: string) => (iso ? new Date(iso).toLocaleString("en-GB", { timeZone: ZONE, day: "2-digit", month: "short", hour: "2-digit", minute: "2-digit" }) : "—");
export const day = (iso?: string | null) => (iso ? new Date(iso).toLocaleDateString("en-GB", { timeZone: ZONE, day: "2-digit", month: "short", year: "numeric" }) : "—");
export const money = (n: number) => `Rs ${n.toLocaleString("en-PK")}`;
export const group = (g: string) => g.replace("-", "−");
const NAMES: Record<string, string> = { jazzcash: "JazzCash", ok: "OK" };
export const plain = (s: string) => { if (NAMES[s]) return NAMES[s]; const t = s.replace(/[_.]/g, " "); return t[0].toUpperCase() + t.slice(1); };
export const isoDay = (d: Date) => d.toLocaleDateString("en-CA", { timeZone: ZONE });
export const daysFrom = (n: number) => isoDay(new Date(Date.now() + n * 86_400_000));

/** Quotes every cell, and stops spreadsheet programs from running a cell as a formula. */
export function toCsv(rows: (string | number | null | undefined)[][]) {
  const cell = (v: string | number | null | undefined) => {
    const s = String(v ?? "");
    const safe = typeof v === "string" && /^[=+\-@\t\r]/.test(s) ? `'${s}` : s;
    return `"${safe.replace(/"/g, '""')}"`;
  };
  return "\ufeff" + rows.map((r) => r.map(cell).join(",")).join("\r\n");
}
export function download(name: string, rows: (string | number | null | undefined)[][]) {
  const url = URL.createObjectURL(new Blob([toCsv(rows)], { type: "text/csv;charset=utf-8" }));
  const a = Object.assign(document.createElement("a"), { href: url, download: name });
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
