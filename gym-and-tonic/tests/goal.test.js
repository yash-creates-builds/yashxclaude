import test from 'node:test';
import assert from 'node:assert/strict';
import { targets, AIMS, aimOf, progress, lightest } from '../src/core/goal.js';
import { FOODS } from '../src/core/foods.js';
import { tidy } from '../src/core/db.js';

const me = { aim: 'fit', sex: 'm', age: 28, cm: 175, kg: 75, job: 'sit', days: 4 };
const cal = (t) => t.p * 4 + t.c * 4 + t.f * 9;
test('targets', () => {
  const fit = targets(me);
  assert.equal(fit.burn, 2460); // (750 + 1093.75 - 140 + 5) × 1.44
  assert.equal(fit.target.kcal, 2460);
  assert.ok(targets({ ...me, aim: 'lose' }).target.kcal < fit.target.kcal);
  assert.ok(targets({ ...me, aim: 'muscle' }).target.kcal > fit.target.kcal);
  for (const aim of Object.keys(AIMS)) { const { target } = targets({ ...me, aim }); assert.ok(Math.abs(cal(target) - target.kcal) < 45, aim); }
});
test('no calorie cut for teens or underweight', () => {
  for (const x of [{ age: 16 }, { kg: 50 }]) {
    const lose = targets({ ...me, ...x, aim: 'lose' });
    assert.ok(lose.note); assert.equal(lose.target.kcal, targets({ ...me, ...x }).target.kcal);
  }
});
test('food list: calories match the macros', () => {
  for (const f of FOODS) assert.ok(Math.abs(cal(f) - f.kcal) <= Math.max(15, f.kcal * 0.12), `${f.name}: ${f.kcal} vs ${cal(f)}`);
});
test('a broken backup is cleaned, not trusted', () => {
  const t = tidy({ attendance: ['2027-02-31', '2027-01-01', 5], workouts: [{ date: 'x' }, { id: '"><b>', date: '2027-01-01', exercises: [{ exId: 'squat', sets: [{ n: 'a', kg: 5 }] }] }], food: [{ date: '2027-01-01', name: 'Roti', kcal: -4 }], profile: { aim: 'zzz' } });
  assert.deepEqual(t.attendance, ['2027-01-01']);
  assert.equal(t.workouts.length, 1);
  assert.match(t.workouts[0].id, /^\w+$/);
  assert.deepEqual(t.workouts[0].exercises[0].sets, [{ n: null, kg: 5 }]);
  assert.equal(t.food[0].kcal, 0);
  assert.equal(t.profile, null);
});

test('several goals at once: the goal weight decides the food', () => {
  const aims = ['Lean muscle', 'Mobility'];
  assert.equal(aimOf({ goalKg: 70, aims }, 75), 'lose');
  assert.equal(aimOf({ goalKg: 80, aims }, 75), 'muscle');
  assert.equal(aimOf({ goalKg: 75, aims }, 75), 'lean');
  assert.equal(aimOf({ goalKg: null, aims: ['Play a sport better'] }, 75), 'sport');
  assert.equal(aimOf({ goalKg: null, aims: [] }, 75), 'fit');
  assert.deepEqual([progress(80, 80, 70), progress(80, 75, 70), progress(80, 60, 70), progress(80, 82, 70), progress(60, 65, 70)], [0, 50, 100, 0, 50]);
});
test('no calorie cut towards an unhealthy goal weight', () => {
  assert.equal(lightest(175), 57); assert.equal(lightest(null), 0);
  const low = targets({ ...me, aim: 'lose', goalKg: 50 });
  assert.ok(low.note); assert.equal(low.target.kcal, targets(me).target.kcal);
  assert.equal(targets({ ...me, aim: 'lose', goalKg: 70 }).note, '');
});
test('goals survive saving, with or without a food target; older diaries keep theirs', () => {
  const want = { aims: ['Lean muscle', 'Touch my toes'], goalKg: 70, startKg: 75 };
  assert.deepEqual(tidy({ profile: want }).profile, want);
  const food = { ...me, aim: 'lose', sport: '', target: { kcal: 2000, p: 1, c: 2, f: 3 }, own: false };
  assert.deepEqual(tidy({ profile: { ...food, ...want } }).profile, { ...food, ...want });
  assert.deepEqual(tidy({ profile: { ...food, aim: 'sport' } }).profile.aims, ['Play a sport better']);
  assert.equal(tidy({ profile: { aims: ['', 5], goalKg: 'x' } }).profile, null);
});
