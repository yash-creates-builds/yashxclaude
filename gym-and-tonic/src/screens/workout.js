// One session: the open exercise with its sets, the other exercises below it.
import { screen, go, back, refresh, openSheet, closeSheet, S } from '../ui/router.js';
import { esc, num, snack, ask, plural, stepHead, stepper, question } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, workout, exercise, change, uid, addCustom, isRunning } from '../core/db.js';
import { parseWorkout, exactExercise } from '../core/parse.js';
import { startSets, leastSets, least, stepOf, MIN_SETS, MIN_REPS } from '../core/sets.js';
import { lastTime, isBest, setsText } from '../core/calc.js';
import { fmt, today, daysBetween } from '../core/dates.js';
import { withWho, saved, minStep } from './start.js';

const W = () => workout(S.route.params.id);
const E = (w = W()) => w?.exercises.find((e) => e.id === S.route.params.ex) || w?.exercises.at(-1);

export const names = (w) => (w.exercises.length ? w.exercises.map((e) => exercise(e.exId).name).join(', ') : w.minutes ? `${w.minutes} min` : 'No exercises added');
export function ago(date) {
  const n = daysBetween(date, today());
  return n === 0 ? 'Today' : n === 1 ? 'Yesterday' : fmt(date, { weekday: 'short', day: 'numeric', month: 'short' });
}
export const workoutRow = (w) => `<button class="row" data-act="open" data-d="${w.date}"><span class="grow"><b>${ago(w.date)}</b><small>${w.minutes && w.activity ? `${esc(w.activity)}, ` : ''}${esc(names(w))}</small></span>${I.open}</button>`;

/**
 * Adds what you typed or said. `get` returns the session, made only when there is something to put in it.
 * A typed name is kept exactly as typed, unless it is a known exercise.
 */
export function addExercises(text, spoken, get) {
  const custom = getDB().custom;
  const known = exactExercise(text, custom);
  const plain = !spoken && !/\d/.test(text);
  const name = text.trim().replace(/\s+/g, ' ').slice(0, 40);
  if (plain && !/[\p{L}]{2}/u.test(name)) return { error: 'Type the exercise’s name.' };
  const found = known ? [{ ex: known, sets: [] }] : plain ? [{ newName: name[0].toUpperCase() + name.slice(1), sets: [] }] : parseWorkout(text, custom);
  if (!found.length || (!found[0].ex && !found[0].newName)) return { error: 'Which exercise? Add its name too.' };
  const w = get();
  let raised = false; let last = null;
  change((d) => {
    for (const f of found) {
      const x = f.ex || addCustom(d, f.newName);
      const s = startSets(f.sets, x.unit); raised ||= s.raised;
      const e = { id: uid(), exId: x.id, sets: s.sets };
      w.exercises.push(e); last = e.id;
    }
  }, { undoable: false });
  return { last, note: raised ? `Raised to at least ${MIN_SETS} sets of ${MIN_REPS} reps.` : found.length > 1 ? `Added ${plural(found.length, 'exercise')}` : '' };
}

/* ---------------------------------------------------------------- the open exercise */
function strip(e) {
  const most = Math.max(30, e.sets.reduce((t, s) => t + (s.n || 0), 0));
  return `<div class="strip" aria-hidden="true">${e.sets.map((s) => `<i style="width:${((s.n || 0) / most) * 90}%"></i>`).join('')}<u></u></div>`;
}
function sets(e, w, top) {
  const x = exercise(e.exId); const before = lastTime(getDB().workouts, e.exId, w); const reps = x.unit === 'reps';
  return `<section class="card exercise">${top}<div class="name"><h1>${esc(x.name)}</h1><button class="icon" data-act="del-ex" aria-label="Remove ${esc(x.name)}">${I.bin}</button></div>
    ${before ? `<p class="before">${ago(before.date)}: ${esc(setsText(before.sets, x.unit))}</p>` : ''}<span class="best" ${isBest(getDB().workouts, e.exId, w) ? '' : 'hidden'}>New best</span>
    <div class="big"><span class="num">${e.sets.reduce((t, s) => t + (s.n || 0), 0)}</span>${x.unit}</div>${strip(e)}</section>
    ${e.sets.map((s, i) => `<div class="card set"><span>${i + 1}</span>${reps ? `<label><input inputmode="decimal" autocomplete="off" maxlength="6" data-input="kg" data-change="fill" data-i="${i}" value="${s.kg ?? ''}" placeholder="${(before?.sets[i] || before?.sets.at(-1))?.kg ?? '0'}" aria-label="Set ${i + 1}, weight in kg">kg</label>` : ''}
      <div class="count"><button data-act="fewer" data-i="${i}" ${(s.n ?? 0) <= least(x.unit) ? 'disabled' : ''} aria-label="Set ${i + 1}, less">${I.minus}</button><span aria-live="polite"><b class="num">${s.n ?? '–'}</b>${x.unit}</span><button data-act="extra" data-i="${i}" aria-label="Set ${i + 1}, more">${I.plus}</button></div></div>`).join('')}
    <div class="addrow"><button data-act="add-set">Add set</button><button data-act="del-set" ${e.sets.length > leastSets(x.unit) ? '' : 'disabled'}>Remove last</button></div>`;
}
const other = (e) => { const x = exercise(e.exId); return `<button class="row" data-act="show" data-e="${e.id}"><span class="grow"><b>${esc(x.name)}</b><small>${esc(setsText(e.sets, x.unit))}</small></span>${I.open}</button>`; };
const update = (fn, opt) => { change(fn, opt); refresh(); };

