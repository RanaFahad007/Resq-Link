"use client";
import { useEffect, useId, useRef, useState } from "react";

export type Series = { name: string; color: string; values: number[] };
const H = 220, L = 38, R = 14, T = 18, B = 26;

/** Draws at the real pixel width, so text and lines keep their size in any card. */
function useWidth() {
  const ref = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState(600);
  useEffect(() => {
    const watch = new ResizeObserver(([box]) => setWidth(Math.max(240, Math.round(box.contentRect.width))));
    if (ref.current) watch.observe(ref.current);
    return () => watch.disconnect();
  }, []);
  return [ref, width] as const;
}

/** Round tick values: 1, 2, 5, 10, 20, 50 … and never a fraction of a unit. */
function ticks(max: number) {
  const raw = Math.max(1, max) / 4;
  const base = 10 ** Math.floor(Math.log10(raw));
  const step = Math.max(1, [1, 2, 5, 10].map((m) => m * base).find((s) => s >= raw) ?? raw);
  return Array.from({ length: Math.ceil(Math.max(1, max) / step) + 1 }, (_, i) => i * step);
}
function Legend({ series, line }: { series: Series[]; line?: boolean }) {
  return <div className="legend">{series.map((s) => <span key={s.name}><i className={line ? "line" : ""} style={{ background: s.color }} />{s.name}</span>)}</div>;
}
/** Every chart carries its numbers as a table, so nothing depends on colour or hovering. */
function DataTable({ head, rows }: { head: string[]; rows: (string | number)[][] }) {
  return <details className="chart-data"><summary>Show as table</summary><div className="table-wrap"><table><thead><tr>{head.map((h, i) => <th key={h} className={i ? "end" : ""}>{h}</th>)}</tr></thead><tbody>{rows.map((r, i) => <tr key={i}>{r.map((c, j) => <td key={j} className={j ? "end" : ""}>{c}</td>)}</tr>)}</tbody></table></div></details>;
}
function Tip({ x, title, rows }: { x: number; title: string; rows: { name: string; value: string | number; color: string }[] }) {
  return <div className="tip" style={{ left: `${x * 100}%`, transform: `translateX(${x > 0.6 ? "calc(-100% - 10px)" : "10px"})` }} role="status"><small>{title}</small>{rows.map((r) => <div key={r.name}><i style={{ background: r.color }} /><b>{r.value}</b><span>{r.name}</span></div>)}</div>;
}
function Grid({ steps, y, W }: { steps: number[]; y(v: number): number; W: number }) {
  return <>{steps.map((t) => <g key={t}><line x1={L} x2={W - R} y1={y(t)} y2={y(t)} className={t === 0 ? "axis" : "grid"} /><text x={L - 8} y={y(t) + 4} textAnchor="end">{t.toLocaleString("en")}</text></g>)}</>;
}

export function LineChart({ labels, series, name }: { labels: string[]; series: Series[]; name: string }) {
  const [box, W] = useWidth();
  const [at, setAt] = useState<number | null>(null);
  const steps = ticks(Math.max(0, ...series.flatMap((s) => s.values)));
  const last = Math.max(1, labels.length - 1);
  const x = (i: number) => L + (i / last) * (W - L - R);
  const y = (v: number) => H - B - (v / steps[steps.length - 1]) * (H - T - B);
  const every = Math.max(1, Math.ceil(labels.length / Math.max(2, Math.floor(W / 85))));
  return <div className="chart-box">
    {series.length > 1 && <Legend series={series} line />}
    <div className="plot" ref={box}>
      <svg viewBox={`0 0 ${W} ${H}`} role="img" aria-label={`${name}. Use the arrow keys to read each day.`} tabIndex={0}
        onPointerMove={(e) => { const area = e.currentTarget.getBoundingClientRect(); setAt(Math.min(labels.length - 1, Math.max(0, Math.round((((e.clientX - area.left) / area.width) * W - L) / (W - L - R) * last)))); }}
        onPointerLeave={() => setAt(null)} onBlur={() => setAt(null)} onFocus={() => setAt((v) => v ?? labels.length - 1)}
        onKeyDown={(e) => { const d = e.key === "ArrowLeft" ? -1 : e.key === "ArrowRight" ? 1 : 0; if (d) { e.preventDefault(); setAt((v) => Math.min(labels.length - 1, Math.max(0, (v ?? labels.length - 1) + d))); } }}>
        <Grid steps={steps} y={y} W={W} />
        {labels.map((l, i) => i % every === 0 && <text key={i} x={x(i)} y={H - 6} textAnchor={i === 0 ? "start" : "middle"}>{l}</text>)}
        {at !== null && <line x1={x(at)} x2={x(at)} y1={T} y2={H - B} className="cross" />}
        {series.map((s) => <polyline key={s.name} points={s.values.map((v, i) => `${x(i)},${y(v)}`).join(" ")} fill="none" stroke={s.color} strokeWidth={2} strokeLinejoin="round" strokeLinecap="round" />)}
        {series.map((s) => { const i = at ?? labels.length - 1; return <circle key={s.name} cx={x(i)} cy={y(s.values[i] ?? 0)} r={4.5} fill={s.color} stroke="#fff" strokeWidth={2} />; })}
      </svg>
      {at !== null && <Tip x={x(at) / W} title={labels[at]} rows={series.map((s) => ({ name: s.name, value: s.values[at], color: s.color }))} />}
    </div>
    <DataTable head={["Date", ...series.map((s) => s.name)]} rows={labels.map((l, i) => [l, ...series.map((s) => s.values[i])])} />
  </div>;
}

