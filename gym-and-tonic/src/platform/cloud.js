// Login and online saving. The device holds a long random key; the PIN proves who is holding the device.
import { DB_URL, DB_KEY } from '../core/config.js';
import { getDB, setDB, load, DIARY_KEY } from '../core/db.js';
import { outgoing, incoming, entries } from '../core/sync.js';

const LOGIN = 'become.login'; const SYNC = 'become.sync'; const ASIDE = 'become.aside'; const OPEN = 'become.open';
const read = (k) => { try { return JSON.parse(localStorage.getItem(k)); } catch { return null; } };
const write = (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); } catch { /* full or blocked: the diary itself reports that */ } };

let me = read(LOGIN); // { token, name, role, pin_ver, salt, check }
export const login = () => me;
export const isTrainer = () => me?.role === 'trainer';
export const token = () => me?.token || '';

/** → the answer, or { error: 'offline' } */
export async function rpc(name, args) {
  try {
    const r = await fetch(`${DB_URL}/rest/v1/rpc/become_${name}`, { method: 'POST', headers: { apikey: DB_KEY, 'content-type': 'application/json' }, body: JSON.stringify(args), signal: AbortSignal.timeout(12000) });
    const j = await r.json();
    return r.ok ? j : { error: 'server' };
  } catch { return { error: 'offline' }; }
}
export const why = (r) => ({
  pin: `Wrong PIN. ${r.left} ${r.left === 1 ? 'try' : 'tries'} left.`,
  wait: `Too many wrong tries. Wait ${Math.ceil((r.seconds || 60) / 60)} min.`,
  link: 'That code doesn’t work. Check it, or ask for a new one.',
  offline: 'No connection. Check your internet and try again.',
  pin_used: 'Someone already has that PIN. Pick another.',
  input: 'That doesn’t look right. Check it and try again.',
  full: 'You’ve reached 20 people.', gone: 'That person was already removed.', signed_out: 'This device was logged out.', owner: 'Only the owner can do that.',
}[r.error] || 'That didn’t work. Try again.');