function weighSheet() {
  const w = W(); const field = () => document.getElementById('w-kg');
  const step = (d) => { field().value = Math.min(400, Math.max(20, (num(field().value) ?? 70) + d)).toFixed(1); };
  openSheet(() => `<form data-submit="ok"><h2>${w.date === today() ? 'Your weight today' : 'Your weight that day'}</h2>${stepper({ id: 'w-kg', value: w.bodyKg?.toFixed(1), unit: 'kg', label: 'weight', hint: '00.0', size: '' })}<button class="btn">Save</button></form>`, {
    less: () => step(-0.5), more: () => step(0.5),
    ok: () => { const v = num(field().value); if (!(v >= 20 && v <= 400)) { field().closest('label').classList.add('wrong'); field().focus(); return; } closeSheet(); update(() => { w.bodyKg = v; }); },
  });
}

screen('workout', {
  view({ id }) {
    const w = workout(id);
    if (!w) return `<main class="screen">${stepHead(today())}${question('Not found', 'This session was deleted.')}</main>`;
    const e = E(w); const on = isRunning(w);
    const top = `<p class="over">${on ? '' : `${ago(w.date)}, `}${esc(withWho(w))}${withWho(w) ? ', ' : ''}<button class="inline" data-act="weigh">${w.bodyKg ? `${w.bodyKg} kg` : 'add weight'}</button></p>`;
    const sport = w.minutes !== null && !w.exercises.length;
    return `<main class="screen">${stepHead(w.date)}
      ${sport ? `${question(esc(w.activity || 'Session'))}${top}${stepper({ id: 'min', value: w.minutes, unit: 'min', label: 'time' })}` : e ? sets(e, w, top) : `${question('No exercises yet')}${top}`}
      ${w.exercises.length > 1 ? `<section class="card list">${w.exercises.filter((x) => x !== e).map(other).join('')}</section>` : ''}
      <span class="grow"></span>${sport ? '' : `<button class="link" data-act="another">Add ${e ? 'another' : 'an'} exercise</button>`}
      ${on ? '<button class="btn" data-act="finish">Finish</button>' : `<button class="link" data-act="del">Delete session</button><button class="btn" data-act="${sport ? 'minutes' : 'back'}">${sport ? 'Save' : 'Done'}</button>`}</main>`;
  },
  actions: {
    weigh: weighSheet,
    kg: (el) => { const e = E(); change(() => { e.sets[+el.dataset.i].kg = num(el.value); }, { undoable: false }); document.querySelector('.best').hidden = !isBest(getDB().workouts, e.exId, W()); },
    // the weight you typed also fills the empty sets below it
    fill: (el) => {
      const e = E(); const i = +el.dataset.i; const { kg } = e.sets[i];
      if (kg === null) return;
      change(() => { for (const s of e.sets.slice(i + 1)) s.kg ??= kg; }, { undoable: false });
      for (const f of document.querySelectorAll('.set input')) f.value = e.sets[+f.dataset.i].kg ?? '';
    },
    fewer: (el) => { const e = E(); const u = exercise(e.exId).unit; const s = e.sets[+el.dataset.i]; update(() => { s.n = Math.max(least(u), s.n - stepOf(u)); }, { undoable: false }); },
    extra: (el) => { const e = E(); const u = exercise(e.exId).unit; const s = e.sets[+el.dataset.i]; update(() => { s.n = s.n === null ? least(u) : Math.min(999, s.n + stepOf(u)); }, { undoable: false }); },
    'add-set': () => { const e = E(); if (e.sets.length < 20) update(() => e.sets.push({ ...(e.sets.at(-1) || { n: MIN_REPS, kg: null }) }), { undoable: false }); },
    'del-set': () => { const e = E(); update(() => e.sets.pop(), { undoable: false }); },
    'del-ex': () => { const w = W(); const e = E(w); update(() => { w.exercises = w.exercises.filter((x) => x !== e); }); snack(`${exercise(e.exId).name} removed`, { canUndo: true }); },
    show: (el) => { S.route.params.ex = el.dataset.e; history.replaceState(S.route, ''); refresh(); scrollTo(0, 0); },
    another: () => go('exercise', { id: W().id }),
    finish: () => { const w = W(); change(() => { w.endedAt = Date.now(); }); saved(w); },
    less: () => minStep('min', -5), more: () => minStep('min', 5),
    minutes: () => { const v = Math.round(num(document.getElementById('min').value) || 0); if (v < 1 || v > 1440) { document.getElementById('min').focus(); return; } change(() => { W().minutes = v; }); back(); setTimeout(() => snack('Saved', { canUndo: true }), 60); },
    del: () => { const { id } = W(); ask({ title: 'Delete this session?', text: 'The day stays marked present. Tap its dot in Progress to change that.', yes: 'Delete session', onYes: () => { change((d) => { d.workouts = d.workouts.filter((x) => x.id !== id); }); back(); setTimeout(() => snack('Session deleted', { canUndo: true }), 60); } }); },
  },
});
