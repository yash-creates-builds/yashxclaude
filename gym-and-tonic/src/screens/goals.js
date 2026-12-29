// Your fitness goals: a goal weight, plus as many goals as you like.
import { screen, go, goAt, keep, refresh, S } from '../ui/router.js';
import { subHead, label, pill, stepper, esc, num, snack } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, lastWeight } from '../core/db.js';
import { today } from '../core/dates.js';
import { GOALS, aimOf, targets, lightest, progress } from '../core/goal.js';
import { PETS, petOf } from '../core/pet.js';

const r1 = (n) => Math.round(n * 10) / 10;
export const toGo = (now, goal) => (Math.abs(now - goal) < 0.05 ? 'Goal reached' : `${r1(Math.abs(now - goal))} kg to go`);
/** The goals in a few words, for Profile. */
export function goalsText(p) {
  const n = p?.aims?.length || 0;
  return [p?.goalKg && `${p.goalKg} kg`, n && `${n} goal${n === 1 ? '' : 's'}`].filter(Boolean).join(', ') || 'Set my goals';
}
export const hasGoals = (p) => !!(p?.goalKg || p?.aims?.length);

screen('goals', {
  view() {
    const p = getDB().profile; const now = lastWeight();
    const weight = !p?.goalKg ? '' : `<section class="card">${label(I.scale, 'Goal weight', now ? toGo(now, p.goalKg) : '')}
      <div class="big"><span class="num">${p.goalKg}</span>kg${now ? `, now ${now}` : ''}</div>
      ${now && p.startKg && p.startKg !== p.goalKg ? `${pill(progress(p.startKg, now, p.goalKg))}<div class="ends"><span>Started ${p.startKg}</span><span>${p.goalKg}</span></div>` : ''}</section>`;
    return `<main class="screen">${subHead('My goals')}${weight}
      ${p?.aims?.length ? `<section class="card list">${p.aims.map((a) => `<div class="row"><span class="grow"><b>${esc(a)}</b>${GOALS[a] ? `<small>${GOALS[a]}</small>` : ''}</span></div>`).join('')}</section>` : ''}
      ${hasGoals(p) ? '' : '<p class="hint">No goals yet.</p>'}
      <section class="card list"><button class="row" data-act="food">${I.food}<span class="grow">Daily food target</span><span>${p?.target ? `${p.target.kcal.toLocaleString('en-IN')} kcal` : 'Set up'}</span>${I.open}</button><button class="row" data-act="pet">${I.paw}<span class="grow">Your pet</span><span>${PETS[petOf(p)]}</span>${I.open}</button></section>
      <span class="grow"></span><button class="btn" data-act="edit">Change my goals</button></main>`;
  },
  actions: { food: () => go('goal'), pet: () => go('pet'), edit: () => go('goals-edit', { over: true }) },
});

/* ---------------------------------------------------------------- change them */
const P = () => S.route.params;
const field = () => document.getElementById('goal-kg');
function gapText(kg) {
  const now = lastWeight();
  if (!kg || !now) return '';
  const d = r1(now - kg);
  return d > 0 ? `Lose ${d} kg` : d < 0 ? `Gain ${-d} kg` : `Stay at ${now} kg`;
}
function setKg(kg) { keep({ kg }); document.querySelector('.gap').textContent = gapText(kg); field().closest('label').classList.remove('wrong'); say(''); }
const step = (d) => { const v = num(field().value); const kg = v === null ? Math.round(lastWeight() || 70) : Math.min(300, Math.max(30, v + d)); field().value = kg; setKg(kg); };
const say = (t) => { document.querySelector('.err').textContent = t; };

screen('goals-edit', {
  view(p) {
    const was = getDB().profile;
    p.kg ??= p.touched ? null : was?.goalKg ?? null; p.on ??= [...(was?.aims || [])]; p.mine ??= p.on.filter((a) => !GOALS[a]); p.own ??= '';
    return `<main class="screen"><form data-submit="save">${subHead('Change goals')}
      <section class="card">${label(I.scale, 'Goal weight', `<span class="gap">${gapText(p.kg)}</span>`)}${stepper({ id: 'goal-kg', value: p.kg, unit: 'kg', label: 'goal weight', hint: '–', size: 'small', input: 'data-input="kg"' })}</section>
      <h2 class="q" id="aims">Pick as many as you like</h2>
      <div class="chips" role="group" aria-labelledby="aims">${[...Object.keys(GOALS), ...p.mine].map((a) => `<button type="button" data-act="pick" data-v="${esc(a)}" aria-pressed="${p.on.includes(a)}">${p.on.includes(a) ? I.tick : ''}${esc(a)}</button>`).join('')}</div>
      <div class="own"><input class="field" id="own-goal" data-input="own" maxlength="40" autocomplete="off" enterkeyhint="done" placeholder="Add your own goal" aria-label="Your own goal" value="${esc(p.own)}"><button type="button" class="round" data-act="add" aria-label="Add this goal">${I.plus}</button></div>
      <p class="err" role="alert"></p><span class="grow"></span><button class="btn">Save</button></form></main>`;
  },
  actions: {
    less: () => step(-1), more: () => step(1),
    kg: (el) => { keep({ touched: true }); setKg(num(el.value)); },
    own: (el) => keep({ own: el.value }),
    pick: (el) => { const a = el.dataset.v; const { on } = P(); keep({ on: on.includes(a) ? on.filter((x) => x !== a) : [...on, a] }); refresh(); },
    add: () => { addOwn(); refresh(); },
    save: () => {
      // Enter in the text box adds that goal; it doesn't leave the page.
      if (document.activeElement?.id === 'own-goal' && P().own.trim()) { addOwn(); refresh(); return; }
      addOwn();
      const kg = num(field().value); const { on } = P(); const was = getDB().profile; const low = lightest(was?.cm);
      const bad = field().value.trim() && !(kg >= 30 && kg <= 300) ? 'Enter a weight in kg, like 70.' : kg && kg < low ? `Under ${low} kg is too low for your height. Please talk to a doctor first.` : '';
      if (bad) { say(bad); field().closest('label').classList.add('wrong'); field().focus(); return; }
      const { over } = P(); const i = S.route.i;
      change((d) => {
        const p = { ...d.profile, aims: on, goalKg: kg || null, startKg: !kg ? null : kg === was?.goalKg && was.startKg ? was.startKg : lastWeight() };
        if (!kg) delete p.goalAt; else if (kg !== was?.goalKg) p.goalAt = today(); // the pet starts growing from here
        if (p.target) { const at = lastWeight() || p.kg; p.aim = aimOf(p, at); if (!p.own) { p.kg = at; p.target = targets(p).target; } }
        d.profile = p.target || on.length || kg || p.pet ? p : null;
      });
      goAt(over ? i - 1 : i, 'goals');
      snack('Goals saved');
    },
  },
});
function addOwn() {
  const t = P().own.trim().replace(/\s+/g, ' ').slice(0, 40); if (!t) return;
  const known = [...Object.keys(GOALS), ...P().mine].find((a) => a.toLowerCase() === t.toLowerCase()); const a = known || t[0].toUpperCase() + t.slice(1);
  keep({ own: '', on: [...new Set([...P().on, a])].slice(0, 20), mine: known ? P().mine : [...P().mine, a] });
}
