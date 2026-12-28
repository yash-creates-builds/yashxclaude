import { screen, go, refresh } from '../ui/router.js';
import { tabs, esc, plural, snack } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { barbell } from '../ui/bar.js';
import { getDB, running, sorted, change, present, exercise } from '../core/db.js';
import { today, fmt, daysBetween } from '../core/dates.js';
import { weekCount, weekStreak, membership, setCount } from '../core/calc.js';
import { totals } from '../core/goal.js';
import { startWorkout } from './start.js';

function foodLine(db) {
  const row = (to, ic, title, sub) => `<button class="row fee" data-act="${to}" data-to="food"><span class="chip">${ic}</span><span class="grow"><b>${title}</b><small>${sub}</small></span>${I.next}</button>`;
  if (!db.profile) return row('goal', I.aim, 'Set your goal', 'Get your daily calories and protein');
  const t = totals(db.food.filter((x) => x.date === today())); const g = db.profile.target; const left = g.kcal - t.kcal;
  return row('tab', I.food, left >= 0 ? `${left.toLocaleString('en-IN')} kcal left today` : `${(-left).toLocaleString('en-IN')} kcal over today`, `Protein ${t.p} of ${g.p} g`);
}

/** One line about the membership, or '' when there is nothing to say. */
function feeLine(db) {
  const m = membership(db.payments, today());
  const go = (cls, title, sub) => `<button class="row fee ${cls}" data-act="tab" data-to="payments"><span class="chip">${I.pay}</span><span class="grow"><b>${title}</b><small>${sub}</small></span>${I.next}</button>`;
  if (m.state === 'none') return go('', 'Add your gym fee', 'I’ll tell you before it runs out');
  if (m.state === 'expired') return go('late', 'Membership has ended', `It ended on ${fmt(m.until)}`);
  if (m.state === 'soon') return go('soon', m.left ? `Fee due in ${plural(m.left, 'day')}` : 'Last day of your membership', `Paid until ${fmt(m.until)}`);
  if (m.state === 'upcoming') return go('', `Membership starts ${fmt(m.from)}`, `Paid until ${fmt(m.until)}`);
  return go('', `${plural(m.left, 'day')} left`, `Paid until ${fmt(m.until)}`);
}

export const names = (w) => (w.exercises.length ? w.exercises.map((e) => exercise(e.exId).name).join(', ') : 'No exercises added');
export function ago(date) {
  const n = daysBetween(date, today());
  return n === 0 ? 'Today' : n === 1 ? 'Yesterday' : fmt(date, { weekday: 'short', day: 'numeric', month: 'short' });
}
export const workoutRow = (w) => `<button class="row" data-act="open" data-id="${w.id}"><span class="grow"><b>${ago(w.date)}</b><small>${esc(names(w))}</small></span>
  <span class="side">${plural(setCount(w), 'set')}${w.bodyKg ? `<small>${w.bodyKg} kg</small>` : ''}</span></button>`;

screen('today', {
  view() {
    const db = getDB(); const now = today(); const { goal } = db.settings;
    const n = weekCount(db.attendance, now); const run = running(); const here = db.attendance.includes(now);
    const streak = weekStreak(db.attendance, goal, now);
    const last = sorted().find((w) => w !== run);
    return `<main class="screen flush">
      <section class="hero">
        <div class="bar"><span class="brand">Gym and Tonic</span><button class="icon" data-act="settings" aria-label="Settings">${I.gear}</button></div>
        <h1>${n >= goal ? 'Bar’s full this week' : n ? `${plural(goal - n, 'more day')} to fill the bar` : 'Load the bar'}</h1>
        ${barbell(n, goal)}
        <p>${fmt(now, { weekday: 'long', day: 'numeric', month: 'long' })}. ${n} of ${goal} days this week${streak > 1 ? `, ${streak} good weeks in a row` : ''}</p>
        ${run ? `<button class="btn main big" data-act="open" data-id="${run.id}">Continue workout</button>` : '<button class="btn main big" data-act="begin">Start workout</button>'}
        ${here ? `<p class="here">${I.check} You’re marked present today</p>` : '<button class="btn ghost" data-act="here">Just mark me present</button>'}
      </section>
      <section class="pad">${foodLine(db)}${feeLine(db)}
        ${last ? `<h2>Last workout</h2>${workoutRow(last)}` : ''}</section>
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
