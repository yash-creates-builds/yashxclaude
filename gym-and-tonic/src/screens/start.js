// Starting a session, one question per screen:
// body weight → activity and who with → first exercise (gym) or how long (everything else) → saved, with a summary.
// The answers travel in the route ({ date, activity, who, kg }); nothing is written down until the last step.
import { screen, go, goAt, keep, refresh, S } from '../ui/router.js';
import { stepHead, question, label, seven, stepper, esc, num, snack } from '../ui/kit.js';
import { summary } from '../ui/summary.js';
import { I } from '../ui/icons.js';
import { getDB, change, sorted, lastWeight, present, uid, workout } from '../core/db.js';
import { ACTIVITIES, isGym } from '../core/activities.js';
import { today, fmt } from '../core/dates.js';
import { dayNumber } from '../core/calc.js';
import { addExercises } from './workout.js';
import { isTrainer } from '../platform/cloud.js';
import { canListen, listen, finish, stop } from '../platform/voice.js';

const P = () => S.route.params;
const dateOf = (p) => p.date || today();
const box = (id) => document.getElementById(id);
export const withWho = (x) => [x.activity, { alone: 'alone', trainer: 'with trainer' }[x.who]].filter(Boolean).join(', ');

/** Writes the session down and marks the day present. */
function create(p, more = {}) {
  const date = dateOf(p); const now = Date.now(); const past = date !== today();
  return change((d) => {
    const w = { id: uid(), date, startedAt: now, endedAt: past ? now : null, bodyKg: p.kg ?? null, activity: p.activity, who: p.who, minutes: null, exercises: [], ...more };
    d.workouts.push(w);
    present(d, date);
    return w;
  });
}
/** After Finish: what you just did. */
export const saved = (w) => goAt(1, 'done', { id: w.id });

/* ---------------------------------------------------------------- 2. activity, who with */
let open = false; let q = '';
const groups = () => {
  const s = q.trim().toLowerCase();
  const before = [...new Set(sorted().map((w) => w.activity).filter(Boolean))].slice(0, 4);
  return Object.entries({ ...(before.length > 1 ? { 'Done before': before } : {}), ...ACTIVITIES }).map(([name, all]) => [name, all.filter((n) => n.toLowerCase().includes(s))]).filter(([, all]) => all.length);
};
const options = () => groups().map(([name, all]) => `<h3>${name}</h3>${all.map((n) => `<button data-act="choose" data-n="${esc(n)}">${esc(n)}</button>`).join('')}`).join('') || '<p>Nothing found. Pick “Other”.</p>';
const choose = (name) => { open = false; q = ''; keep({ activity: name }); refresh(); document.querySelector('.select')?.focus({ preventScroll: true }); };

screen('start', {
  view(p) {
    const last = sorted().find((w) => w.activity);
    p.activity ??= last?.activity || ''; p.who ??= isTrainer() ? 'trainer' : last?.who || 'alone';
    const d = dateOf(p);
    return `<main class="screen flow">${stepHead(d)}
      <section class="card when">${label(I.cal, d === today() ? 'Today' : 'Earlier day')}<h1>${fmt(d, { weekday: 'long' })}</h1><p>${fmt(d, { day: 'numeric', month: 'long', year: 'numeric' })}</p></section>
      <h2 class="q">What are you training${d === today() ? ' today' : ''}?</h2>
      <div class="chooser"><button class="select${p.activity ? '' : ' empty-pick'}" data-act="toggle" aria-expanded="${open}"><span>${esc(p.activity) || 'Choose activity'}</span>${I.down}</button>
        ${open ? `<div class="veil" data-act="toggle"></div><form class="panel" data-submit="first"><input id="find-activity" data-input="find" value="${esc(q)}" placeholder="Search" autocomplete="off" maxlength="40" aria-label="Search activities"><div class="list">${options()}</div></form>` : ''}</div>
      <h2 class="q">Training with</h2>
      <div class="who">${[['trainer', 'Trainer'], ['alone', 'Alone']].map(([k, n]) => `<button data-act="who" data-v="${k}" aria-pressed="${p.who === k}">${n}</button>`).join('')}</div>
      <span class="grow"></span><button class="btn" data-act="next">Next</button></main>`;
  },
  escape() { if (open) { open = false; q = ''; refresh(); } },
  leave() { open = false; q = ''; },
  actions: {
    toggle: () => { open = !open; q = ''; refresh(); if (open && matchMedia('(pointer: fine)').matches) box('find-activity').focus(); },
    find: (el) => { q = el.value; document.querySelector('.panel .list').innerHTML = options(); document.querySelector('.panel .list').scrollTop = 0; },
    first: () => { const hit = groups()[0]?.[1][0]; if (q.trim() && hit) choose(hit); },
    choose: (el) => choose(el.dataset.n),
    who: (el) => { keep({ who: el.dataset.v }); refresh(); },
    next: () => { if (!P().activity) { open = true; refresh(); return; } keep({}); go(isGym(P().activity) ? 'exercise' : 'minutes', { ...P() }); },
  },
});

