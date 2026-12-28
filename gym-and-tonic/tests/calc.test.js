import test from 'node:test';
import assert from 'node:assert/strict';
import { addMonths, weekStart } from '../src/core/dates.js';
import { paidUntil, membership, nextStart, weekCount, weekStreak, setsText, costPerVisit, lastTime, isBest } from '../src/core/calc.js';

test('month maths', () => {
  assert.equal(addMonths('2027-01-31', 1), '2027-02-28');
  assert.equal(paidUntil('2027-01-05', 1), '2027-02-04');
  assert.equal(paidUntil('2026-12-28', 12), '2027-12-27');
  assert.equal(weekStart('2027-01-03'), '2026-12-28');
});
test('membership states', () => {
  const p = [{ from: '2027-01-01', to: '2027-01-31' }, { from: '2027-02-01', to: '2027-02-28' }];
  assert.deepEqual(membership([], '2027-01-01'), { state: 'none' });
  assert.deepEqual(membership(p, '2027-01-10'), { state: 'active', until: '2027-02-28', left: 49 });
  assert.equal(membership(p, '2027-02-28').state, 'soon');
  assert.equal(membership(p, '2027-02-28').left, 0);
  assert.deepEqual(membership(p, '2027-03-02'), { state: 'expired', until: '2027-02-28', left: -2 });
  assert.equal(membership(p, '2026-12-01').state, 'upcoming');
  assert.equal(nextStart(p, '2027-01-10'), '2027-03-01');
  assert.equal(nextStart(p, '2027-03-10'), '2027-03-10');
});
test('weeks', () => {
  const days = ['2026-12-28', '2026-12-30', '2026-12-21', '2026-12-22', '2026-12-14', '2026-12-15'];
  assert.equal(weekCount(days, '2027-01-02'), 2);
  assert.equal(weekStreak(days, 2, '2027-01-02'), 3);
  assert.equal(weekStreak(days.slice(1), 2, '2027-01-02'), 2);
});
test('sets, last time, best', () => {
  assert.equal(setsText([{ n: 10, kg: 40 }, { n: 8, kg: 40 }, { n: 6, kg: 45 }]), '40 kg × 10, 8 · 45 kg × 6');
  assert.equal(setsText([{ n: 20, kg: null }], 'min'), '20 min');
  const a = { id: 'a', date: '2027-01-01', startedAt: 1, exercises: [{ exId: 'squat', sets: [{ n: 5, kg: 60 }] }] };
  const b = { id: 'b', date: '2027-01-03', startedAt: 2, exercises: [{ exId: 'squat', sets: [{ n: 5, kg: 65 }] }] };
  assert.equal(lastTime([a, b], 'squat', b).date, '2027-01-01');
  assert.equal(lastTime([a, b], 'squat', a), null);
  assert.equal(isBest([a, b], 'squat', b), true);
  assert.equal(isBest([a, b], 'squat', a), false);
  assert.deepEqual(costPerVisit({ from: '2027-01-01', to: '2027-01-31', amount: 1000 }, ['2027-01-01', '2027-01-03'], '2027-01-10'), { n: 2, each: 500 });
});
