import { screen, go, refresh, openSheet, closeSheet } from '../ui/router.js';
import { head, tabs, plural, snack, esc } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, present } from '../core/db.js';
import { today, fmt, parse, shiftMonth } from '../core/dates.js';
import { weekStreak, setCount } from '../core/calc.js';
import { startWorkout } from './start.js';
import { names } from './today.js';

let month = null;
function dayMenu(date) {
  const db = getDB(); const here = db.attendance.includes(date); const ws = db.workouts.filter((w) => w.date === date);
  openSheet(() => `<h2>${fmt(date, { weekday: 'long', day: 'numeric', month: 'long' })}</h2>
    ${ws.map((w) => `<button class="row" data-act="open" data-id="${w.id}"><span class="grow"><b>Workout</b><small>${esc(names(w))}</small></span><span class="side">${plural(setCount(w), 'set')}</span></button>`).join('')}
    <div class="acts">${here ? (ws.length ? '' : '<button class="btn quiet" data-act="mark">Remove attendance</button>') : '<button class="btn dark" data-act="mark">Mark present</button>'}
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
    const db = getDB(); const now = today(); const m = month || now.slice(0, 7);
    const days = new Set(db.attendance);
    const first = parse(m + '-01'); const size = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
    const inMonth = db.attendance.filter((d) => d.startsWith(m)).length;
    const cells = Array.from({ length: size }, (_, i) => {
      const d = `${m}-${String(i + 1).padStart(2, '0')}`; const on = days.has(d);
      return `<button data-act="day" data-d="${d}" class="${on ? 'on' : ''}${d === now ? ' now' : ''}" ${d > now ? 'disabled' : ''} aria-label="${fmt(d, { day: 'numeric', month: 'long' })}${on ? ', present' : ''}">${i + 1}</button>`;
    }).join('');
    const streak = weekStreak(db.attendance, db.settings.goal, now);
    return `<main class="screen">${head('Attendance')}
      <section class="figures"><p><strong>${inMonth}</strong>${inMonth === 1 ? 'day' : 'days'} in ${fmt(m + '-01', { month: 'long' })}</p><p><strong>${streak}</strong>good ${streak === 1 ? 'week' : 'weeks'} in a row</p><p><strong>${db.attendance.length}</strong>days in total</p></section>
      <section class="cal"><header><button class="icon" data-act="prev" aria-label="Previous month">${I.back}</button><h2>${fmt(m + '-01', { month: 'long', year: 'numeric' })}</h2>
        <button class="icon" data-act="next" aria-label="Next month" ${m >= now.slice(0, 7) ? 'disabled' : ''}>${I.next}</button></header>
        <div class="grid7">${['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((d) => `<i>${d}</i>`).join('')}${'<span></span>'.repeat((first.getDay() + 6) % 7)}${cells}</div></section>
      <p class="hint">Missed marking a day? Tap it. A good week means ${plural(db.settings.goal, 'gym day')} or more.</p>${tabs()}</main>`;
  },
  actions: {
    day: (el) => dayMenu(el.dataset.d),
    prev: () => { month = shiftMonth(month || today().slice(0, 7), -1); refresh(); },
    next: () => { month = shiftMonth(month || today().slice(0, 7), 1); if (month === today().slice(0, 7)) month = null; refresh(); },
  },
});
