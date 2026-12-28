// Body weight over time: one line, last point labelled, tap or hover any point to read it.
import { fmt, daysBetween } from '../core/dates.js';
import { esc } from './kit.js';

export function weightPoints(workouts) {
  const m = new Map();
  for (const w of [...workouts].sort((a, b) => a.date.localeCompare(b.date) || a.startedAt - b.startedAt)) if (w.bodyKg) m.set(w.date, w.bodyKg);
  return [...m].map(([date, kg]) => ({ date, kg }));
}

export function drawWeight(el, points) {
  const W = el.clientWidth; const H = 150; const L = 34; const R = 14; const T = 14; const B = 24;
  const lo = Math.min(...points.map((p) => p.kg)); const hi = Math.max(...points.map((p) => p.kg));
  const step = [1, 2, 5, 10, 20, 50].find((s) => (Math.ceil((hi + 0.2) / s) - Math.floor((lo - 0.2) / s)) <= 4) || 100;
  const y0 = Math.floor((lo - 0.2) / step) * step; const y1 = Math.ceil((hi + 0.2) / step) * step;
  const span = Math.max(1, daysBetween(points[0].date, points.at(-1).date));
  const X = (p) => L + (daysBetween(points[0].date, p.date) / span) * (W - L - R);
  const Y = (v) => T + (1 - (v - y0) / (y1 - y0)) * (H - T - B);
  let g = '';
  for (let v = y0; v <= y1; v += step) g += `<line x1="${L}" x2="${W - R}" y1="${Y(v)}" y2="${Y(v)}" class="grid"/><text x="${L - 8}" y="${Y(v) + 4}" text-anchor="end">${v}</text>`;
  const d = points.map((p, i) => `${i ? 'L' : 'M'}${X(p).toFixed(1)} ${Y(p.kg).toFixed(1)}`).join('');
  const last = points.at(-1);
  const short = { day: 'numeric', month: 'short' };
  el.innerHTML = `<svg width="${W}" height="${H}" role="img" aria-label="Body weight from ${points[0].kg} to ${last.kg} kg">
    ${g}<path d="${d}" class="line"/><line class="cross" y1="${T}" y2="${H - B}" visibility="hidden"/><circle class="dot" r="5" cx="${X(last)}" cy="${Y(last.kg)}"/>
    <text x="${L}" y="${H - 5}">${fmt(points[0].date, short)}</text><text x="${W - R}" y="${H - 5}" text-anchor="end">${fmt(last.date, short)}</text></svg><div class="tip" hidden></div>`;
  const tip = el.querySelector('.tip'); const dot = el.querySelector('.dot'); const cross = el.querySelector('.cross');
  const place = (p) => { dot.setAttribute('cx', X(p)); dot.setAttribute('cy', Y(p.kg)); cross.setAttribute('x1', X(p)); cross.setAttribute('x2', X(p)); };
  el.onpointermove = el.onpointerdown = (e) => {
    const x = e.clientX - el.getBoundingClientRect().left;
    const p = points.reduce((a, b) => (Math.abs(X(b) - x) < Math.abs(X(a) - x) ? b : a));
    place(p);
    cross.setAttribute('visibility', 'visible');
    tip.hidden = false;
    tip.innerHTML = `<b>${esc(p.kg)} kg</b> ${fmt(p.date, short)}`;
    tip.style.left = Math.max(0, Math.min(W - tip.offsetWidth, X(p) - tip.offsetWidth / 2)) + 'px';
  };
  el.onpointerleave = () => { tip.hidden = true; cross.setAttribute('visibility', 'hidden'); place(last); };
}