export function Columns({ labels, series, name, head = "Blood group" }: { labels: string[]; series: Series[]; name: string; head?: string }) {
  const [box, W] = useWidth();
  const [at, setAt] = useState<number | null>(null);
  const steps = ticks(Math.max(0, ...series.flatMap((s) => s.values)));
  const band = (W - L - R) / labels.length;
  const thick = Math.min(24, (band * 0.7 - 2 * (series.length - 1)) / series.length);
  const y = (v: number) => H - B - (v / steps[steps.length - 1]) * (H - T - B);
  return <div className="chart-box">
    {series.length > 1 && <Legend series={series} />}
    <div className="plot" ref={box}><svg viewBox={`0 0 ${W} ${H}`} role="group" aria-label={name}>
      <Grid steps={steps} y={y} W={W} />
      {labels.map((l, i) => {
        const start = L + band * i + (band - (thick * series.length + 2 * (series.length - 1))) / 2;
        return <g key={l} tabIndex={0} role="img" aria-label={`${l}: ${series.map((s) => `${s.name} ${s.values[i]}`).join(", ")}`} className={at !== null && at !== i ? "dim" : ""}
          onPointerEnter={() => setAt(i)} onPointerLeave={() => setAt(null)} onFocus={() => setAt(i)} onBlur={() => setAt(null)}>
          <rect x={L + band * i} y={T} width={band} height={H - T - B} fill="transparent" />
          {series.map((s, j) => { const left = start + j * (thick + 2), top = y(s.values[i]), h = H - B - top, r = Math.min(4, h); return h > 0 && <path key={s.name} fill={s.color} d={`M${left},${H - B}v${-(h - r)}q0,${-r} ${r},${-r}h${thick - 2 * r}q${r},0 ${r},${r}v${h - r}z`} />; })}
          {series.length === 1 && <text className="cap" x={start + thick / 2} y={y(series[0].values[i]) - 5} textAnchor="middle">{series[0].values[i]}</text>}
          <text x={L + band * (i + 0.5)} y={H - 7} textAnchor="middle">{l}</text>
        </g>;
      })}
    </svg>{at !== null && <Tip x={(L + band * (at + 0.5)) / W} title={labels[at]} rows={series.map((s) => ({ name: s.name, value: s.values[at], color: s.color }))} />}</div>
    <DataTable head={[head, ...series.map((s) => s.name)]} rows={labels.map((l, i) => [l, ...series.map((s) => s.values[i])])} />
  </div>;
}

// The eight groups keep these colours everywhere. Order checked for colour-blind safety, including last to first.
const SLOTS = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"];
/** Share of a whole. The legend prints every value, so colour is never the only key. */
export function Donut({ items, unit, name }: { items: { label: string; value: number; note?: string }[]; unit: string; name: string }) {
  const [at, setAt] = useState<number | null>(null);
  const id = useId();
  const total = items.reduce((n, i) => n + i.value, 0);
  const radius = 60, around = 2 * Math.PI * radius;
  let used = 0;
  return <div className="donut-box">
    <svg viewBox="0 0 160 160" role="img" aria-labelledby={id}><title id={id}>{name}</title>
      <circle cx="80" cy="80" r={radius} fill="none" stroke="#eef1f5" strokeWidth="20" />
      {total > 0 && items.map((item, i) => {
        const size = (item.value / total) * around, offset = used;
        used += size;
        const gap = items.filter((x) => x.value).length > 1 ? 2 : 0;
        return size > 0 && <circle key={item.label} cx="80" cy="80" r={radius} fill="none" stroke={SLOTS[i]} strokeWidth={at === i ? 25 : 20} strokeDasharray={`${Math.max(0.5, size - gap)} ${around}`} strokeDashoffset={-offset} transform="rotate(-90 80 80)" onPointerEnter={() => setAt(i)} onPointerLeave={() => setAt(null)} />;
      })}
      <text x="80" y="80" textAnchor="middle" className="donut-value">{at === null ? total : items[at].value}</text>
      <text x="80" y="97" textAnchor="middle">{at === null ? unit : items[at].label}</text>
    </svg>
    <ul>{items.map((item, i) => <li key={item.label} onPointerEnter={() => setAt(i)} onPointerLeave={() => setAt(null)}><i style={{ background: SLOTS[i] }} /><span>{item.label}</span><b>{item.value}</b>{item.note && <em>{item.note}</em>}</li>)}</ul>
  </div>;
}
