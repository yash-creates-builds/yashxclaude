import { screen, go, refresh } from '../ui/router.js';
import { progressHead, tabs, label } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { sorted, getDB } from '../core/db.js';
import { fmt } from '../core/dates.js';
import { weightPoints, recent, drawWeight } from '../ui/weight-chart.js';
import { workoutRow } from './workout.js';
import { toGo } from './goals.js';

let shown = 12;
let ro = null;
screen('workouts', {
  view() {
    const all = sorted(); const pts = recent(weightPoints(getDB().workouts));
    if (!all.length) return `<main class="screen tabbed">${progressHead()}<section class="card empty"><h2>No workouts yet</h2><p>They’ll show up here.</p></section><button class="btn" data-act="begin">Start session</button>${tabs()}</main>`;
    const now = pts.at(-1)?.kg; const diff = pts.length > 1 ? Math.round((now - pts[0].kg) * 10) / 10 : 0; const goal = getDB().profile?.goalKg;
    const right = goal && now !== undefined ? toGo(now, goal) : pts.length > 1 ? (diff === 0 ? 'No change' : diff > 0 ? `Up ${diff} kg` : `Down ${-diff} kg`) : '';
    const day = (d) => fmt(d, { day: 'numeric', month: 'short' });
    const months = new Map();
    for (const w of all.slice(0, shown)) { const m = fmt(w.date, { month: 'long', year: 'numeric' }); months.set(m, [...(months.get(m) || []), w]); }
    return `<main class="screen tabbed">${progressHead()}
      ${pts.length ? `<section class="card">${label(I.scale, 'Body weight', right)}<div class="big"><span class="num">${now}</span>kg</div>${pts.length > 1 ? `<div class="chart"></div><div class="ends"><span>${day(pts[0].date)}</span><span>${day(pts.at(-1).date)}</span></div>` : ''}</section>` : ''}
      ${[...months].map(([m, ws]) => `<h2 class="month">${m}</h2><section class="card list">${ws.map(workoutRow).join('')}</section>`).join('')}
      ${all.length > shown ? '<button class="link" data-act="more">Show older</button>' : ''}${tabs()}</main>`;
  },
  after() {
    ro?.disconnect();
    const el = document.querySelector('.chart');
    if (!el) return;
    let w = 0;
    ro = new ResizeObserver(() => { if (el.clientWidth !== w) { w = el.clientWidth; drawWeight(el, recent(weightPoints(getDB().workouts))); } });
    ro.observe(el);
  },
  actions: { open: (el) => go('day', { date: el.dataset.d }), begin: () => go('weigh'), more: () => { shown += 40; refresh(); } },
});