/* ---------------------------------------------------------------- 1. body weight */
const kgStep = (d) => { const v = num(box('kg').value); box('kg').value = (v === null ? lastWeight() || 70 : Math.min(400, Math.max(20, v + d))).toFixed(1); box('kg').closest('label').classList.remove('wrong'); };
/** Reads the weight box; marks it when it can't be right. */
function readKg() {
  const v = num(box('kg').value);
  if (v >= 20 && v <= 400) return v;
  box('kg').closest('label').classList.add('wrong'); box('kg').focus();
  return null;
}
const onward = (kg) => { keep({ kg }); go('start', { ...P() }); };
screen('weigh', {
  view(p) {
    const d = dateOf(p); const kg = p.kg === undefined ? lastWeight() : p.kg;
    return `<main class="screen flow"><form data-submit="next">${stepHead(d)}
      ${question(isTrainer() ? 'Body weight' : d === today() ? 'What do you weigh today?' : 'What did you weigh that day?', 'Asked before each session, so you can see it change.')}
      ${stepper({ id: 'kg', value: kg?.toFixed(1), unit: 'kg', label: 'weight', hint: '00.0' })}
      <span class="grow"></span><button type="button" class="link" data-act="skip">Skip${d === today() ? ' today' : ''}</button><button class="btn">Next</button></form></main>`;
  },
  actions: { less: () => kgStep(-0.5), more: () => kgStep(0.5), next: () => { const kg = readKg(); if (kg) onward(kg); }, skip: () => onward(null) },
});

/* ---------------------------------------------------------------- 3a. which exercise (gym) */
let live = false;
function add(text, spoken) {
  const p = P(); const el = box('ex-name');
  if (!text.trim()) { el.focus(); snack('Type the exercise, or tap the mic and say it.', { bad: true }); return; }
  let w = p.id && workout(p.id);
  const r = addExercises(text, spoken, () => w ||= create(p));
  if (r.error) { el.value = text; el.focus(); snack(r.error, { bad: true }); return; }
  goAt(1, 'workout', { id: w.id, ex: r.last });
  if (r.note) snack(r.note);
}
function paintMic(heard = '') {
  const b = document.querySelector('.mic');
  if (!b) return;
  b.classList.toggle('live', live); b.innerHTML = live ? I.stop : I.mic;
  b.setAttribute('aria-label', live ? 'Stop listening' : 'Say your exercise');
  document.querySelector('.hear').innerHTML = live ? `${heard ? esc(heard) : 'Listening'}<br><span>${heard ? '' : '“Bench press, 40 kilos”'}</span>` : 'Or say it<br><span>“Bench press, 40 kilos”</span>';
}
screen('exercise', {
  view(p) {
    const w = p.id && workout(p.id);
    return `<main class="screen flow"><form data-submit="add">${stepHead(w ? w.date : dateOf(p))}
      ${question('Which exercise?')}<input id="ex-name" class="field" placeholder="Type its name" autocomplete="off" maxlength="300" enterkeyhint="done" aria-label="Exercise name">
      <div class="card say"><button type="button" class="mic" data-act="mic" aria-label="Say your exercise">${I.mic}</button><p class="hear" aria-live="polite">Or say it<br><span>“Bench press, 40 kilos”</span></p></div>
      <span class="grow"></span><button class="btn">Add</button></form></main>`;
  },
  after() { if (matchMedia('(pointer: fine)').matches) box('ex-name').focus(); },
  leave() { stop(); live = false; },
  actions: {
    add: () => add(box('ex-name').value, false),
    mic: () => {
      if (live) { finish(); return; }
      if (!canListen) { box('ex-name').focus(); snack('Voice isn’t available in this browser. Tap the mic on your keyboard, or type.', { bad: true }); return; }
      live = true; paintMic();
      listen({
        onText: (t) => paintMic(t),
        onDone: (t) => { live = false; paintMic(); if (t) add(t, true); else snack('I didn’t hear anything. Try again.', { bad: true }); },
        onError: (m) => { live = false; paintMic(); snack(m, { bad: true }); },
      });
    },
  },
});

/* ---------------------------------------------------------------- 3b. how long (sport, cardio, recovery) */
export const minStep = (id, d) => { const v = Math.min(1440, Math.max(5, (num(box(id).value) ?? 60) + d)); box(id).value = v; return v; };
screen('minutes', {
  view(p) {
    const last = sorted().find((w) => w.activity === p.activity && w.minutes);
    return `<main class="screen flow"><form data-submit="save">${stepHead(dateOf(p))}${question('How long was it?', esc(withWho(p)))}${stepper({ id: 'min', value: last?.minutes || 60, unit: 'min', label: 'time' })}
      <span class="grow"></span><button class="btn">Finish</button></form></main>`;
  },
  actions: {
    less: () => minStep('min', -5), more: () => minStep('min', 5),
    save: () => {
      const m = Math.round(num(box('min').value) || 0);
      if (m < 1 || m > 1440) { box('min').closest('label').classList.add('wrong'); box('min').focus(); return; }
      const now = Date.now(); const past = dateOf(P()) !== today();
      saved(create(P(), { minutes: m, endedAt: now, startedAt: past ? now : now - m * 60000 }));
    },
  },
});

/* ---------------------------------------------------------------- done: a summary, and on the first day one question */
screen('done', {
  view({ id }) {
    const db = getDB(); const w = workout(id); const n = w ? dayNumber(db.attendance, w.date) : 1;
    const first = !isTrainer() && db.workouts.length === 1 && db.attendance.length === 1;
    return `<main class="screen"><span class="top"></span>${question(first ? 'First day done' : `Day ${n} done`, isTrainer() ? 'Marked present.' : 'You’re marked present.')}
      ${w ? summary(w) : ''}
      ${first ? `<section class="card"><h3 style="margin-bottom:16px">How many days a week?</h3>${seven('goal', db.settings.goal)}</section>` : ''}
      <span class="grow"></span><button class="btn" data-act="ok">Done</button></main>`;
  },
  actions: { goal: (el) => { change((d) => { d.settings.goal = Number(el.dataset.n); }); refresh(); }, ok: () => goAt(0, 'today') },
});
