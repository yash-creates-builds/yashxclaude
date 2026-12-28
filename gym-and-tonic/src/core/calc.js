// Pure sums: no screen, no storage. Tested in tests/.
import { addDays, addMonths, daysBetween, weekStart } from './dates.js';

/** Days this week (Mon–Sun) you were at the gym. */
export const weekCount = (days, iso) => {
  const a = weekStart(iso); const b = addDays(a, 6);
  return days.filter((d) => d >= a && d <= b).length;
};

/** Which gym day `date` is: 1 for your first. A day you haven't marked yet counts as the next one. */
export const dayNumber = (days, date) => days.filter((d) => d < date).length + 1;

/** Weeks in a row you hit your goal. The running week counts once it is hit, and never breaks the streak. */
export function weekStreak(days, goal, now) {
  let w = weekStart(now);
  let n = weekCount(days, w) >= goal ? 1 : 0;
  for (w = addDays(w, -7); weekCount(days, w) >= goal; w = addDays(w, -7)) n++;
  return n;
}

/** Last paid day: 1 month from 5 Jan covers up to 4 Feb. */
export const paidUntil = (from, months) => addDays(addMonths(from, months), -1);

/** Where the membership stands today. Back-to-back payments join into one stretch. */
export function membership(payments, now) {
  const list = [...payments].sort((a, b) => a.from.localeCompare(b.from));
  if (!list.length) return { state: 'none' };
  let until = null;
  for (const p of list) {
    if (until === null) { if (p.from <= now && p.to >= now) until = p.to; }
    else if (p.from <= addDays(until, 1) && p.to > until) until = p.to;
  }
  if (until) { const left = daysBetween(now, until); return { state: left <= 5 ? 'soon' : 'active', until, left }; }
  const next = list.find((p) => p.from > now);
  if (next) return { state: 'upcoming', from: next.from, until: next.to };
  const last = list.reduce((m, p) => (p.to > m ? p.to : m), '');
  return { state: 'expired', until: last, left: daysBetween(now, last) };
}

/** A new payment starts the day after the old one ends, or today. */
export function nextStart(payments, now) {
  const last = payments.reduce((m, p) => (p.to > m ? p.to : m), '');
  return last >= now ? addDays(last, 1) : now;
}

export const costPerVisit = (p, days, now) => {
  const n = days.filter((d) => d >= p.from && d <= p.to && d <= now).length;
  return n ? { n, each: p.amount / n } : { n: 0, each: null };
};

const filled = (sets) => sets.filter((s) => s.n || s.kg);
export const volume = (w) => w.exercises.reduce((t, e) => t + e.sets.reduce((s, x) => s + (x.n || 0) * (x.kg || 0), 0), 0);
export const setCount = (w) => w.exercises.reduce((t, e) => t + filled(e.sets).length, 0);

/** What you did last time on this exercise, before this workout. */
export function lastTime(workouts, exId, w) {
  const before = workouts.filter((x) => x.id !== w.id && (x.date < w.date || (x.date === w.date && x.startedAt < w.startedAt)))
    .sort((a, b) => b.date.localeCompare(a.date) || b.startedAt - a.startedAt);
  for (const x of before) {
    const sets = filled(x.exercises.filter((e) => e.exId === exId).flatMap((e) => e.sets));
    if (sets.length) return { date: x.date, sets };
  }
  return null;
}

/** True when this workout has your heaviest weight ever on the exercise (needs an earlier time to beat). */
export function isBest(workouts, exId, w) {
  const top = (list) => Math.max(0, ...list.flatMap((x) => x.exercises.filter((e) => e.exId === exId).flatMap((e) => e.sets.filter((s) => s.n).map((s) => s.kg || 0))));
  const old = top(workouts.filter((x) => x.id !== w.id && (x.date < w.date || (x.date === w.date && x.startedAt < w.startedAt))));
  return old > 0 && top([w]) > old;
}

/** "40 kg × 10, 10, 8" — sets with the same weight share one label. */
export function setsText(sets, unit = 'reps') {
  const list = filled(sets);
  if (unit !== 'reps') return list.map((s) => `${s.n} ${unit}`).join(', ');
  const parts = [];
  for (const s of list) {
    const last = parts.at(-1);
    if (last && last.kg === s.kg) last.n.push(s.n ?? '–'); else parts.push({ kg: s.kg, n: [s.n ?? '–'] });
  }
  return parts.map((p) => (p.kg ? `${p.kg} kg × ${p.n.join(', ')}` : `${p.n.join(', ')} reps`)).join(' · ');
}
