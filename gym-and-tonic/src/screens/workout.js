// One workout: say or type an exercise, fill in the sets.
import { screen, go, back, refresh, openSheet, closeSheet } from '../ui/router.js';
import { esc, num, snack, ask, plural } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, workout, exercise, change, uid, addCustom } from '../core/db.js';
import { GROUPS, CATALOG } from '../core/exercises.js';
import { parseWorkout, clean } from '../core/parse.js';
import { lastTime, isBest, setsText, setCount } from '../core/calc.js';
import { fmt, today } from '../core/dates.js';
import { canListen, listen, finish, stop } from '../platform/voice.js';
import { weightSheet } from './start.js';
import { ago } from './today.js';

let live = false;   // microphone is on
let heard = '';
let tick = 0;
const W = () => workout(document.querySelector('[data-wid]')?.dataset.wid);
const mins = (w) => Math.max(0, Math.round(((w.endedAt || Date.now()) - w.startedAt) / 60000));

/* ---------------------------------------------------------------- adding from a sentence */
function addSentence(text) {
  const w = W();
  if (!w || !text.trim()) return;
  const found = parseWorkout(text, getDB().custom);
  if (!found.length) { fill(text); snack('I couldn’t find an exercise in that. Edit it and try again.', { bad: true }); return; }
  if (!found[0].ex && !found[0].newName && !w.exercises.length) { fill(text); snack('Which exercise? Add its name too.', { bad: true }); return; }
  const said = [];
  let target = null;
  change(() => {
    for (const f of found) {
      const ex = f.ex || (f.newName ? addCustom(getDB(), f.newName) : null);
      const tail = w.exercises.at(-1);
      let e = !ex || tail?.exId === ex.id ? tail : null;
      if (!e) { e = { id: uid(), exId: ex.id, sets: [] }; w.exercises.push(e); }
      // a named exercise with no numbers still gets one empty set to fill in
      const sets = f.sets.length ? f.sets : e.sets.length ? [] : [{ n: null, kg: null }];
      if (f.sets.length) e.sets = e.sets.filter((s) => s.n || s.kg);
      e.sets.push(...sets);
      target = e.id;
      said.push(f.sets.length ? `${exercise(e.exId).name}, ${plural(f.sets.length, 'set')}` : exercise(e.exId).name);
    }
  });
  refresh();
  snack(`Added ${said.join(' and ')}`, { canUndo: true });
  document.getElementById('e-' + target)?.scrollIntoView({ block: 'center', behavior: 'smooth' });
}
const fill = (text) => { const el = document.getElementById('say'); if (el) el.value = text; };

function mic() {
  if (live) { finish(); return; }
  if (!canListen) { document.getElementById('say').focus(); snack('Voice isn’t available in this browser. Tap the mic on your keyboard, or type.', { bad: true }); return; }
  live = true; heard = '';
  paintMic();
  listen({
    onText: (t) => { heard = t; paintMic(); },
    onDone: (t) => { live = false; paintMic(); if (t) addSentence(t); else snack('I didn’t hear anything. Try again.', { bad: true }); },
    onError: (m) => { live = false; paintMic(); snack(m, { bad: true }); },
  });
}
function paintMic() {
  const box = document.querySelector('.composer');
  if (!box) return;
  box.classList.toggle('live', live);
  box.querySelector('.hear').textContent = heard || 'Listening. Say “bench press, 3 sets of 10 at 40 kilos”';
  const b = box.querySelector('.mic');
  b.innerHTML = live ? I.stop : I.mic;
  b.setAttribute('aria-label', live ? 'Stop listening' : 'Say your exercise');
}

