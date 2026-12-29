// Body weight over time: one column of dots per weigh-in, the latest highlighted. Tap or hover any column to read it.
import { fmt } from '../core/dates.js';

const COLS = 22; const ROWS = 10;
export function weightPoints(workouts) {
  const m = new Map();
  for (const w of [...workouts].sort((a, b) => a.date.localeCompare(b.date) || a.startedAt - b.startedAt)) if (w.bodyKg) m.set(w.date, w.bodyKg);
  return [...m].map(([date, kg]) => ({ date, kg }));
}
/** The weigh-ins the chart has room for. */
export const recent = (points) => points.slice(-COLS);

/** One row of dots for the small card on Today. */
export function spark(points) {
  const p = points.slice(-12); const lo = Math.min(...p.map((x) => x.kg)); const hi = Math.max(...p.map((x) => x.kg));
  return `<svg class="spark" viewBox="0 0 144 14" aria-hidden="true">${p.map((x, i) => `<circle cx="${3 + (i * 138) / Math.max(1, p.length - 1)}" cy="${hi === lo ? 7 : 11.5 - ((x.kg - lo) / (hi - lo)) * 9}" r="2.3" fill="var(--${i === p.length - 1 ? 'hi' : 'bar'})"${i === p.length - 1 ? ' stroke="var(--edge)" stroke-width="1.3"' : ''}/>`).join('')}</svg>`;
}

export function drawWeight(el, points) {
  const W = el.clientWidth; const n = points.length; const gap = Math.min(W / n, 30); const r = Math.min(3.1, gap * 0.22); const H = 124; const row = (H - 8) / ROWS;
  const lo = Math.min(...points.map((p) => p.kg)); const hi = Math.max(...points.map((p) => p.kg)); const span = Math.max(1, hi - lo); // under 1 kg apart: don't blow up the noise
  const X = (i) => (n === 1 ? r + 1 : r + 1 + (i * (W - 2 * r - 2)) / (n - 1));
  const level = (kg) => 1 + Math.round(((kg - lo) / span) * (ROWS - 1));
  el.innerHTML = `<svg width="${W}" height="${H}" role="img" aria-label="Body weight from ${points[0].kg} to ${points[n - 1].kg} kg">${points.map((p, i) => Array.from({ length: level(p.kg) + 1 }, (_, j) => `<circle class="d${j === level(p.kg) ? ' at' : ''}" data-i="${i}" cx="${X(i).toFixed(1)}" cy="${(H - 4 - j * row).toFixed(1)}" r="${r}"/>`).join('')).join('')}</svg><div class="tip" hidden></div>`;
  const tip = el.querySelector('.tip'); const heads = [...el.querySelectorAll('.at')];
  const pick = (i) => heads.forEach((h, k) => h.classList.toggle('sel', k === i));
  pick(n - 1);
  el.onpointermove = el.onpointerdown = (e) => {
    const x = e.clientX - el.getBoundingClientRect().left;
    const i = points.reduce((a, _, k) => (Math.abs(X(k) - x) < Math.abs(X(a) - x) ? k : a), 0);
    pick(i); tip.hidden = false;
    tip.textContent = `${points[i].kg} kg, ${fmt(points[i].date, { day: 'numeric', month: 'short' })}`;
    tip.style.left = `${Math.max(0, Math.min(W - tip.offsetWidth, X(i) - tip.offsetWidth / 2))}px`;
  };
  el.onpointerleave = () => { tip.hidden = true; pick(n - 1); };
}
