// Attendance as a grid of dots, one per day. Filled = went. Empty ring = didn't. Yellow = today.
import { screen, go, refresh, openSheet, closeSheet } from '../ui/router.js';
import { progressHead, tabs, snack } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, present } from '../core/db.js';
import { today, fmt, parse, addDays } from '../core/dates.js';
import { weekStreak } from '../core/calc.js';
import { period, daysIn, viewMenu } from '../ui/dots.js';

let view = 'month';
let at = null;     // any day inside the period on screen; null = now
let menu = false;

function title({ from }) {
  const now = period(view, today()).from;
  if (view === 'week') return from === now ? 'This week' : `${fmt(from, { day: 'numeric', month: 'short' })} to ${fmt(addDays(from, 6), { day: 'numeric', month: 'short' })}`;
  return view === 'month' ? fmt(from, { month: 'long', year: 'numeric' }) : from.slice(0, 4);
}

/** A day with a session opens its summary; any other day asks what to do. */
function dayMenu(date) {
  const db = getDB(); const here = db.attendance.includes(date);
  if (db.workouts.some((w) => w.date === date)) { go('day', { date }); return; }
  openSheet(() => `<h2>${fmt(date, { weekday: 'long', day: 'numeric', month: 'long' })}</h2>
    <p>${here ? 'You went.' : 'Not marked present.'}</p>
    <div class="acts">${here ? '<button class="btn" data-act="log">Add a session</button><button class="link" data-act="mark">Remove attendance</button>' : '<button class="btn" data-act="mark">Mark present</button><button class="link" data-act="log">Add a session</button>'}</div>`, {
    log: () => { go('weigh', { date }); },
    mark: () => {
      change((d) => { if (here) d.attendance = d.attendance.filter((x) => x !== date); else present(d, date); });
      closeSheet(); refresh();
      snack(here ? 'Attendance removed' : 'Marked present', { canUndo: true });
    },
  });
}

/** Opens the tab on the same view the welcome screen shows. */
export const openAt = (v) => { view = v; at = null; go('attendance'); };

screen('attendance', {
  view() {
    const db = getDB(); const now = today(); const p = period(view, at || now); const end = addDays(p.from, p.size - 1);
    const days = new Set(db.attendance);
    const went = db.attendance.filter((d) => d >= p.from && d <= end).length;
    const dots = daysIn(p).map((d) => {
      const on = days.has(d);
      return `<button data-act="day" data-d="${d}" class="${on ? 'on' : ''}${d === now ? ' now' : ''}" ${d > now ? 'disabled' : ''} aria-label="${fmt(d, { day: 'numeric', month: 'long' })}, ${on ? 'went' : d > now ? 'still to come' : 'didn’t go'}" ${view === 'year' ? `title="${fmt(d, { weekday: 'short', day: 'numeric', month: 'short' })}"` : ''}><i>${view === 'year' ? '' : Number(d.slice(8))}</i></button>`;
    }).join('');
    const week = view === 'year' ? '' : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((d) => `<em>${d}</em>`).join('') + (view === 'month' ? '<span></span>'.repeat((parse(p.from).getDay() + 6) % 7) : '');
    const streak = weekStreak(db.attendance, db.settings.goal, now);
    return `<main class="screen tabbed">${progressHead(viewMenu(view, menu))}
      <div class="two"><section class="card stat"><span class="num">${went}</span>${went === 1 ? 'day' : 'days'} ${at ? 'that' : 'this'} ${view}</section><section class="card stat"><span class="num">${streak}</span>${streak === 1 ? 'week' : 'weeks'} in a row</section></div>
      <section class="card cal"><header><button class="icon" data-act="prev" aria-label="Earlier">${I.back}</button><h2>${title(p)}</h2>
        <button class="icon" data-act="next" aria-label="Later" ${end >= now ? 'disabled' : ''}>${I.next}</button></header>
        <div class="dots ${view}">${week}${dots}</div></section>
      <div class="key"><span><i class="on"></i>Went</span><span><i></i>Didn’t go</span><span><i class="now"></i>Today</span></div>
      ${db.attendance.length ? '' : '<p class="hint">Tap a dot to mark a day you went.</p>'}${tabs()}</main>`;
  },
  escape() { if (menu) { menu = false; refresh(); } },
  leave(to) { menu = false; if (to !== 'day' && to !== 'weigh') at = null; },
  actions: {
    day: (el) => dayMenu(el.dataset.d),
    menu: () => { menu = !menu; refresh(); },
    view: (el) => { view = el.dataset.v; menu = false; at = null; refresh(); },
    prev: () => { at = addDays(period(view, at || today()).from, -1); refresh(); },
    next: () => { const p = period(view, at || today()); at = addDays(p.from, p.size); if (at >= period(view, today()).from) at = null; refresh(); },
  },
});
