// Everyone who can log in, with their PINs. Owner only; asks for the owner's PIN each time it opens.
import { screen, back, refresh, openSheet, closeSheet, refreshSheet } from '../ui/router.js';
import { esc, plural, snack, ask } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { people, why } from '../platform/cloud.js';
import { daysBetween, toISO } from '../core/dates.js';
import { confirmPin } from './login.js';

let pin = ''; let list = null; const shown = new Set();
const randomPin = () => { let p; do p = String(crypto.getRandomValues(new Uint32Array(1))[0] % 10000).padStart(4, '0'); while (list.some((x) => x.pin === p) || /^(\d)\1{3}$|^1234$/.test(p)); return p; };
const seen = (p) => { if (!p.devices) return 'Not logged in yet'; const n = daysBetween(toISO(new Date(p.seen)), toISO()); return `${plural(p.devices, 'device')}, seen ${n <= 0 ? 'today' : n === 1 ? 'yesterday' : `${n} days ago`}`; };
const nameOf = (p) => (p.role === 'owner' && p.name === 'Me' ? 'You' : p.name);

async function run(op, more) {
  const r = await people(pin, op, more);
  if (r.error) { snack(why(r), { bad: true }); return null; }
  list = r.people; if (op === 'pin' && list.find((p) => p.id === more.who)?.role === 'owner') pin = more.new_pin;
  refresh();
  return r;
}
const pinField = (value = '') => `<input class="field" id="p-pin" inputmode="numeric" maxlength="4" pattern="[0-9]{4}" required autocomplete="off" value="${value ?? ''}" aria-label="4-digit PIN">`;
const val = (id) => document.getElementById(id).value.trim();

function sendLink(name, link) {
  const url = `${location.origin}/#${link}`; const mine = name === 'You';
  openSheet(() => `<h2>${mine ? 'Your' : `${esc(name)}’s`} code</h2><p class="url code">${esc(link)}</p><p>${mine ? 'Open Become on your other device and type it once. Then just your PIN.' : 'They open Become and type it once. Then just their PIN.'} It works for 7 days.</p>
    <div class="acts"><button class="btn main" data-act="share">Send code</button><button class="btn quiet" data-act="sheet-close">Done</button></div>`, {
    share: async () => {
      if (navigator.share && matchMedia('(pointer: coarse)').matches) { try { await navigator.share({ text: `Your code for Become is ${link}`, url }); return; } catch (e) { if (e.name === 'AbortError') return; } }
      try { await navigator.clipboard.writeText(`Open ${location.origin} and type your code: ${link}`); snack('Copied. Paste it in a message.'); } catch { snack('Press and hold the code to copy it.'); }
    },
  });
}
function add() {
  openSheet(() => `<form data-submit="ok"><h2>Add person</h2><p>They’ll see attendance, workouts and body weight, and can log workouts.</p>
    <label class="lab">Name<input class="field" id="p-name" maxlength="40" required autocomplete="off" data-focus></label><label class="lab">PIN${pinField(randomPin())}</label>
    <div class="acts"><button class="btn main">Add</button><button type="button" class="btn quiet" data-act="sheet-close">Cancel</button></div></form>`, {
    ok: async () => { const name = val('p-name'); const r = await run('add', { name, new_pin: val('p-pin') }); if (r) { closeSheet(); sendLink(name, r.link); } },
  });
}
function edit(id) {
  const P = () => list.find((p) => p.id === id); const me = P().role === 'owner';
  openSheet(() => `<h2>${esc(nameOf(P()))}</h2><p>${seen(P())}</p>
    <form data-submit="pin"><label class="lab">PIN${pinField(P().pin)}</label><button class="btn main">Save PIN</button></form>
    <button class="row line" data-act="link"><span class="grow">New code</span>${I.next}</button>
    <button class="row line" data-act="out"><span class="grow">${me ? 'Log out my other devices' : 'Log out their devices'}</span>${I.next}</button>
    ${me ? '' : '<button class="btn quiet" data-act="remove">Remove</button>'}<button class="btn quiet" data-act="sheet-close">Close</button>`, {
    pin: async () => { const v = val('p-pin'); if (v === P().pin) { closeSheet(); return; } if (await run('pin', { who: id, new_pin: v })) { closeSheet(); snack('PIN changed. The old one no longer works.'); } },
    link: async () => { const name = me ? 'Your' : P().name; const r = await run('link', { who: id }); if (r) sendLink(me ? 'You' : name, r.link); },
    out: async () => { if (await run('logout', { who: id })) { refreshSheet(); snack('Logged out. A new code is needed to come back.'); } },
    remove: () => ask({ title: `Remove ${P().name}?`, text: 'They’re logged out everywhere. The workouts they logged stay.', yes: 'Remove', onYes: () => run('remove', { who: id }) }),
  });
}

screen('people', {
  view() {
    const head = `<header class="head sub"><button class="icon" data-act="back" aria-label="Back">${I.back}</button><h1>People</h1></header>`;
    if (!list) return `<main class="screen">${head}</main>`;
    return `<main class="screen">${head}${list.map((p) => `<div class="person"><button class="grow" data-act="edit" data-id="${p.id}"><b>${esc(nameOf(p))}</b><small>${p.role === 'owner' ? 'Owner' : 'Trainer'}, ${seen(p)}</small></button>
      <button class="pinview" data-act="peek" data-id="${p.id}" aria-label="${shown.has(p.id) ? 'Hide' : 'Show'} PIN">${shown.has(p.id) ? (p.pin || 'None') : '<i></i><i></i><i></i><i></i>'}</button></div>`).join('')}
      <p class="hint">Tap the dots to see a PIN. Tap a name to change it.</p><button class="btn main" data-act="add">Add person</button></main>`;
  },
  after() {
    if (list || !document.getElementById('gate').hidden) return;
    confirmPin(async (p) => { const r = await people(p, 'list'); if (r.error) return why(r); pin = p; list = r.people; refresh(); return ''; }, back);
  },
  leave() { pin = ''; list = null; shown.clear(); },
  actions: { add, edit: (el) => edit(el.dataset.id), peek: (el) => { const { id } = el.dataset; if (!shown.delete(id)) shown.add(id); refresh(); } },
});
