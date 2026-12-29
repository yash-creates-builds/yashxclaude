// One day you trained: the same summary you saw when it ended.
import { screen, go, refresh } from '../ui/router.js';
import { stepHead, question, snack } from '../ui/kit.js';
import { summary } from '../ui/summary.js';
import { getDB, change } from '../core/db.js';
import { fmt } from '../core/dates.js';

screen('day', {
  view({ date }) {
    const db = getDB(); const here = db.attendance.includes(date);
    const ws = db.workouts.filter((w) => w.date === date).sort((a, b) => a.startedAt - b.startedAt);
    return `<main class="screen">${stepHead(date)}${question(fmt(date, { weekday: 'long' }), fmt(date, { day: 'numeric', month: 'long', year: 'numeric' }))}
      ${ws.map((w) => `${summary(w)}${ws.length > 1 ? `<button class="soft" data-act="open" data-id="${w.id}">Change this workout</button>` : ''}`).join('') || `<p class="hint">${here ? 'You went. No session was logged.' : 'Not marked present.'}</p>`}
      <span class="grow"></span><button class="link" data-act="log">Add ${ws.length ? 'another' : 'a'} session</button>
      ${ws.length ? '' : here ? '<button class="link" data-act="unmark">Remove attendance</button>' : ''}
      ${ws.length === 1 ? `<button class="soft" data-act="open" data-id="${ws[0].id}">Change this workout</button>` : ''}</main>`;
  },
  actions: {
    open: (el) => go('workout', { id: el.dataset.id }),
    log: () => go('weigh', { date: history.state.params.date }),
    unmark: () => { const { date } = history.state.params; change((d) => { d.attendance = d.attendance.filter((x) => x !== date); }); refresh(); snack('Attendance removed', { canUndo: true }); },
  },
});
