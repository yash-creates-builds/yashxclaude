import test from 'node:test';
import assert from 'node:assert/strict';
import { growth, petOf, PETS } from '../src/core/pet.js';
import { pet } from '../src/ui/pet.js';
import { tidy } from '../src/core/db.js';

const at = (...kgs) => kgs.map((kg, i) => ({ date: `2027-01-0${i + 1}`, kg }));
const lose = { goalKg: 70, startKg: 80, goalAt: '2027-01-01' };

test('a pet grows in five steps, whether you lose or gain', () => {
  assert.deepEqual([80, 77.6, 77.5, 75, 72.5, 70, 69].map((kg) => growth(lose, at(80, kg)).stage), [0, 0, 1, 2, 3, 4, 4]);
  assert.equal(growth({ goalKg: 80, startKg: 70, goalAt: '2027-01-01' }, at(70, 75)).stage, 2);
});
test('a heavier day never makes it smaller, but older weigh-ins don’t count', () => {
  assert.equal(growth(lose, at(80, 75, 78)).stage, 2);
  assert.equal(growth({ ...lose, goalAt: '2027-01-02' }, at(71, 80, 79)).pct, 10);
});
test('no goal or no weight: a newborn', () => {
  for (const [p, w] of [[null, at(80)], [{ goalKg: null }, at(80)], [lose, []]]) assert.deepEqual(growth(p, w), { pct: 0, stage: 0 });
  assert.equal(growth({ goalKg: 70, startKg: null }, at(80, 75)).stage, 2); // the goal came before the first weigh-in
});
test('the chosen pet is kept, nonsense is not', () => {
  assert.equal(tidy({ profile: { pet: 'hiking' } }).profile.pet, 'hiking');
  assert.equal(tidy({ profile: { pet: 'constructor' } }).profile, null);
  assert.equal(petOf({ pet: 'toString' }), 'running');
  const old = tidy({ profile: { aims: ['Flexibility'], goalKg: 70, startKg: 80 } }).profile;
  assert.deepEqual(Object.keys(old), ['aims', 'goalKg', 'startKg']); // unchanged, so it isn't sent again
});
test('every pet draws at every stage, still and moving', () => {
  for (const id of Object.keys(PETS)) for (let s = 0; s < 5; s++) for (const move of [false, true]) assert.doesNotMatch(pet(id, s, { move }), /NaN|undefined|Infinity/, `${id} ${s}`);
});
