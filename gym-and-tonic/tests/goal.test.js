import test from 'node:test';
import assert from 'node:assert/strict';
import { targets, AIMS } from '../src/core/goal.js';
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
