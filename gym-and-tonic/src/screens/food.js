// What you ate, against the day's targets.
import { screen, go, refresh, openSheet, refreshSheet, closeSheet } from '../ui/router.js';
import { head, tabs, esc, num, snack } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, uid } from '../core/db.js';
import { FOODS } from '../core/foods.js';
import { totals, scale } from '../core/goal.js';
import { today, addDays } from '../core/dates.js';
import { shrink, estimate, hasPass, setPass } from '../platform/meal-ai.js';
import { ago } from './today.js';

let day = null;
let job = 0; // the newest AI request; older answers are ignored
const D = () => day || today();
const n0 = (n) => Math.round(n).toLocaleString('en-IN');
const parts = (x) => `Protein ${n0(x.p)} g, carbs ${n0(x.c)} g, fat ${n0(x.f)} g`;

function add(items) {
  const date = D();
  change((d) => { for (const { name, portion, kcal, p, c, f } of items) d.food.push({ id: uid(), date, at: Date.now(), name, portion: portion || '', kcal, p, c, f }); });
  closeSheet(); refresh();
  snack(`Added ${items.length === 1 ? items[0].name : `${items.length} foods`}, ${n0(totals(items).kcal)} kcal`, { canUndo: true });
}

/* ---------------------------------------------------------------- AI estimate, then you check it */
async function ai(body, photo = '') {
  const mine = ++job;
  const pic = photo ? `<img class="meal" src="${photo}" alt="Your meal">` : '';
  openSheet(() => `<h2>Working out the calories</h2>${pic}<p class="busy" role="status">This takes a few seconds.</p><div class="acts"><button class="btn quiet" data-act="sheet-close">Cancel</button></div>`, { 'sheet-close': () => { job++; closeSheet(); } });
  const r = await estimate(body);
  if (mine !== job) return;
  if (r.code === 'passcode') { const had = hasPass(); setPass(''); askPass(() => ai(body, photo), had ? 'That passcode isn’t right. Try again.' : ''); return; }
  if (r.error) {
    openSheet(() => `<h2>No luck this time</h2><p>${esc(r.error)}</p><div class="acts">${r.code === 'setup' ? '' : '<button class="btn main" data-act="again">Try again</button>'}<button class="btn quiet" data-act="hand">Add by hand</button></div>`, { again: () => ai(body, photo), hand: () => pick() });
    return;
  }
  const list = r.items.map((x) => ({ x, q: 1 }));
  const now = () => list.filter((i) => i.q > 0).map((i) => ({ ...scale(i.x, i.q), portion: i.q === 1 ? i.x.portion : `${i.q} × ${i.x.portion}` }));
  openSheet(() => `<h2>${n0(totals(now()).kcal)} kcal</h2>${pic}<p class="hint">An estimate. Fix the amounts if they look off.</p>
    ${list.map((i, k) => `<div class="guess${i.q ? '' : ' off'}"><span class="grow"><b>${esc(i.x.name)}</b><small>${esc(i.x.portion)}, ${n0(i.x.kcal * i.q)} kcal</small></span>
      <button class="round" data-act="less" data-k="${k}" aria-label="Less ${esc(i.x.name)}">${I.minus}</button><output>${i.q}×</output><button class="round" data-act="more" data-k="${k}" aria-label="More ${esc(i.x.name)}">${I.plus}</button></div>`).join('')}
    <p>${parts(totals(now()))}</p>
    <div class="acts"><button class="btn main" data-act="ok" ${now().length ? '' : 'disabled'}>Add to ${ago(D()).toLowerCase()}</button><button class="btn quiet" data-act="sheet-close">Cancel</button></div>`, {
    less: (el) => { const i = list[el.dataset.k]; i.q = Math.max(0, i.q - 0.5); refreshSheet(); },
    more: (el) => { const i = list[el.dataset.k]; i.q = Math.min(10, i.q + 0.5); refreshSheet(); },
    ok: () => add(now()),
  });
}
function askPass(then, msg = '') {
  openSheet(() => `<form data-submit="ok"><h2>Enter your passcode</h2><p>${esc(msg) || 'It’s the GYM_PASSCODE you chose in Vercel. You only need it once on this device.'}</p>
    <input class="field" id="pass" type="password" data-focus autocomplete="current-password" aria-label="Passcode"><div class="acts"><button class="btn main">Continue</button><button type="button" class="btn quiet" data-act="sheet-close">Cancel</button></div></form>`, {
    ok: () => { const v = document.getElementById('pass').value.trim(); if (v) { setPass(v); then(); } },
  });
}

