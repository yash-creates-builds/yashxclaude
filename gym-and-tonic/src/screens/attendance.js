// Attendance as a grid of dots, one per day. Black = went. Empty ring = didn't.
import { screen, go, refresh, openSheet, closeSheet } from '../ui/router.js';
import { head, tabs, plural, snack, esc } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, present } from '../core/db.js';
import { today, fmt, parse, addDays, addMonths, daysBetween, weekStart } from '../core/dates.js';
import { weekStreak, setCount } from '../core/calc.js';
import { startWorkout } from './start.js';
import { names } from './today.js';

const VIEWS = { week: 'Week', month: 'Month', year: 'Year' };
let view = 'year';
let at = null;     // any day inside the period on screen; null = now
let menu = false;

/** First day and length of the period that holds `d`. */
function period(d) {
  if (view === 'week') return { from: weekStart(d), size: 7 };
  const from = view === 'month' ? d.slice(0, 7) + '-01' : d.slice(0, 4) + '-01-01';
  return { from, size: daysBetween(from, addMonths(from, view === 'month' ? 1 : 12)) };
}
function title({ from }) {
  const now = period(today()).from;
  if (view === 'week') return from === now ? 'This week' : `${fmt(from, { day: 'numeric', month: 'short' })} to ${fmt(addDays(from, 6), { day: 'numeric', month: 'short' })}`;
  return view === 'month' ? fmt(from, { month: 'long', year: 'numeric' }) : from.slice(0, 4);
}

function dayMenu(date) {
  const db = getDB(); const here = db.attendance.includes(date); const ws = db.workouts.filter((w) => w.date === date);
  openSheet(() => `<h2>${fmt(date, { weekday: 'long', day: 'numeric', month: 'long' })}</h2>
    <p>${here ? 'You went to the gym.' : 'Not marked present.'}</p>
    ${ws.map((w) => `<button class="row" data-act="open" data-id="${w.id}"><span class="grow"><b>Workout</b><small>${esc(names(w))}</small></span><span class="side">${plural(setCount(w), 'set')}</span></button>`).join('')}
    <div class="acts">${here ? (ws.length ? '' : '<button class="btn quiet" data-act="mark">Remove attendance</button>') : '<button class="btn main" data-act="mark">Mark present</button>'}
      <button class="btn quiet" data-act="log">Add ${ws.length ? 'another' : 'a'} workout</button></div>`, {
    open: (el) => go('workout', { id: el.dataset.id }),
    log: () => { closeSheet(); startWorkout(date); },
    mark: () => {
      change((d) => { if (here) d.attendance = d.attendance.filter((x) => x !== date); else present(d, date); });
      closeSheet(); refresh();
      snack(here ? 'Attendance removed' : 'Marked present', { canUndo: true });
    },
  });
}

screen('attendance', {
  view() {
    const db = getDB(); const now = today(); const p = period(at || now); const end = addDays(p.from, p.size - 1);
    const days = new Set(db.attendance);
    const went = db.attendance.filter((d) => d >= p.from && d <= end).length;
    const dots = Array.from({ length: p.size }, (_, i) => {
      const d = addDays(p.from, i); const on = days.has(d);
      return `<button data-act="day" data-d="${d}" class="${on ? 'on' : ''}${d === now ? ' now' : ''}" ${d > now ? 'disabled' : ''} aria-label="${fmt(d, { day: 'numeric', month: 'long' })}, ${on ? 'went' : d > now ? 'still to come' : 'didn’t go'}"><i>${view === 'year' ? '' : Number(d.slice(8))}</i></button>`;
    }).join('');
    const week = view === 'year' ? '' : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((d) => `<em>${d}</em>`).join('') + (view === 'month' ? '<span></span>'.repeat((parse(p.from).getDay() + 6) % 7) : '');
    const streak = weekStreak(db.attendance, db.settings.goal, now);
    return `<main class="screen">${head('Attendance', `<div class="pick"><button class="pill" data-act="menu" aria-expanded="${menu}">${VIEWS[view]}${I.down}</button>
        ${menu ? `<div class="veil" data-act="menu"></div><div class="pop">${Object.entries(VIEWS).map(([k, v]) => `<button data-act="view" data-v="${k}" aria-pressed="${k === view}">${I.cal}${v}</button>`).join('')}</div>` : ''}</div>`)}
      <section class="dots-card"><header><button class="icon" data-act="prev" aria-label="Earlier">${I.back}</button><h2>${title(p)}</h2>
        <button class="icon" data-act="next" aria-label="Later" ${end >= now ? 'disabled' : ''}>${I.next}</button></header>
        <div class="dots ${view}">${week}${dots}</div></section>
      <section class="figures"><p><strong>${went}</strong>${went === 1 ? 'day' : 'days'} ${at ? 'that' : 'this'} ${view}</p><p><strong>${streak}</strong>good ${streak === 1 ? 'week' : 'weeks'} in a row</p><p><strong>${db.attendance.length}</strong>days in total</p></section>
      <p class="hint">A filled dot is a day you went. Tap any dot to change it. A good week means ${plural(db.settings.goal, 'gym day')} or more.</p>${tabs()}</main>`;
  },
  leave() { menu = false; at = null; },
  actions: {
    day: (el) => dayMenu(el.dataset.d),
    menu: () => { menu = !menu; refresh(); },
    view: (el) => { view = el.dataset.v; menu = false; at = null; refresh(); },
    prev: () => { at = addDays(period(at || today()).from, -1); refresh(); },
    next: () => { const p = period(at || today()); at = addDays(p.from, p.size); if (at >= period(today()).from) at = null; refresh(); },
  },
});
