// Starting a session, one question per screen:
// day, activity and who with → body weight → first exercise (gym) or how long (everything else) → saved.
// The answers travel in the route ({ date, activity, who, kg }); nothing is written down until the last step.
import { screen, go, goAt, keep, refresh, S } from '../ui/router.js';
import { stepHead, stepper, esc, num, snack } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, sorted, lastWeight, present, uid, workout } from '../core/db.js';
import { ACTIVITIES, isGym } from '../core/activities.js';
import { today, fmt, weekStart, addDays } from '../core/dates.js';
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
/** After Finish: the very first session gets its own screen. */
export function saved(text) {
  const d = getDB();
  if (!isTrainer() && d.workouts.length === 1 && d.attendance.length === 1) goAt(1, 'done');
  else { goAt(0, 'today'); snack(text); }
}

/* ---------------------------------------------------------------- 1. day, activity, who with */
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
      <h1 class="day">${fmt(d, { weekday: 'long' })}</h1><p class="date">${fmt(d, { day: 'numeric', month: 'long', year: 'numeric' })}</p>
      <h2 class="q">What are you training${d === today() ? ' today' : ''}?</h2>
      <div class="chooser"><button class="select${p.activity ? '' : ' empty-pick'}" data-act="toggle" aria-expanded="${open}"><span>${esc(p.activity) || 'Choose activity'}</span>${I.down}</button>
        ${open ? `<div class="veil" data-act="toggle"></div><form class="panel" data-submit="first"><input id="find-activity" data-input="find" value="${esc(q)}" placeholder="Search" autocomplete="off" maxlength="40" aria-label="Search activities"><div class="list">${options()}</div></form>` : ''}</div>
      <h2 class="q">Training with</h2>
      <div class="who">${[['trainer', 'Trainer'], ['alone', 'Alone']].map(([k, n]) => `<button data-act="who" data-v="${k}" aria-pressed="${p.who === k}">${n}</button>`).join('')}</div>
      <span class="grow"></span><button class="btn main" data-act="next">Next</button></main>`;
  },
  escape() { if (open) { open = false; q = ''; refresh(); } },
  leave() { open = false; q = ''; },
  actions: {
    toggle: () => { open = !open; q = ''; refresh(); if (open && matchMedia('(pointer: fine)').matches) box('find-activity').focus(); },
    find: (el) => { q = el.value; document.querySelector('.panel .list').innerHTML = options(); document.querySelector('.panel .list').scrollTop = 0; },
    first: () => { const hit = groups()[0]?.[1][0]; if (q.trim() && hit) choose(hit); },
    choose: (el) => choose(el.dataset.n),
    who: (el) => { keep({ who: el.dataset.v }); refresh(); },
    next: () => { if (!P().activity) { open = true; refresh(); return; } keep({}); go('weigh', { ...P() }); },
  },
});

/* ---------------------------------------------------------------- 2. body weight */
const kgStep = (d) => { const v = num(box('kg').value); box('kg').value = (v === null ? lastWeight() || 70 : Math.min(400, Math.max(20, v + d))).toFixed(1); box('kg').closest('label').classList.remove('wrong'); };
/** Reads the weight box; marks it when it can't be right. */
function readKg() {
  const v = num(box('kg').value);
  if (v >= 20 && v <= 400) return v;
  box('kg').closest('label').classList.add('wrong'); box('kg').focus();
  return null;
}
const onward = (kg) => { keep({ kg }); go(isGym(P().activity) ? 'exercise' : 'minutes', { ...P() }); };
screen('weigh', {
  view(p) {
    const d = dateOf(p); const kg = p.kg === undefined ? lastWeight() : p.kg;
    return `<main class="screen flow"><form data-submit="next">${stepHead(d)}
      <h1>${isTrainer() ? 'Body weight' : d === today() ? 'What do you weigh today?' : 'What did you weigh that day?'}</h1><p class="sub">Asked before each session, so you can see it change.</p>
      ${stepper({ id: 'kg', value: kg?.toFixed(1), unit: 'kg', label: 'weight', hint: '00.0' })}
      <span class="grow"></span><button class="btn main">Next</button><button type="button" class="link" data-act="skip">Skip today</button></form></main>`;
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
      <h1>Which exercise?</h1><input id="ex-name" class="well" placeholder="Type its name" autocomplete="off" maxlength="300" enterkeyhint="done" aria-label="Exercise name">
      <span class="grow"></span><div class="say"><button type="button" class="mic" data-act="mic" aria-label="Say your exercise">${I.mic}</button><p class="hear" aria-live="polite">Or say it<br><span>“Bench press, 40 kilos”</span></p></div>
      <span class="grow"></span><button class="btn main">Add</button></form></main>`;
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
    return `<main class="screen flow"><form data-submit="save">${stepHead(dateOf(p))}<p class="over">${esc(withWho(p))}</p>
      <h1>How long was it?</h1>${stepper({ id: 'min', value: last?.minutes || 60, unit: 'min', label: 'time' })}
      <span class="grow"></span><button class="btn main">Finish</button></form></main>`;
  },
  actions: {
    less: () => minStep('min', -5), more: () => minStep('min', 5),
    save: () => {
      const m = Math.round(num(box('min').value) || 0);
      if (m < 1 || m > 1440) { box('min').closest('label').classList.add('wrong'); box('min').focus(); return; }
      const now = Date.now(); const past = dateOf(P()) !== today();
      create(P(), { minutes: m, endedAt: now, startedAt: past ? now : now - m * 60000 });
      saved(`Saved: ${P().activity}, ${m} min`);
    },
  },
});

/* ---------------------------------------------------------------- the first day is done */
screen('done', {
  view() {
    const db = getDB(); const monday = weekStart(db.attendance[0] || today());
    return `<main class="screen flow finished"><h1>First day done</h1><p>You’re marked present.</p>
      <div class="first-week">${['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((n, i) => `<span><i class="${db.attendance.includes(addDays(monday, i)) ? 'on' : ''}"></i>${n}</span>`).join('')}</div>
      <h2>How many days a week?</h2><div class="chips wide">${[1, 2, 3, 4, 5, 6, 7].map((n) => `<button data-act="goal" data-n="${n}" aria-pressed="${n === db.settings.goal}">${n}</button>`).join('')}</div>
      <span class="grow"></span><button class="btn main" data-act="ok">Done</button></main>`;
  },
  actions: { goal: (el) => { change((d) => { d.settings.goal = Number(el.dataset.n); }); refresh(); }, ok: () => goAt(0, 'today') },
});