/* ---------------------------------------------------------------- by hand */
function pick() {
  let q = '';
  const recent = [...new Map([...getDB().food].sort((a, b) => a.at - b.at).map((x) => [x.name + x.portion, x])).values()].reverse();
  let shown = [];
  const rows = () => {
    const words = q.toLowerCase().split(/\s+/).filter(Boolean);
    const hit = (x) => words.every((w) => x.name.toLowerCase().includes(w));
    const mine = recent.filter(hit).slice(0, words.length ? 20 : 6); const base = FOODS.filter(hit);
    shown = [...mine, ...base];
    const item = (x, i) => `<button class="opt" data-act="choose" data-i="${i}"><span class="grow">${esc(x.name)}<small> ${esc(x.portion)}</small></span><span>${n0(x.kcal)}</span></button>`;
    return `${q.trim() ? `<button class="opt new" data-act="guess">${I.cam} Estimate “${esc(q.trim())}” with AI</button>` : ''}<button class="opt new" data-act="own">${I.plus} Enter the numbers myself</button>
      ${mine.length ? `<h3>Eaten before</h3>${mine.map(item).join('')}` : ''}${base.length ? `<h3>Common foods, kcal</h3>${base.map((x, i) => item(x, i + mine.length)).join('')}` : ''}`;
  };
  openSheet(() => `<h2>Add food</h2><input class="field" data-input="find" maxlength="200" placeholder="Roti, dal, or “2 eggs and toast”" autocomplete="off" aria-label="Search food"><div class="opts">${rows()}</div>`, {
    find: (el) => { q = el.value; document.querySelector('.opts').innerHTML = rows(); },
    choose: (el) => amount(shown[el.dataset.i]),
    guess: () => ai({ text: q.trim() }),
    own: () => edit(null, q.trim()),
  });
}
function amount(x) {
  let q = 1;
  openSheet(() => `<h2>${esc(x.name)}</h2><p>${esc(x.portion)}</p><div class="weigh"><button class="round" data-act="less" aria-label="Less">${I.minus}</button><strong class="qty">${q}×</strong><button class="round" data-act="more" aria-label="More">${I.plus}</button></div>
    <p><b>${n0(x.kcal * q)} kcal</b><br>${parts(scale(x, q))}</p><div class="acts"><button class="btn main" data-act="ok">Add to ${ago(D()).toLowerCase()}</button><button class="btn quiet" data-act="sheet-close">Cancel</button></div>`, {
    less: () => { q = Math.max(0.5, q - 0.5); refreshSheet(); }, more: () => { q = Math.min(20, q + 0.5); refreshSheet(); },
    ok: () => add([{ ...scale(x, q), portion: q === 1 ? x.portion : `${q} × ${x.portion}`.slice(0, 60) }]),
  });
}
export const macroFields = (x) => `<div class="two">${[['kcal', 'Calories'], ['p', 'Protein, g'], ['c', 'Carbs, g'], ['f', 'Fat, g']].map(([k, t]) => `<label>${t}<input class="field" id="m-${k}" inputmode="decimal" maxlength="5" autocomplete="off" value="${x?.[k] ?? ''}"></label>`).join('')}</div>`;
export const readMacros = () => Object.fromEntries(['kcal', 'p', 'c', 'f'].map((k) => [k, Math.round(num(document.getElementById('m-' + k).value) || 0)]));
function edit(x, name = '') {
  openSheet(() => `<form data-submit="ok"><h2>${x ? 'Edit food' : 'Add food'}</h2><input class="field" id="f-name" maxlength="60" placeholder="What was it?" value="${esc(x?.name ?? name)}" autocomplete="off" aria-label="Name">
    ${x?.portion ? `<p class="hint">${esc(x.portion)}</p>` : ''}<div class="gap"></div>${macroFields(x)}<p class="err" role="alert"></p>
    <div class="acts"><button class="btn main">Save</button>${x ? '<button type="button" class="btn quiet" data-act="del">Delete</button>' : ''}</div></form>`, {
    ok: () => {
      const v = { name: document.getElementById('f-name').value.trim(), ...readMacros() };
      if (!v.name || !v.kcal) { document.querySelector('.err').textContent = 'Add a name and the calories.'; return; }
      if (!x) { add([v]); return; }
      change((d) => Object.assign(d.food.find((i) => i.id === x.id), v)); closeSheet(); refresh();
    },
    del: () => { change((d) => { d.food = d.food.filter((i) => i.id !== x.id); }); closeSheet(); refresh(); snack('Food deleted', { canUndo: true }); },
  });
}

