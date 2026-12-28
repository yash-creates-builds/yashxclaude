// The PIN screen. It covers the app until the right person is holding the device.
import { esc, snack } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { pixels } from '../ui/pixels.js';
import { login, opened, setOpened, join, unlock, rpc, why, hasDiary } from '../platform/cloud.js';
import { saveBackup } from './settings.js';

const gate = () => document.getElementById('gate');
const app = () => document.getElementById('app');
let pad = null;

function open(html) { gate().innerHTML = `<canvas class="pix" aria-hidden="true"></canvas>${html}`; pixels(gate().firstElementChild); gate().hidden = false; app().inert = true; document.body.classList.add('locked'); }
function close() { pad = null; gate().hidden = true; gate().innerHTML = ''; app().inert = false; document.body.classList.remove('locked'); }

function paint(note = pad.note) {
  pad.note = note;
  gate().querySelector('.pin').innerHTML = [0, 1, 2, 3].map((i) => `<i class="${i < pad.pin.length ? 'on' : ''}"></i>`).join('');
  gate().querySelector('.pin').setAttribute('aria-label', `${pad.pin.length} of 4 digits`);
  gate().querySelector('.note').textContent = note;
}
/** Asks for 4 digits. `done(pin)` returns text when something is wrong, or nothing when it is fine. */
function askPin({ title, sub = '', done, foot = '', note = '' }) {
  pad = { pin: '', done, note, busy: false };
  open(`<main class="gate"><span class="brand">Become</span><h1>${title}</h1><p>${esc(sub)}</p>
    <div class="pin" role="img"></div><p class="note" role="alert"></p>
    <div class="keys">${[1, 2, 3, 4, 5, 6, 7, 8, 9].map((n) => `<button data-key="${n}">${n}</button>`).join('')}<span></span><button data-key="0">0</button><button data-key="x" aria-label="Delete">${I.back}</button></div>${foot}</main>`);
  paint();
}
async function press(key) {
  if (!pad || pad.busy) return;
  if (key === 'x') pad.pin = pad.pin.slice(0, -1); else if (pad.pin.length < 4) pad.pin += key;
  paint('');
  if (pad.pin.length < 4) return;
  const p = pad; p.busy = true; gate().querySelector('main').classList.add('busy');
  const bad = await p.done(p.pin);
  if (pad !== p) return;
  p.busy = false; p.pin = ''; gate().querySelector('main').classList.remove('busy'); paint(bad || '');
}

/* ---------------------------------------------------------------- first time on this device */
// A short code like K7M4-Q2XP, typed or at the end of the address. Older, longer links still work.
const codeIn = (s) => {
  const t = String(s).trim().replace(/^.*#(join=)?/, ''); const short = t.replace(/[\s-]/g, '').toUpperCase();
  return /^[A-Z0-9]{8}$/.test(short) ? short : /^[\w-]{20,80}$/.test(t) ? t : '';
};
function askLink(ok, note = '') {
  open(`<main class="gate"><span class="brand">Become</span><h1>Type your<br>code</h1><p>Just once on this device. After that, only your PIN.</p>
    <form><input class="well code" name="link" placeholder="XXXX-XXXX" autocomplete="off" autocapitalize="characters" autocorrect="off" spellcheck="false" aria-label="Your code"><p class="note" role="alert">${esc(note)}</p><button class="btn main">Continue</button></form>
    ${hasDiary() ? '<button class="link" data-save>Save a backup of this device’s diary</button>' : ''}</main>`);
  gate().querySelector('form').onsubmit = (e) => {
    e.preventDefault(); const t = codeIn(e.target.link.value);
    if (t) useLink(t, ok); else gate().querySelector('.note').textContent = 'A code has 8 letters and numbers. Check it and try again.';
  };
  gate().querySelector('[data-save]')?.addEventListener('click', saveBackup);
}
async function useLink(link, ok) {
  const r = await rpc('link', { link });
  if (r.error) { askLink(ok, why(r)); return; }
  const enter = async (pin) => {
    const e = await join(link, pin);
    if (!e) { close(); ok(); return ''; }
    if (e.error === 'link') askLink(ok, why(e));
    return why(e);
  };
  const hi = r.role === 'owner' ? 'Welcome' : `Hi ${esc(r.name)}`;
  if (!r.choose) { askPin({ title: hi, sub: 'Enter your PIN.', done: enter }); return; }
  const choose = (note = '') => askPin({ title: 'Choose<br>your PIN', sub: 'Four digits you’ll remember.', note, done: (first) => {
    askPin({ title: 'Type it<br>again', sub: 'Just to be sure.', done: async (second) => { if (second !== first) { choose('Those didn’t match. Start again.'); return ''; } return enter(second); } });
  } });
  choose();
}

/* ---------------------------------------------------------------- every time after that */
export function lock(ok = () => {}, note = '') {
  setOpened(false);
  askPin({ title: login().role === 'owner' ? 'Welcome<br>back' : `Hi ${esc(login().name)}`, sub: 'Enter your PIN.', note, done: async (pin) => { const e = await unlock(pin); if (e) return why(e); close(); ok(); return ''; } });
}
/** For the People page: the PIN again, with a way out. */
export function confirmPin(done, cancel) {
  askPin({ title: 'Your PIN', sub: 'To see everyone’s PINs.', foot: '<button class="link" data-cancel>Cancel</button>', done: async (pin) => { const bad = await done(pin); if (!bad) close(); return bad; } });
  gate().querySelector('[data-cancel]').onclick = () => { close(); cancel(); };
}

/** Runs `ok` once the right person is in. */
export function enter(ok) {
  gate().addEventListener('click', (e) => { const b = e.target.closest('[data-key]'); if (b) press(b.dataset.key); });
  addEventListener('keydown', (e) => { if (!pad || e.metaKey || e.ctrlKey) return; if (/^\d$/.test(e.key)) press(e.key); else if (e.key === 'Backspace') press('x'); });
  const link = codeIn(location.hash);
  if (link) history.replaceState(history.state, '', location.pathname);
  addEventListener('hashchange', () => { if (codeIn(location.hash)) location.reload(); });
  let msg = '';
  try { msg = sessionStorage.getItem('become.msg') || ''; sessionStorage.removeItem('become.msg'); } catch { /* private mode */ }
  if (login()) {
    const go = () => { ok(); if (link) snack('This device is already logged in. Use that code on the other person’s phone.'); };
    if (opened()) go(); else lock(go);
  } else if (link) useLink(link, ok);
  else askLink(ok, msg);
}
