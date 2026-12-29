// The diary: one JSON object in the browser's own storage, so it opens without internet. platform/cloud.js keeps it in step with the server.
import { CATALOG } from './exercises.js';
import { AIMS, SEXES, JOBS } from './goal.js';
import { PETS } from './pet.js';

const OLD_AIMS = { muscle: 'Lean muscle', strong: 'Get stronger', sport: 'Play a sport better', fit: 'Stay fit' }; // before several goals were possible
import { isDate } from './dates.js';

export const DIARY_KEY = 'gymandtonic.db'; // the app's first name. Never change it: existing diaries are saved under it
const fresh = () => ({ v: 1, settings: { goal: 4 }, attendance: [], workouts: [], payments: [], custom: [], food: [], profile: null });

let db = fresh();
let before = null; // one step of undo
let onFail = () => {};

export const getDB = () => db;
export const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
export const onSaveFail = (fn) => { onFail = fn; };

const num = (x, max) => (typeof x === 'number' && Number.isFinite(x) && x >= 0 && x <= max ? x : null);
const str = (x, max = 60) => (typeof x === 'string' ? x.slice(0, max) : '');
const arr = (x) => (Array.isArray(x) ? x : []);
const id = (x) => (/^[\w-]{1,60}$/.test(x) ? x : uid());

const macros = (x) => ({ kcal: num(x?.kcal, 20000) || 0, p: num(x?.p, 2000) || 0, c: num(x?.c, 4000) || 0, f: num(x?.f, 2000) || 0 });
function tidyProfile(p) {
  if (!p || typeof p !== 'object') return null;
  // Two halves, each optional: what you want (goals, goal weight), and what the food target needs to know about you.
  const aims = Array.isArray(p.aims) ? [...new Set(p.aims.map((x) => str(x, 40).trim()).filter(Boolean))].slice(0, 20) : OLD_AIMS[p.aim] ? [OLD_AIMS[p.aim]] : [];
  const want = { aims, goalKg: num(p.goalKg, 400) || null, startKg: num(p.startKg, 400) || null,
    // Only there once set, so a profile saved before pets existed still counts as unchanged.
    ...(isDate(p.goalAt) ? { goalAt: p.goalAt } : {}), ...(Object.hasOwn(PETS, str(p.pet)) ? { pet: p.pet } : {}) };
  const [age, cm, kg, days] = [num(p.age, 100), num(p.cm, 250), num(p.kg, 400), num(p.days, 7)];
  if (p.aim in AIMS && p.sex in SEXES && p.job in JOBS && age && cm && kg && days) return { ...want, aim: p.aim, sport: str(p.sport, 40), sex: p.sex, job: p.job, age, cm, kg, days, target: macros(p.target), own: p.own === true };
  return aims.length || want.goalKg || want.pet ? want : null;
}

/** Keeps only well-formed data, so a damaged or hand-edited backup can never break the app. */
export function tidy(raw) {
  const goal = Math.round(num(raw?.settings?.goal, 7) || 4);
  return {
    v: 1,
    settings: { goal },
    attendance: [...new Set(arr(raw?.attendance).filter(isDate))].sort(),
    workouts: arr(raw?.workouts).filter((w) => isDate(w?.date)).map((w) => ({
      id: id(w.id), date: w.date, startedAt: num(w.startedAt, 1e14) || 0, endedAt: num(w.endedAt, 1e14), bodyKg: num(w.bodyKg, 400),
      activity: str(w.activity, 40), who: ['trainer', 'alone'].includes(w.who) ? w.who : '', minutes: num(w.minutes, 1440),
      exercises: arr(w.exercises).filter((e) => e && typeof e.exId === 'string').map((e) => ({
        id: id(e.id), exId: id(e.exId), sets: arr(e.sets).filter(Boolean).map((s) => ({ n: num(s.n, 9999), kg: num(s.kg, 2000) })),
      })),
    })),
    payments: arr(raw?.payments).filter((p) => isDate(p?.from) && isDate(p?.to) && isDate(p?.paidOn)).map((p) => ({
      id: id(p.id), amount: num(p.amount, 1e7) || 0, from: p.from, to: p.to, paidOn: p.paidOn, months: num(p.months, 60), mode: str(p.mode, 20), note: str(p.note, 80),
    })),
    custom: arr(raw?.custom).filter((c) => c && typeof c.id === 'string' && c.name).map((c) => ({
      id: id(c.id), name: str(c.name, 40), group: str(c.group, 20) || 'Mine', unit: ['reps', 'min', 'sec'].includes(c.unit) ? c.unit : 'reps',
    })),
    food: arr(raw?.food).filter((x) => isDate(x?.date) && x.name).map((x) => ({ id: id(x.id), date: x.date, at: num(x.at, 1e14) || 0, name: str(x.name), portion: str(x.portion), ...macros(x) })),
    profile: tidyProfile(raw?.profile),
  };
}

function save() {
  try { localStorage.setItem(DIARY_KEY, JSON.stringify(db)); } catch { onFail(); }
  globalThis.dispatchEvent?.(new Event('diary-saved'));
}
export function load() {
  db = fresh();
  try { const raw = localStorage.getItem(DIARY_KEY); if (raw) db = tidy(JSON.parse(raw)); } catch { /* unreadable: start clean */ }
}
/** Every change goes through here: remember the old diary (for Undo), change it, save it. */
export function change(fn, { undoable = true } = {}) {
  if (undoable) before = JSON.stringify(db);
  const r = fn(db);
  save();
  return r;
}
export function undo() {
  if (!before) return false;
  db = JSON.parse(before);
  before = null;
  save();
  return true;
}
/** Changes that came from another device. Undo must not reach back past them. */
export function setDB(next) { db = next; before = null; save(); }
export function replaceAll(raw) { change(() => {}); db = tidy(raw); save(); }

// A second open tab must not overwrite this one with old data.
globalThis.addEventListener?.('storage', (e) => { if (e.key === DIARY_KEY) { load(); dispatchEvent(new Event('diary-changed')); } });

/* ---------------------------------------------------------------- lookups */
const byId = new Map(CATALOG.map((x) => [x.id, x]));
export const exercise = (exId) => byId.get(exId) || db.custom.find((c) => c.id === exId) || { id: exId, name: exId, group: 'Mine', unit: 'reps' };
export const workout = (wid) => db.workouts.find((w) => w.id === wid);
export const sorted = () => [...db.workouts].sort((a, b) => b.date.localeCompare(a.date) || b.startedAt - a.startedAt);
/** Not finished yet. Goes by hours, not by date, so a late session survives midnight and a forgotten one ends by itself. */
export const isRunning = (w) => !w.endedAt && Date.now() - w.startedAt < 12 * 36e5;
export const running = () => sorted().find(isRunning);
export const lastWeight = () => sorted().find((w) => w.bodyKg)?.bodyKg ?? null;

export const present = (d, date) => { if (!d.attendance.includes(date)) { d.attendance.push(date); d.attendance.sort(); } };
export function addCustom(d, name, group = 'Mine', unit = 'reps') {
  const same = [...CATALOG, ...d.custom].find((x) => x.name.toLowerCase() === name.toLowerCase());
  if (same) return same;
  const ex = { id: 'c_' + uid(), name: name.slice(0, 40), group, unit };
  d.custom.push(ex);
  return ex;
}
