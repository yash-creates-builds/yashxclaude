import test from 'node:test';
import assert from 'node:assert/strict';
import { tidy } from '../src/core/db.js';
import { outgoing, incoming, mergeWorkout, hash } from '../src/core/sync.js';

const ex = (id, n = 8) => ({ id, exId: 'squat', sets: [{ n, kg: 40 }] });
const w = (id, exercises = [], more = {}) => ({ id, date: '2026-12-28', startedAt: 1, endedAt: null, bodyKg: 70, activity: 'Weightlifting', who: 'alone', minutes: null, exercises, ...more });
const J = (x) => JSON.parse(JSON.stringify(x));

/** A stand-in for become_sync, close to the real rules. */
class Server {
  rev = 0; m = new Map();
  sync(since, rows) {
    const saved = []; const back = [];
    for (const { k, i, d, b } of J(rows)) {
      const key = `${k}/${i}`; const o = this.m.get(key);
      if (o && hash(o.d) === hash(d)) saved.push({ k, i, r: o.r });
      else if (!o && d === null) saved.push({ k, i, r: 0 });
      else if (o && o.r !== b) back.push(J({ k, i, r: o.r, d: o.d }));
      else { this.m.set(key, { k, i, d, r: ++this.rev }); saved.push({ k, i, r: this.rev }); }
    }
    return { saved, back, rows: J([...this.m.values()].filter((x) => x.r > since).sort((a, b) => a.r - b.r)) };
  }
}
class Device {
  constructor(s, role = 'owner', raw = {}) { this.s = s; this.role = role; this.db = tidy(raw); this.base = {}; this.since = 0; }
  sync(during) {
    for (let n = 0; n < 6; n++) {
      const sent = J(outgoing(this.db, this.base, this.role)); const a = this.s.sync(this.since, sent);
      if (!n) during?.(this.db);
      const got = incoming(this.db, this.base, sent, a, this.since);
      if (got.apply) this.db = got.apply(this.db);
      this.base = got.base; this.since = got.since;
      if (!outgoing(this.db, this.base, this.role).length) return;
    }
    assert.fail('never settles');
  }
}
const pair = (raw) => { const s = new Server(); const a = new Device(s, 'owner', raw); a.sync(); const b = new Device(s, 'trainer'); b.sync(); return [s, a, b]; };
const full = { workouts: [w('w1', [ex('e1')])], attendance: ['2026-12-28'], settings: { goal: 5 }, payments: [{ id: 'p', from: '2026-12-01', to: '2027-01-01', paidOn: '2026-12-01', amount: 1 }], food: [{ id: 'f', date: '2026-12-28', name: 'Dal', kcal: 1 }] };

test('an existing diary moves online and to a second device', () => {
  const s = new Server(); const a = new Device(s, 'owner', full); a.sync();
  const b = new Device(s); b.sync();
  assert.deepEqual(b.db, a.db); assert.equal(b.db.settings.goal, 5);
});
test('a trainer never sends anything outside workouts', () => {
  const s = new Server(); const t = new Device(s, 'trainer', full);
  assert.deepEqual([...new Set(outgoing(t.db, {}, 'trainer').map((r) => r.k))].sort(), ['attendance', 'workouts']);
});
test('key order does not count as a change', () => assert.equal(hash({ a: 1, b: { c: 2, d: 3 } }), hash({ b: { d: 3, c: 2 }, a: 1 })));
test('both log in the same session at once', () => {
  const [, a, b] = pair(full);
  a.db.workouts[0].exercises.push(ex('mine')); b.db.workouts[0].exercises.push(ex('theirs')); b.db.workouts[0].exercises[0].sets[0].n = 12;
  a.sync(); b.sync(); a.sync();
  assert.deepEqual(a.db.workouts[0].exercises.map((e) => e.id).sort(), ['e1', 'mine', 'theirs']);
  assert.equal(a.db.workouts[0].exercises.find((e) => e.id === 'e1').sets[0].n, 12); assert.deepEqual(a.db, b.db);
});
test('removing an exercise survives the other person’s edit', () => {
  const m = mergeWorkout(w('w', [ex('b')]), w('w', [ex('a'), ex('b'), ex('c')]), { x: { a: hash(ex('a')), b: hash(ex('b')) } });
  assert.deepEqual(m.exercises.map((e) => e.id), ['b', 'c']);
});
test('typing while the answer is on its way is not lost', () => {
  const [, a, b] = pair(full);
  a.db.workouts[0].exercises[0].sets[0].n = 9;
  a.sync((d) => { d.workouts[0].exercises[0].sets[0].n = 10; }); b.sync();
  assert.equal(b.db.workouts[0].exercises[0].sets[0].n, 10);
});
test('mark, unmark and mark a day again', () => {
  const [, a, b] = pair(full);
  a.db.attendance = []; a.sync(); b.sync(); assert.deepEqual(b.db.attendance, []);
  a.db.attendance = ['2026-12-28']; a.sync(); b.sync(); assert.deepEqual(b.db.attendance, ['2026-12-28']);
});
test('an entry this version cannot read stays on the server', () => {
  const [s, a] = pair(full);
  s.m.set('workouts/odd', { k: 'workouts', i: 'odd', d: { date: 'nonsense' }, r: ++s.rev });
  a.sync(); assert.equal(outgoing(a.db, a.base, 'owner').length, 0); assert.ok(s.m.get('workouts/odd').d);
});
test('a refused removal puts the entry back', () => {
  const [, , b] = pair(full);
  const was = structuredClone(b.db); b.db.workouts = [];
  const sent = J(outgoing(b.db, b.base, 'trainer')); assert.equal(sent.length, 1);
  const got = incoming(b.db, b.base, sent, { saved: [], rows: [], back: [{ k: 'workouts', i: 'w1', r: b.base['workouts/w1'].r, d: J(was.workouts[0]), no: true }] }, b.since);
  assert.ok(got.refused); assert.deepEqual(got.apply(b.db), was);
});
