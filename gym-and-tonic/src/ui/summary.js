// What happened in one session: the numbers, then every set. Shown when it ends and whenever that day is opened again.
import { esc } from './kit.js';
import { I } from './icons.js';
import { exercise } from '../core/db.js';

const fig = (n, one) => `<div><span class="num">${n}</span><p>${one}${n === 1 ? '' : 's'}</p></div>`;
export function summary(w) {
  const list = w.exercises.map((e) => ({ ...exercise(e.exId), sets: e.sets.filter((s) => s.n || s.kg) }));
  const reps = list.filter((x) => x.unit === 'reps').reduce((t, x) => t + x.sets.reduce((s, y) => s + (y.n || 0), 0), 0);
  const figs = list.length ? [fig(list.length, 'exercise'), fig(list.reduce((t, x) => t + x.sets.length, 0), 'set'), ...(reps ? [fig(reps, 'rep')] : [])] : w.minutes ? [fig(w.minutes, 'minute')] : [];
  const tile = (s, unit) => (s.kg ? `<span>${s.kg} kg<small>${s.n ?? '–'} ${unit}</small></span>` : `<span>${s.n ?? '–'}<small>${unit}</small></span>`);
  return `<section class="card sum"><div class="label">${I.bolt}<span class="grow">${esc(w.activity || 'Workout')}</span>${{ alone: 'Alone', trainer: 'With trainer' }[w.who] || ''}</div>
    ${figs.length ? `<div class="three">${figs.join('')}</div>` : '<p class="hint">No exercises added.</p>'}
    ${list.map((x) => `<hr><h3>${esc(x.name)}</h3><div class="tiles">${x.sets.map((s) => tile(s, x.unit)).join('')}</div>`).join('')}
    ${w.bodyKg ? `<hr><div class="label">${I.scale}<span class="grow">Body weight</span><b>${w.bodyKg} kg</b></div>` : ''}</section>`;
}
