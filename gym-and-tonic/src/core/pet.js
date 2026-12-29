// Your sport pet: which one it is, and how grown up. It grows from 0 to 100% of the way to your goal weight.
import { progress } from './goal.js';

export const PETS = { running: 'Running', football: 'Football', badminton: 'Badminton', swimming: 'Swimming', cycling: 'Cycling', hiking: 'Hiking' };
export const STAGES = ['Newborn', 'Baby', 'Young', 'Strong', 'Fully grown'];
export const petOf = (p) => (p && Object.hasOwn(PETS, p.pet || '') ? p.pet : 'running');

/**
 * How far the pet has grown. `points` are the weigh-ins, oldest first: [{ date, kg }].
 * It goes by your best weigh-in since the goal was set, so a heavier day never makes it smaller.
 */
export function growth(p, points) {
  const now = points.at(-1)?.kg;
  if (!p?.goalKg || !now) return { pct: 0, stage: 0 };
  const goal = p.goalKg; const start = p.startKg || points[0].kg;
  const since = p.goalAt ? points.filter((x) => x.date >= p.goalAt).map((x) => x.kg) : [];
  const best = (start > goal ? Math.min : Math.max)(now, ...since);
  const pct = progress(start, best, goal);
  return { pct, stage: Math.floor(pct / 25) };
}
