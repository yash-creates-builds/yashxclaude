import test from 'node:test';
import assert from 'node:assert/strict';
import { addMonths, weekStart } from '../src/core/dates.js';
import { paidUntil, membership, nextStart, weekCount, weekStreak, setsText, costPerVisit, lastTime, isBest } from '../src/core/calc.js';
import { dayNumber } from '../src/core/calc.js';
import { period, daysIn } from '../src/ui/dots.js';
import { startSets } from '../src/core/sets.js';
import { tidy } from '../src/core/db.js';
import { ACTIVITIES, isGym } from '../src/core/activities.js';
import { exactExercise } from '../src/core/parse.js';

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

test('day number: gym days so far, the new day included', () => {
  assert.equal(dayNumber([], '2026-12-31'), 1);
  assert.equal(dayNumber(['2026-12-30'], '2026-12-31'), 2);
  assert.equal(dayNumber(['2026-12-30', '2026-12-31'], '2026-12-31'), 2); // marking today doesn't move it on
  assert.equal(dayNumber(['2026-12-30', '2026-12-31'], '2026-12-30'), 1); // an old session keeps its own number
  assert.equal(dayNumber(['2026-12-31'], '2027-01-01'), 2);
});
test('the dots: right length in every period', () => {
  assert.equal(period('year', '2026-05-05').size, 365);
  assert.equal(period('year', '2028-02-29').size, 366);
  assert.equal(period('month', '2028-02-10').size, 29);
  assert.deepEqual(period('week', '2027-01-01'), { from: '2026-12-28', size: 7 });
  assert.equal(daysIn(period('year', '2026-01-01')).at(-1), '2026-12-31');
});
test('sets: 3 of 8 to start, never less', () => {
  const n = (r) => r.sets.map((s) => `${s.n}@${s.kg ?? '-'}`).join(' ');
  assert.equal(n(startSets([])), '8@- 8@- 8@-');
  assert.deepEqual([n(startSets([{ n: null, kg: 40 }])), startSets([{ n: null, kg: 40 }]).raised], ['8@40 8@40 8@40', false]);
  assert.deepEqual([n(startSets([{ n: 10, kg: 40 }, { n: 6, kg: 45 }])), startSets([{ n: 10, kg: 40 }, { n: 6, kg: 45 }]).raised], ['10@40 8@45 8@45', true]);
  assert.equal(startSets([{ n: 10, kg: 1 }, { n: 10, kg: 1 }, { n: 10, kg: 1 }, { n: 9, kg: 1 }]).sets.length, 4);
  assert.equal(n(startSets([{ n: 20, kg: null }], 'min')), '20@-');
});
test('new session fields survive saving, old diaries still load', () => {
  const [a, b] = tidy({ workouts: [{ id: 'a', date: '2026-12-01', activity: 'Cricket', who: 'trainer', minutes: 90 }, { id: 'b', date: '2026-12-02', exercises: [{ exId: 'squat', sets: [{ n: 5, kg: 60 }] }] }] }).workouts;
  assert.deepEqual([a.activity, a.who, a.minutes], ['Cricket', 'trainer', 90]);
  assert.deepEqual([b.activity, b.who, b.minutes, b.exercises[0].sets], ['', '', null, [{ n: 5, kg: 60 }]]);
});
test('activities', () => {
  const all = Object.values(ACTIVITIES).flat();
  assert.equal(all.length, 206); assert.equal(new Set(all).size, 206);
  assert.ok(isGym('Weightlifting') && !isGym('Cricket') && all.every((n) => n.length <= 40));
});
test('typed names', () => {
  assert.equal(exactExercise('bench press')?.id, 'bench-press');
  assert.equal(exactExercise('Close stance squat thing'), null);
});
