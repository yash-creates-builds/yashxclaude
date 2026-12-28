import { screen, go } from '../ui/router.js';
import { head, tabs } from '../ui/kit.js';
import { sorted, getDB } from '../core/db.js';
import { fmt } from '../core/dates.js';
import { weightPoints, drawWeight } from '../ui/weight-chart.js';
import { workoutRow } from './today.js';
import { startWorkout } from './start.js';

let shown = 40;
let ro = null;
screen('workouts', {
  view() {
    const all = sorted(); const pts = weightPoints(getDB().workouts);
    if (!all.length) return `<main class="screen">${head('Workouts')}<div class="empty"><b>No workouts yet</b><p>Each workout you do is saved here, with your sets and body weight.</p><button class="btn main" data-act="begin">Start workout</button></div>${tabs()}</main>`;
    const diff = pts.length > 1 ? Math.round((pts.at(-1).kg - pts[0].kg) * 10) / 10 : 0;
    let month = '';
    return `<main class="screen">${head('Workouts')}
      ${pts.length ? `<section class="weight"><h2>Body weight</h2><p><strong>${pts.at(-1).kg}</strong> kg ${pts.length > 1 ? `<small>${diff === 0 ? 'Same as' : diff > 0 ? `Up ${diff} kg since` : `Down ${-diff} kg since`} ${fmt(pts[0].date, { day: 'numeric', month: 'short' })}</small>` : ''}</p>${pts.length > 1 ? '<div class="chart"></div>' : ''}</section>` : ''}
      ${all.slice(0, shown).map((w) => { const m = fmt(w.date, { month: 'long', year: 'numeric' }); const h = m === month ? '' : `<h2>${m}</h2>`; month = m; return h + workoutRow(w); }).join('')}
      ${all.length > shown ? '<button class="btn quiet" data-act="more">Show older</button>' : ''}${tabs()}</main>`;
  },
  after() {
    ro?.disconnect();
    const el = document.querySelector('.chart');
    if (!el) return;
    let w = 0;
    ro = new ResizeObserver(() => { if (el.clientWidth !== w) { w = el.clientWidth; drawWeight(el, weightPoints(getDB().workouts)); } });
    ro.observe(el);
  },
  actions: { open: (el) => go('workout', { id: el.dataset.id }), begin: () => startWorkout(), more: () => { shown += 40; go('workouts'); } },
});