/* ---------------------------------------------------------------- choosing from the list */
function pick() {
  let q = '';
  const rows = () => {
    const all = [...getDB().custom, ...CATALOG];
    const words = clean(q).split(' ').filter(Boolean);
    const hits = all.filter((x) => { const t = clean([x.name, ...(x.also || [])].join(' ')); return words.every((k) => t.includes(k)); })
      .sort((x, y) => words.every((k) => clean(y.name).includes(k)) - words.every((k) => clean(x.name).includes(k)));
    const item = (x) => `<button class="opt" data-act="choose" data-id="${x.id}">${esc(x.name)}</button>`;
    const mine = q.trim() && !all.some((x) => x.name.toLowerCase() === q.trim().toLowerCase())
      ? `<button class="opt new" data-act="create">${I.plus} Add “${esc(q.trim())}” as new</button>` : '';
    if (q.trim()) return hits.map(item).join('') + mine;
    return [...(getDB().custom.length ? ['Mine'] : []), ...GROUPS].map((g) => `<h3>${g}</h3>${all.filter((x) => x.group === g).map(item).join('')}`).join('');
  };
  const choose = (exId) => {
    const e = { id: uid(), exId, sets: [{ n: null, kg: null }] };
    change(() => W().exercises.push(e));
    closeSheet(); refresh();
    document.getElementById('e-' + e.id)?.scrollIntoView({ block: 'center' });
    document.querySelector(`#e-${e.id} input`)?.focus({ preventScroll: true });
  };
  openSheet(() => `<h2>Choose an exercise</h2><input class="field" id="find" data-input="find" maxlength="40" placeholder="Search, or type a new name" autocomplete="off" aria-label="Search exercises"><div class="opts">${rows()}</div>`, {
    find: (el) => { q = el.value; document.querySelector('.opts').innerHTML = rows(); },
    choose: (el) => choose(el.dataset.id),
    create: () => choose(change((d) => addCustom(d, q.trim()), { undoable: false }).id),
  });
}

/* ---------------------------------------------------------------- the screen */
function card(e, w) {
  const x = exercise(e.exId); const all = getDB().workouts;
  const last = lastTime(all, e.exId, w); const timed = x.unit !== 'reps';
  const set = (s, i) => {
    const was = last?.sets[i] || last?.sets.at(-1);
    const box = (k, v, ph, label) => `<input inputmode="decimal" autocomplete="off" maxlength="6" data-input="edit" data-e="${e.id}" data-i="${i}" data-k="${k}" value="${v ?? ''}" placeholder="${ph ?? ''}" aria-label="Set ${i + 1} ${label}">`;
    return `<div class="set"><span>${i + 1}</span>${timed ? '' : `<label>${box('kg', s.kg, was?.kg, 'weight in kg')}<em>kg</em></label>`}<label>${box('n', s.n, was?.n, x.unit)}<em>${x.unit}</em></label>
      <button class="icon" data-act="del-set" data-e="${e.id}" data-i="${i}" aria-label="Remove set ${i + 1}">${I.x}</button></div>`;
  };
  return `<article class="ex${timed ? ' timed' : ''}" id="e-${e.id}"><header><h2>${esc(x.name)}</h2><span class="best" ${isBest(all, e.exId, w) ? '' : 'hidden'}>New best</span>
      <button class="icon" data-act="del-ex" data-e="${e.id}" aria-label="Remove ${esc(x.name)}">${I.bin}</button></header>
    ${last ? `<p>${ago(last.date)}: ${setsText(last.sets, x.unit)}</p>` : ''}
    ${e.sets.map(set).join('')}
    <button class="add" data-act="add-set" data-e="${e.id}">${I.plus} Add set</button></article>`;
}
const strip = (w) => `${w.endedAt ? (w.date === today() || mins(w) ? `${mins(w)} min` : 'Added later') : `${mins(w)} min so far`}, ${plural(setCount(w), 'set')}`;

