import { screen, go, refresh } from '../ui/router.js';
import { tabs, esc, plural, snack } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { barbell } from '../ui/bar.js';
import { getDB, running, change, present, exercise } from '../core/db.js';
import { today, fmt, daysBetween } from '../core/dates.js';
import { weekCount, membership } from '../core/calc.js';
import { totals } from '../core/goal.js';
import { startWorkout } from './start.js';

const line = (to, title, side, cls = '', screen = to) => `<button class="row line ${cls}" data-act="${screen === to ? 'tab' : 'goal'}" data-to="${to}"><span class="grow">${title}</span><span>${side}</span>${I.next}</button>`;
function foodLine(db) {
  if (!db.profile) return line('food', 'Food', 'Set your goal', '', 'goal');
  const left = db.profile.target.kcal - totals(db.food.filter((x) => x.date === today())).kcal;
  return line('food', 'Food', `${Math.abs(left).toLocaleString('en-IN')} kcal ${left >= 0 ? 'left' : 'over'}`);
}

/** The gym fee, only when there is something to do about it. */
function feeLine(db) {
  const m = membership(db.payments, today());
  if (m.state === 'expired') return line('payments', 'Gym fee', `Ended ${fmt(m.until, { day: 'numeric', month: 'short' })}`, 'due');
  if (m.state === 'soon') return line('payments', 'Gym fee', m.left ? `Due in ${plural(m.left, 'day')}` : 'Due today', 'due');
  return '';
}

export const names = (w) => (w.exercises.length ? w.exercises.map((e) => exercise(e.exId).name).join(', ') : 'No exercises added');
export function ago(date) {
  const n = daysBetween(date, today());
  return n === 0 ? 'Today' : n === 1 ? 'Yesterday' : fmt(date, { weekday: 'short', day: 'numeric', month: 'short' });
}
export const workoutRow = (w) => `<button class="row" data-act="open" data-id="${w.id}"><span class="grow"><b>${ago(w.date)}</b><small>${esc(names(w))}</small></span></button>`;

screen('today', {
  view() {
    const db = getDB(); const now = today(); const { goal } = db.settings;
    const n = weekCount(db.attendance, now); const run = running(); const here = db.attendance.includes(now);
    return `<main class="screen flush">
      <section class="hero">
        <div class="bar"><span class="brand">Gym and Tonic</span><button class="icon" data-act="settings" aria-label="Settings">${I.gear}</button></div>
        <h1>${n >= goal ? 'Bar’s full this week' : n ? `${plural(goal - n, 'more day')} to fill the bar` : 'Load the bar'}</h1>
        ${barbell(n, goal)}
        ${run ? `<button class="btn main big" data-act="open" data-id="${run.id}">Continue workout</button>` : '<button class="btn main big" data-act="begin">Start workout</button>'}
        ${here ? `<p class="here">${I.check} Present today</p>` : '<button class="btn ghost" data-act="here">Mark me present</button>'}
      </section>
      <section class="pad">${foodLine(db)}${feeLine(db)}</section>
      ${tabs()}</main>`;
  },
  actions: {
    begin: () => startWorkout(),
    here: () => { change((d) => present(d, today())); refresh(); snack('Marked present', { canUndo: true }); },
    open: (el) => go('workout', { id: el.dataset.id }),
    goal: () => go('goal'),
    settings: () => go('settings'),
  },
});
