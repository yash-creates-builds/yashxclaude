// The dot calendar: one dot per day, for a week, a month or a year.
import { today, addDays, addMonths, daysBetween, weekStart, fmt } from '../core/dates.js';
import { I } from './icons.js';

export const VIEWS = { year: 'Year', month: 'Month', week: 'Week' };

/** First day and length of the week, month or year that holds `d`. */
export function period(view, d) {
  if (view === 'week') return { from: weekStart(d), size: 7 };
  const from = view === 'month' ? d.slice(0, 7) + '-01' : d.slice(0, 4) + '-01-01';
  return { from, size: daysBetween(from, addMonths(from, view === 'month' ? 1 : 12)) };
}
export const daysIn = ({ from, size }) => Array.from({ length: size }, (_, i) => addDays(from, i));

export const viewMenu = (view, open) => `<div class="pick"><button data-act="menu" aria-expanded="${open}">${VIEWS[view]}${I.down}</button>
  ${open ? `<div class="veil" data-act="menu"></div><div class="pop">${Object.entries(VIEWS).map(([k, v]) => `<button data-act="view" data-v="${k}" aria-pressed="${k === view}">${v}</button>`).join('')}</div>` : ''}</div>`;

/** The card on Today: plain dots, sized to fill whatever room the screen has. */
export function dotCard(view, attended) {
  const days = daysIn(period(view, today())); const went = new Set(attended);
  const n = days.filter((d) => went.has(d)).length;
  return `<button class="grid ${view}" data-act="progress" aria-label="${n} ${n === 1 ? 'day' : 'days'} attended this ${view}. Open attendance">${days.map((d) => `<i class="${went.has(d) ? 'on' : ''}${d === today() ? ' now' : ''}" title="${fmt(d, { weekday: 'short', day: 'numeric', month: 'short' })}"></i>`).join('')}</button>`;
}
export function fitDots(box) {
  const g = box.querySelector('.grid'); const n = g.children.length;
  const W = Math.min(box.clientWidth, 380); const H = box.clientHeight;
  const small = n > 31;
  let cols = small ? 15 : 7;
  const pitch = (c) => Math.min(W / c, H / Math.ceil(n / c), small ? 20.5 : 46);
  if (small) for (let c = 16; c <= 31; c++) if (pitch(c) > pitch(cols) + 0.4) cols = c;
  const p = pitch(cols);
  g.style.gridTemplateColumns = `repeat(${cols}, ${p}px)`;
  g.style.gridAutoRows = `${p}px`;
}
