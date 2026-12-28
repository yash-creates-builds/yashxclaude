// The goal maker: a few questions, then daily calories and macros.
import { screen, refresh, go, openSheet, closeSheet } from '../ui/router.js';
import { esc, num, snack } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, lastWeight } from '../core/db.js';
import { AIMS, SPORTS, JOBS, SEXES, targets } from '../core/goal.js';
import { macroFields, readMacros } from './food.js';

let a = null;    // answers so far; null = show the saved goal
let step = 0;
const top = (t) => `<header class="head sub"><button class="icon" data-act="prev" aria-label="Back">${I.back}</button><h1>${t}</h1></header>`;
const big = (act, list, val) => `<div class="picks">${list.map(([v, t, sub]) => `<button data-act="${act}" data-v="${esc(v)}" aria-pressed="${v === val}"><b>${esc(t)}</b>${sub ? `<small>${esc(sub)}</small>` : ''}</button>`).join('')}</div>`;
const chips = (act, list, val) => `<div class="chips">${list.map(([v, t]) => `<button data-act="${act}" data-v="${esc(v)}" aria-pressed="${String(v) === String(val)}">${esc(t)}</button>`).join('')}</div>`;
const flow = () => ['aim', ...(a.aim === 'sport' ? ['sport'] : []), 'you', 'life'];
const begin = () => { const p = getDB().profile; a = p ? { ...p, kg: lastWeight() || p.kg } : { aim: null, sport: '', sex: null, age: null, cm: null, kg: lastWeight(), job: null, days: getDB().settings.goal }; step = 0; };

const STEPS = {
  aim: () => `<h2>What are you working towards?</h2>${big('aim', Object.entries(AIMS).map(([k, v]) => [k, v.name, v.sub]), a.aim)}`,
  sport: () => `<h2>Which sport?</h2>${big('sport', SPORTS.map((s) => [s, s]), a.sport)}`,
  you: () => `<h2>About you</h2><h3>Sex, for the calorie formula</h3>${chips('sex', Object.entries(SEXES).map(([k, v]) => [k, v[0]]), a.sex)}
    <div class="three"><label>Age<input class="field" data-input="fill" data-k="age" inputmode="numeric" maxlength="2" value="${a.age ?? ''}" placeholder="28"></label><label>Height, cm<input class="field" data-input="fill" data-k="cm" inputmode="decimal" maxlength="5" value="${a.cm ?? ''}" placeholder="172"></label><label>Weight, kg<input class="field" data-input="fill" data-k="kg" inputmode="decimal" maxlength="5" value="${a.kg ?? ''}" placeholder="70"></label></div>
    <p class="hint">5 feet 8 inches is 173 cm. One inch is 2.5 cm.</p><p class="err" role="alert"></p><button class="btn main big" data-act="you">Next</button>`,
  life: () => `<h2>Your usual week</h2><h3>Days you train or play</h3>${`<div class="chips wide">${[1, 2, 3, 4, 5, 6, 7].map((n) => `<button data-act="days" data-v="${n}" aria-pressed="${n === a.days}">${n}</button>`).join('')}</div>`}
    <h3>The rest of your day</h3>${big('job', Object.entries(JOBS).map(([k, v]) => [k, v[0]]), a.job)}<button class="btn main big" data-act="finish" ${a.job ? '' : 'disabled'}>Show my plan</button>`,
};
const next = () => { step++; refresh(); scrollTo(0, 0); };

screen('goal', {
  view() {
    const p = getDB().profile;
    if (!p && !a) begin();
    if (a) return `<main class="screen quiz">${top('My goal')}<p class="hint">Step ${step + 1} of ${flow().length}</p>${STEPS[flow()[step]]()}</main>`;
    const t = p.target; const w = lastWeight(); const { burn, note } = targets(p);
    return `<main class="screen">${top('My goal')}
      <section class="plan"><p>${AIMS[p.aim].name}${p.aim === 'sport' && p.sport && p.sport !== 'Other' ? `: ${esc(p.sport)}` : ''}. Every day, eat about:</p><h2>${t.kcal.toLocaleString('en-IN')} kcal</h2>
        <div class="figures"><p><strong>${t.p}</strong>g protein</p><p><strong>${t.c}</strong>g carbs</p><p><strong>${t.f}</strong>g fat</p></div></section>
      ${note ? `<p class="warn">${note}</p>` : `<p>${AIMS[p.aim].tip}</p>`}
      <p class="hint">${p.own ? 'You set these numbers yourself.' : `You burn about ${burn.toLocaleString('en-IN')} kcal a day at ${p.kg} kg, training ${p.days} ${p.days === 1 ? 'day' : 'days'} a week.`} This is an estimate, not medical advice. If you have a health condition or are pregnant, ask a doctor.</p>
      <div class="acts">${w && !p.own && Math.abs(w - p.kg) >= 2 ? `<button class="btn main" data-act="reweigh">Update for my new weight, ${w} kg</button>` : ''}<button class="btn dark" data-act="tofood">Open food diary</button><button class="btn quiet" data-act="redo">Answer the questions again</button><button class="btn quiet" data-act="own">Set my own numbers</button></div></main>`;
  },
  leave() { a = null; step = 0; },
  actions: {
    prev: () => { if (a && step > 0) { step--; refresh(); } else if (a && getDB().profile) { a = null; refresh(); } else history.back(); },
    aim: (el) => { a.aim = el.dataset.v; next(); },
    sport: (el) => { a.sport = el.dataset.v; next(); },
    sex: (el) => { a.sex = el.dataset.v; refresh(); },
    fill: (el) => { a[el.dataset.k] = num(el.value); },
    you: () => {
      const bad = !a.sex ? 'Choose one of the three options.' : !(a.age >= 13 && a.age <= 99) ? 'Enter your age, 13 or older.' : !(a.cm >= 120 && a.cm <= 230) ? 'Enter your height in cm, like 172.' : !(a.kg >= 30 && a.kg <= 300) ? 'Enter your weight in kg, like 70.' : '';
      if (bad) document.querySelector('.err').textContent = bad; else next();
    },
    days: (el) => { a.days = Number(el.dataset.v); refresh(); },
    job: (el) => { a.job = el.dataset.v; refresh(); },
    finish: () => { change((d) => { d.profile = { ...a, own: false, target: targets(a).target }; d.settings.goal = a.days; }); a = null; step = 0; refresh(); scrollTo(0, 0); },
    redo: () => { begin(); refresh(); scrollTo(0, 0); },
    tofood: () => { go('food'); },
    reweigh: () => { change((d) => { d.profile.kg = lastWeight(); d.profile.target = targets(d.profile).target; }); refresh(); snack('Goal updated', { canUndo: true }); },
    own: () => openSheet(() => `<form data-submit="ok"><h2>Your daily numbers</h2>${macroFields(getDB().profile.target)}<p class="err" role="alert"></p><div class="acts"><button class="btn main">Save</button></div></form>`, {
      ok: () => {
        const m = readMacros();
        if (m.kcal < 1200) { document.querySelector('.err').textContent = 'Set at least 1,200 kcal. Eating less needs a doctor’s advice.'; return; }
        change((d) => { d.profile.target = m; d.profile.own = true; }); closeSheet(); refresh();
      },
    }),
  },
});
