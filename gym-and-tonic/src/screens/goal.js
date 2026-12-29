// The daily food target: a few questions about you, then calories and macros. What you want comes from your goals (goals.js).
import { screen, refresh, go, openSheet, closeSheet } from '../ui/router.js';
import { esc, num, snack, subHead, label, seven } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, lastWeight } from '../core/db.js';
import { AIMS, JOBS, SEXES, aimOf, targets } from '../core/goal.js';
import { macroFields, readMacros } from './food.js';
import { hasGoals } from './goals.js';

let a = null;    // answers so far; null = show the saved goal
let step = 0;
const top = (t) => subHead(t).replace('data-act="back"', 'data-act="prev"');
const big = (act, list, val) => `<div class="picks">${list.map(([v, t, sub]) => `<button data-act="${act}" data-v="${esc(v)}" aria-pressed="${v === val}"><b>${esc(t)}</b>${sub ? `<small>${esc(sub)}</small>` : ''}</button>`).join('')}</div>`;
const chips = (act, list, val) => `<div class="chips">${list.map(([v, t]) => `<button data-act="${act}" data-v="${esc(v)}" aria-pressed="${String(v) === String(val)}">${esc(t)}</button>`).join('')}</div>`;
const FLOW = ['you', 'life'];
const begin = () => { const p = getDB().profile; a = p?.target ? { sex: p.sex, age: p.age, cm: p.cm, job: p.job, days: p.days, kg: lastWeight() || p.kg } : { sex: null, age: null, cm: null, kg: lastWeight(), job: null, days: getDB().settings.goal }; step = 0; };

const STEPS = {
  you: () => `<h2 class="q">Sex, for the calorie formula</h2>${chips('sex', Object.entries(SEXES).map(([k, v]) => [k, v[0]]), a.sex)}
    <div class="three">${[['age', 'Age', 2, 28, 'numeric'], ['cm', 'Height, cm', 5, 172, 'decimal'], ['kg', 'Weight, kg', 5, 70, 'decimal']].map(([k, t, max, eg, mode]) => `<label class="lab">${t}<input class="field" data-input="fill" data-k="${k}" inputmode="${mode}" maxlength="${max}" value="${a[k] ?? ''}" placeholder="${eg}"></label>`).join('')}</div>
    <p class="hint">5 feet 8 inches is 173 cm. One inch is 2.5 cm.</p><p class="err" role="alert"></p><span class="grow"></span><button class="btn" data-act="you">Next</button>`,
  life: () => `<section class="card"><h3 style="margin-bottom:12px">Days you train or play</h3>${seven('days', a.days)}</section>
    <h2 class="q">The rest of your day</h2>${big('job', Object.entries(JOBS).map(([k, v]) => [k, v[0]]), a.job)}<span class="grow"></span><button class="btn" data-act="finish" ${a.job ? '' : 'disabled'}>Show my target</button>`,
};
const next = () => { step++; refresh(); scrollTo(0, 0); };

screen('goal', {
  view() {
    const p = getDB().profile;
    if (!p?.target && !a) begin();
    if (a) return `<main class="screen">${top('Daily target')}<p class="hint">Step ${step + 1} of ${FLOW.length}</p>${STEPS[FLOW[step]]()}</main>`;
    const t = p.target; const w = lastWeight(); const { burn, note } = targets(p);
    const stale = w && !p.own && (Math.abs(w - p.kg) >= 2 || aimOf(p, w) !== p.aim);
    return `<main class="screen">${top('Daily target')}
      <section class="card">${label(I.food, ['lose', 'muscle'].includes(p.aim) && p.goalKg ? `To reach ${p.goalKg} kg` : AIMS[p.aim].name)}<div class="big" style="margin-bottom:0"><span class="num">${t.kcal}</span>kcal a day</div><hr>
        <div class="three">${[[t.p, 'Protein'], [t.c, 'Carbs'], [t.f, 'Fat']].map(([n, name]) => `<div><span class="num">${n}</span> <small>g</small><p>${name}</p></div>`).join('')}</div></section>
      ${note ? `<p class="warn">${note}</p>` : `<p style="padding:6px 4px 0">${AIMS[p.aim].tip}</p>`}
      <p class="hint">${p.own ? 'You set these numbers yourself.' : `You burn about ${burn.toLocaleString('en-IN')} kcal a day at ${p.kg} kg, training ${p.days} ${p.days === 1 ? 'day' : 'days'} a week.`} An estimate, not medical advice. Ask a doctor if you’re pregnant or unwell.</p>
      <span class="grow"></span><button class="link" data-act="redo">Change my details</button>
      <div class="two"><button class="soft" data-act="goals">My goals</button><button class="soft" data-act="own">Set my own</button></div>
      ${stale ? `<button class="btn" data-act="reweigh">Update to ${w} kg</button>` : '<button class="btn" data-act="tofood">Open food diary</button>'}</main>`;
  },
  leave() { a = null; step = 0; },
  actions: {
    prev: () => { if (a && step > 0) { step--; refresh(); } else if (a && getDB().profile?.target) { a = null; refresh(); } else history.back(); },
    sex: (el) => { a.sex = el.dataset.v; refresh(); },
    fill: (el) => { a[el.dataset.k] = num(el.value); },
    you: () => {
      const bad = !a.sex ? 'Choose one of the three options.' : !(a.age >= 13 && a.age <= 99) ? 'Enter your age, 13 or older.' : !(a.cm >= 120 && a.cm <= 230) ? 'Enter your height in cm, like 172.' : !(a.kg >= 30 && a.kg <= 300) ? 'Enter your weight in kg, like 70.' : '';
      if (bad) document.querySelector('.err').textContent = bad; else next();
    },
    days: (el) => { a.days = Number(el.dataset.n); refresh(); },
    job: (el) => { a.job = el.dataset.v; refresh(); },
    finish: () => { change((d) => { const p = { aims: [], goalKg: null, startKg: null, ...d.profile, ...a, own: false }; p.aim = aimOf(p, p.kg); p.target = targets(p).target; d.profile = p; d.settings.goal = a.days; }); a = null; step = 0; refresh(); scrollTo(0, 0); },
    goals: () => go(hasGoals(getDB().profile) ? 'goals' : 'goals-edit'),
    redo: () => { begin(); refresh(); scrollTo(0, 0); },
    tofood: () => { go('food'); },
    reweigh: () => { change((d) => { const p = d.profile; p.kg = lastWeight(); p.aim = aimOf(p, p.kg); p.target = targets(p).target; }); refresh(); snack('Target updated', { canUndo: true }); },
    own: () => openSheet(() => `<form data-submit="ok"><h2>Your daily numbers</h2>${macroFields(getDB().profile.target)}<p class="err" role="alert"></p><div class="acts"><button class="btn">Save</button></div></form>`, {
      ok: () => {
        const m = readMacros();
        if (m.kcal < 1200) { document.querySelector('.err').textContent = 'Set at least 1,200 kcal. Eating less needs a doctor’s advice.'; return; }
        change((d) => { d.profile.target = m; d.profile.own = true; }); closeSheet(); refresh();
      },
    }),
  },
});