/* ---------------------------------------------------------------- PIN */
const scramble = async (pin, salt) => {
  const k = await crypto.subtle.importKey('raw', new TextEncoder().encode(pin), 'PBKDF2', false, ['deriveBits']);
  return [...new Uint8Array(await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', iterations: 150000, salt: new TextEncoder().encode(salt) }, k, 256))].map((b) => b.toString(16).padStart(2, '0')).join('');
};
async function remember(more, pin) {
  const salt = crypto.randomUUID();
  me = { ...me, ...more, salt, check: await scramble(pin, salt), fails: 0, until: 0 };
  write(LOGIN, me);
}
export const opened = () => { try { return sessionStorage.getItem(OPEN) === '1'; } catch { return false; } };
export const setOpened = (on) => { try { if (on) sessionStorage.setItem(OPEN, '1'); else sessionStorage.removeItem(OPEN); } catch { /* private mode */ } };

/** First time on a device. → null when in, else what went wrong */
export async function join(link, pin) {
  const r = await rpc('join', { link, pin });
  if (r.error) return r;
  localStorage.removeItem(SYNC);
  if (r.role !== 'owner' && localStorage.getItem(DIARY_KEY)) { // someone else's diary must not mix with what was on this device
    localStorage.setItem(ASIDE, localStorage.getItem(DIARY_KEY)); localStorage.removeItem(DIARY_KEY);
  }
  me = null;
  await remember({ token: r.token, name: r.name, role: r.role, pin_ver: r.pin_ver }, pin);
  setOpened(true); load();
  return null;
}
/** Every time after that. Without internet the device checks the PIN itself. */
export async function unlock(pin) {
  const r = await rpc('unlock', { token: me.token, pin });
  if (r.error === 'signed_out') { wipe(why(r)); return r; }
  if (r.error === 'offline' || r.error === 'server') {
    if (!me.check) return { error: 'offline' };
    if (me.until > Date.now()) return { error: 'wait', seconds: (me.until - Date.now()) / 1000 };
    if (await scramble(pin, me.salt) !== me.check) {
      me.fails = (me.fails || 0) + 1; const left = 5 - me.fails;
      if (left <= 0) { me.fails = 0; me.until = Date.now() + 9e5; }
      write(LOGIN, me);
      return left > 0 ? { error: 'pin', left } : { error: 'wait', seconds: 900 };
    }
  } else if (r.error) return r;
  await remember(r.error ? {} : r, pin);
  setOpened(true);
  return null;
}
/** The owner's People page. The PIN goes along every time. */
export async function people(pin, op, more = {}) {
  const r = await rpc('people', { token: me.token, pin, op, ...more });
  if (r.error === 'signed_out') wipe(why(r));
  if (!r.error && r.pin_ver !== me.pin_ver) await remember({ pin_ver: r.pin_ver }, r.people.find((p) => p.role === 'owner').pin);
  return r;
}

/** Takes the login and the diary off this device. */
export function wipe(message = '') {
  const aside = localStorage.getItem(ASIDE);
  for (const k of [LOGIN, SYNC, ASIDE, DIARY_KEY]) localStorage.removeItem(k);
  if (aside) localStorage.setItem(DIARY_KEY, aside);
  me = null; setOpened(false);
  if (message) sessionStorage.setItem('become.msg', message);
  history.replaceState(null, '', '/');
  location.reload();
}
export async function logout() { await rpc('logout', { token: me.token }); wipe(); }

/* ---------------------------------------------------------------- online saving */
let hooks = { idle: () => true, changed() {}, refused() {}, locked() {} };
let state = ''; let running = null; let again = false; let timer = 0;
export const unsent = () => (me ? outgoing(getDB(), read(SYNC)?.base || {}, me.role).length : 0);
export const online = () => state;
const idle = async () => { while (!hooks.idle()) await new Promise((ok) => { setTimeout(ok, 400); }); };

async function round() {
  const { base = {}, since = 0 } = read(SYNC) || {};
  const rows = outgoing(getDB(), base, me.role).slice(0, 200);
  const sent = structuredClone(rows); const who = me.token;
  const r = await rpc('sync', { token: who, since, rows: sent });
  if (me?.token !== who) return false;
  if (r.error === 'signed_out') { wipe('This device was logged out.'); return false; }
  if (r.error) { state = 'offline'; return false; }
  let got = incoming(getDB(), base, sent, r, since);
  if (got.apply) { await idle(); if (me?.token !== who) return false; got = incoming(getDB(), base, sent, r, since); }
  if (got.apply) setDB(got.apply(getDB()));
  write(SYNC, { base: got.base, since: got.since });
  state = 'ok';
  if (got.apply) hooks.changed();
  if (got.refused) hooks.refused();
  if (r.name !== me.name || r.role !== me.role) { me = { ...me, name: r.name, role: r.role }; write(LOGIN, me); }
  if (r.pin_ver !== me.pin_ver) { me = { ...me, pin_ver: r.pin_ver, check: '' }; write(LOGIN, me); hooks.locked(); return false; }
  return r.more || ((r.saved.length > 0 || r.back.length > 0) && outgoing(getDB(), got.base, me.role).length > 0);
}
export function sync() {
  if (!me) return Promise.resolve();
  if (running) { again = true; return running; }
  const work = async () => { do { again = false; for (let n = 0; n < 40 && await round(); n++); } while (again && state === 'ok' && me); };
  running = (navigator.locks ? navigator.locks.request('become-sync', work) : work()).catch(() => { state = 'offline'; }).finally(() => { running = null; });
  return running;
}
export const soon = () => { clearTimeout(timer); timer = setTimeout(sync, 1200); };
export function startSync(h) {
  hooks = { ...hooks, ...h };
  addEventListener('diary-saved', soon);
  addEventListener('online', sync);
  document.addEventListener('visibilitychange', sync); // also when leaving, so nothing waits on this device
  setInterval(() => { if (!document.hidden) sync(); }, 20000);
  sync();
}
export const hasDiary = () => { const d = getDB(); return entries(d).size > 1; };
