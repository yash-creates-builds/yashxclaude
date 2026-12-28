// House rules for sets: every exercise starts at 3 sets of 8 reps, and never goes below that.
export const MIN_SETS = 3;
export const MIN_REPS = 8;
const START = { reps: [MIN_SETS, MIN_REPS], min: [1, 10], sec: [3, 30] }; // [sets, amount]
export const leastSets = (unit) => (unit === 'reps' ? MIN_SETS : 1);
export const least = (unit) => (unit === 'reps' ? MIN_REPS : 1);
export const stepOf = (unit) => (unit === 'sec' ? 5 : 1);

/** What you said, or nothing, → a full list of sets. `raised` is true when the minimum changed your numbers. */
export function startSets(said, unit = 'reps') {
  const [count, amount] = START[unit];
  let raised = false;
  const sets = said.map((s) => {
    if (s.n !== null && s.n < least(unit)) raised = true;
    return { n: Math.max(s.n ?? amount, least(unit)), kg: s.kg };
  });
  const want = said.length ? leastSets(unit) : count;
  if (said.length > 1 && said.length < want) raised = true;
  while (sets.length < want) sets.push({ ...(sets.at(-1) || { n: amount, kg: null }) });
  return { sets, raised };
}
