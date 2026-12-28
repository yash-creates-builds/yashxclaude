// Works out what this device must send, and fits in what others changed. No network in here, so it can be tested.
// `base` remembers each entry as the server last had it: { "kind/id": { r: revision, h: hash or null when deleted, x: exercise hashes } }.
import { tidy } from './db.js';

const LISTS = ['workouts', 'payments', 'custom', 'food'];
export const WRITES = { owner: [...LISTS, 'attendance', 'settings', 'profile'], trainer: ['workouts', 'custom', 'attendance'] };

const canon = (x) => (Array.isArray(x) ? `[${x.map(canon)}]` : x && typeof x === 'object' ? `{${Object.keys(x).sort().map((k) => `${k}:${canon(x[k])}`)}}` : JSON.stringify(x));
/** Short fingerprint that ignores the order of keys. */
export function hash(x) {
  let a = 0xdeadbeef; let b = 0x41c6ce57;
  for (const ch of canon(x)) { const c = ch.codePointAt(0); a = Math.imul(a ^ c, 2654435761); b = Math.imul(b ^ c, 1597334677); }
  a = Math.imul(a ^ (a >>> 16), 2246822507) ^ Math.imul(b ^ (b >>> 13), 3266489909); b = Math.imul(b ^ (b >>> 16), 2246822507) ^ Math.imul(a ^ (a >>> 13), 3266489909);
  return (4294967296 * (2097151 & b) + (a >>> 0)).toString(36);
}
const keyOf = (k, i) => `${k}/${i}`;
const mark = (k, r, d) => ({ r, h: d === null ? null : hash(d), ...(k === 'workouts' && d ? { x: Object.fromEntries((d.exercises || []).map((e) => [e.id, hash(e)])) } : {}) });

/** The diary as separate entries. */
export function entries(db) {
  const m = new Map(); const put = (k, i, d) => m.set(keyOf(k, i), { k, i, d });
  for (const k of LISTS) for (const x of db[k]) put(k, x.id, x);
  for (const d of db.attendance) put('attendance', d, true);
  put('settings', 'main', db.settings);
  if (db.profile) put('profile', 'main', db.profile);
  return m;
}
function place(db, k, i, d) {
  if (LISTS.includes(k)) { const at = db[k].findIndex((x) => x.id === i); if (at >= 0) db[k].splice(at, 1, ...(d ? [d] : [])); else if (d) db[k].push(d); }
  else if (k === 'attendance') { db.attendance = db.attendance.filter((x) => x !== i); if (d) db.attendance.push(i); }
  else if (k === 'settings') { if (d) db.settings = d; }
  else if (k === 'profile') db.profile = d;
}

/** Everything that differs from what the server has. */
export function outgoing(db, base, role) {
  const now = entries(db); const out = [];
  for (const [key, { k, i, d }] of now) if (WRITES[role].includes(k) && base[key]?.h !== hash(d)) out.push({ k, i, d, b: base[key]?.r || 0 });
  for (const [key, was] of Object.entries(base)) {
    const cut = key.indexOf('/'); const k = key.slice(0, cut);
    if (was.h !== null && !now.has(key) && WRITES[role].includes(k)) out.push({ k, i: key.slice(cut + 1), d: null, b: was.r });
  }
  return out;
}

/** Two people changed the same session: keep both people's exercises. */
export function mergeWorkout(mine, theirs, was = {}) {
  const old = was.x || {}; const my = new Map(mine.exercises.map((e) => [e.id, e]));
  const list = [];
  for (const t of theirs.exercises) {
    const m = my.get(t.id); my.delete(t.id);
    if (m) list.push(hash(m) !== old[t.id] ? m : t);
    else if (!(t.id in old) || hash(t) !== old[t.id]) list.push(t); // else: I removed it
  }
  for (const m of my.values()) if (!(m.id in old) || hash(m) !== old[m.id]) list.push(m); // else: they removed it
  return { ...theirs, endedAt: theirs.endedAt ?? mine.endedAt, bodyKg: theirs.bodyKg ?? mine.bodyKg, minutes: theirs.minutes ?? mine.minutes, exercises: list };
}

/**
 * Reads the server's answer. → { base, since, apply, refused }
 * `apply(db)` returns the updated diary, or is null when nothing on this device changes.
 */
export function incoming(db, base, sent, answer, since) {
  const next = { ...base }; const now = entries(db); const mineRev = new Map();
  const sentBy = new Map(sent.map((r) => [keyOf(r.k, r.i), r]));
  for (const { k, i, r } of answer.saved) { const key = keyOf(k, i); mineRev.set(key, r); if (r) next[key] = mark(k, r, sentBy.get(key).d); else delete next[key]; }
  const edits = [];
  const turned = answer.back.length; // these come first, and count even when the revision is one we knew: the server said no
  for (const [n, { k, i, r, d }] of [...answer.back, ...answer.rows].entries()) {
    const key = keyOf(k, i);
    if (mineRev.get(key) === r || (n >= turned && next[key]?.r >= r)) continue;
    const was = next[key]; const here = now.get(key)?.d ?? null;
    next[key] = mark(k, r, d);
    const same = here === null ? d === null : d !== null && hash(here) === next[key].h;
    if (same) continue;
    const dirty = here !== null && was?.h !== hash(here);
    edits.push([k, i, k === 'workouts' && dirty && d ? mergeWorkout(here, d, was) : d]);
  }
  for (const r of answer.rows) since = Math.max(since, r.r);
  const apply = edits.length ? (cur) => {
    const c = structuredClone(cur);
    for (const [k, i, d] of edits) place(c, k, i, structuredClone(d));
    const t = tidy(c); const kept = entries(t);
    for (const [k, i, d] of edits) if (d !== null && !kept.has(keyOf(k, i))) delete next[keyOf(k, i)]; // unreadable here: leave the server's copy alone
    return t;
  } : null;
  return { base: next, since, apply, refused: answer.back.some((r) => r.no) };
}