/* ---------------------------------------------------------------- the screen */
function meter(name, have, goal) {
  const left = goal - have;
  return `<div class="meter"><p><b>${name}</b><span>${n0(have)}${goal ? ` of ${n0(goal)}` : ''} g</span></p>${goal ? `<i><u style="width:${Math.min(100, (have / goal) * 100)}%"></u></i><small>${left > 0 ? `${n0(left)} g left` : left < 0 ? `${n0(-left)} g over` : 'Done'}</small>` : ''}</div>`;
}
screen('food', {
  view() {
    const db = getDB(); const d = D(); const list = db.food.filter((x) => x.date === d).sort((a, b) => b.at - a.at);
    const t = totals(list); const g = db.profile?.target; const left = g ? g.kcal - t.kcal : 0;
    return `<main class="screen">${head('Food', `<button class="icon" data-act="goal" aria-label="My goal">${I.aim}</button>`)}
      <div class="daynav"><button class="icon" data-act="prev" aria-label="Day before">${I.back}</button><h2>${ago(d)}</h2><button class="icon" data-act="next" aria-label="Day after" ${d >= today() ? 'disabled' : ''}>${I.next}</button></div>
      <section class="kcal"><p><strong>${n0(g ? Math.abs(left) : t.kcal)}</strong> kcal ${g ? (left >= 0 ? 'left' : 'over') : 'eaten'}</p>
        ${g ? `<i><u style="width:${Math.min(100, (t.kcal / g.kcal) * 100)}%"></u></i><small>${n0(t.kcal)} eaten of ${n0(g.kcal)}</small>` : '<button class="btn dark" data-act="goal">Set your goal</button>'}</section>
      <section class="meters">${meter('Protein', t.p, g?.p)}${meter('Carbs', t.c, g?.c)}${meter('Fat', t.f, g?.f)}</section>
      <div class="snap"><label class="btn main big">${I.cam} Snap your meal<input type="file" accept="image/*" capture="environment" data-change="photo"></label>
        <label class="btn quiet">From gallery<input type="file" accept="image/*" data-change="photo"></label><button class="btn quiet" data-act="pick">Add by hand</button></div>
      ${list.length ? `<h2>Eaten</h2>${list.map((x) => `<button class="row" data-act="edit" data-id="${x.id}"><span class="grow"><b>${esc(x.name)}</b><small>${x.portion ? esc(x.portion) + '<br>' : ''}${parts(x)}</small></span><span class="side">${n0(x.kcal)}<small>kcal</small></span></button>`).join('')}` : ''}${tabs()}</main>`;
  },
  leave() { day = null; job++; },
  actions: {
    pick, goal: () => go('goal'),
    prev: () => { day = addDays(D(), -1); refresh(); },
    next: () => { day = addDays(D(), 1); if (day >= today()) day = null; refresh(); },
    edit: (el) => edit(getDB().food.find((x) => x.id === el.dataset.id)),
    photo: async (el) => {
      const file = el.files[0]; el.value = '';
      if (!file) return;
      let url;
      try { url = await shrink(file); } catch { snack('That photo can’t be opened. Try another one.', { bad: true }); return; }
      ai({ image: url.split(',')[1] }, url);
    },
  },
});