screen('workout', {
  view({ id }) {
    const w = workout(id);
    if (!w) return `<main class="screen"><header class="head sub"><button class="icon" data-act="back" aria-label="Back">${I.back}</button><h1>Not found</h1></header><p>This workout was deleted.</p></main>`;
    return `<main class="screen work" data-wid="${w.id}">
      <header class="head sub"><button class="icon" data-act="back" aria-label="Back">${I.back}</button>
        <div class="grow"><h1>${w.endedAt ? fmt(w.date, { weekday: 'short', day: 'numeric', month: 'short' }) : 'Workout'}</h1><small id="strip">${strip(w)}</small></div>
        ${w.endedAt ? `<button class="icon" data-act="del" aria-label="Delete workout">${I.bin}</button>` : '<button class="btn dark small" data-act="done">Finish</button>'}</header>
      <button class="body" data-act="weigh">Body weight <b>${w.bodyKg ? w.bodyKg + ' kg' : 'Add'}</b></button>
      ${w.exercises.length ? w.exercises.map((e) => card(e, w)).join('') : `<div class="empty"><b>Say what you did</b><p>“Bench press, 3 sets of 10 at 40 kilos”</p><p>“Squats 12 reps 60 kilos, 10 reps 70 kilos”</p><p>“Treadmill 20 minutes”</p></div>`}
      <div class="composer"><div><p class="hear" aria-live="polite"></p>
        <form data-submit="send"><button type="button" class="icon list" data-act="pick" aria-label="Choose from the list">${I.list}</button>
          <input id="say" placeholder="Type or say it" autocomplete="off" maxlength="300" enterkeyhint="done" aria-label="Exercise, sets and reps">
          <button class="icon send" aria-label="Add">${I.send}</button></form>
        <button class="mic" data-act="mic" aria-label="Say your exercise">${I.mic}</button></div></div></main>`;
  },
  after() {
    clearInterval(tick);
    tick = setInterval(() => { const w = W(); if (w && !w.endedAt) document.getElementById('strip').textContent = strip(w); }, 20000);
    if (live) paintMic();
  },
  leave() { clearInterval(tick); stop(); live = false; },
  actions: {
    mic, pick,
    send: () => { const el = document.getElementById('say'); const t = el.value; el.value = ''; el.blur(); addSentence(t); },
    edit: (el) => {
      const w = W(); const e = w.exercises.find((x) => x.id === el.dataset.e);
      change(() => { e.sets[+el.dataset.i][el.dataset.k] = num(el.value); }, { undoable: false });
      document.querySelector(`#e-${e.id} .best`).hidden = !isBest(getDB().workouts, e.exId, w);
      document.getElementById('strip').textContent = strip(w);
    },
    'add-set': (el) => {
      const e = W().exercises.find((x) => x.id === el.dataset.e);
      change(() => e.sets.push({ ...(e.sets.at(-1) || { n: null, kg: null }) }));
      refresh();
    },
    'del-set': (el) => { const e = W().exercises.find((x) => x.id === el.dataset.e); change(() => e.sets.splice(+el.dataset.i, 1)); refresh(); snack('Set removed', { canUndo: true }); },
    'del-ex': (el) => { const w = W(); const e = w.exercises.find((x) => x.id === el.dataset.e); change(() => { w.exercises = w.exercises.filter((x) => x !== e); }); refresh(); snack(`${exercise(e.exId).name} removed`, { canUndo: true }); },
    weigh: () => { const w = W(); weightSheet({ title: 'Your weight that day', value: w.bodyKg, yes: 'Save', onOk: (kg) => { change(() => { workout(w.id).bodyKg = kg; }); refresh(); } }); },
    done: () => {
      const w = W();
      change(() => { w.endedAt = Date.now(); for (const e of w.exercises) e.sets = e.sets.filter((s) => s.n || s.kg); });
      const text = `Saved: ${plural(w.exercises.length, 'exercise')}, ${plural(setCount(w), 'set')}`;
      go('today'); snack(text);
    },
    del: () => { const w = W(); ask({ title: 'Delete this workout?', text: 'The day stays marked present.', yes: 'Delete workout', onYes: () => { change((d) => { d.workouts = d.workouts.filter((x) => x.id !== w.id); }); back(); setTimeout(() => snack('Workout deleted', { canUndo: true }), 60); } }); },
  },
});
