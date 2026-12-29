// Turns your goal into daily targets. Plain arithmetic, no AI.
// Resting burn: Mifflin–St Jeor equation. Then movement, then the goal's plus or minus.
export const AIMS = {
  lose: { name: 'Lose fat', sub: 'Keep muscle, drop weight slowly', kcal: 0.85, protein: 2, fat: 0.27, tip: 'Eat a little less than you burn. Plenty of protein protects your muscle.' },
  muscle: { name: 'Build muscle', sub: 'Gain size with a small surplus', kcal: 1.1, protein: 1.8, fat: 0.25, tip: 'Eat a little more than you burn, and add weight or reps over time.' },
  lean: { name: 'Lean muscle', sub: 'More muscle at the same weight', kcal: 1, protein: 1.8, fat: 0.27, tip: 'Eat about what you burn, with plenty of protein to build muscle.' },
  strong: { name: 'Get stronger', sub: 'Lift heavier', kcal: 1.05, protein: 1.8, fat: 0.28, tip: 'Eat just above what you burn, and rest well between heavy days.' },
  sport: { name: 'Play a sport better', sub: 'Fuel for training and matches', kcal: 1.03, protein: 1.6, fat: 0.24, tip: 'More carbs: they fuel your running and playing. Eat most of them around training.' },
  fit: { name: 'Stay fit', sub: 'Hold your weight, feel good', kcal: 1, protein: 1.4, fat: 0.28, tip: 'Eat about what you burn, and stay regular.' },
};
/** Fitness goals to pick from, as many as you like. You can add your own too. */
export const GOALS = { 'Lean muscle': 'More muscle, less fat', Flexibility: 'Stretch further', Mobility: 'Move your joints freely', 'Cardio strength': 'A stronger heart, more stamina', 'Get stronger': 'Lift heavier', 'Stay fit': 'Feel good every day', 'Play a sport better': 'More speed and energy' };
/** What the food target works towards: the goal weight decides, then the goals you picked. */
export function aimOf({ goalKg, aims = [] }, kg) {
  if (goalKg && kg && Math.abs(goalKg - kg) >= 0.5) return goalKg < kg ? 'lose' : 'muscle';
  if (aims.includes('Lean muscle') || aims.includes('Get stronger')) return 'lean';
  return aims.includes('Play a sport better') ? 'sport' : 'fit';
}
/** The lightest healthy weight for a height (BMI 18.5), or 0 when the height isn't known. */
export const lightest = (cm) => (cm ? Math.ceil(18.5 * (cm / 100) ** 2) : 0);
/** How far along the way from the starting weight to the goal, 0 to 100. */
export const progress = (start, now, goal) => (start === goal ? 100 : Math.round(Math.min(1, Math.max(0, (start - now) / (start - goal))) * 100));
export const JOBS = { sit: ['Mostly sitting', 1.3], feet: ['On my feet', 1.45], hard: ['Physical work', 1.6] };
export const SEXES = { m: ['Male', 5], f: ['Female', -161], x: ['Rather not say', -78] };

const to = (n, step) => Math.round(n / step) * step;

export function targets({ aim, sex, age, cm, kg, job, days, goalKg }) {
  const a = AIMS[aim];
  const rest = 10 * kg + 6.25 * cm - 5 * age + SEXES[sex][1];
  const burn = rest * (JOBS[job][1] + 0.035 * days);
  const m2 = (cm / 100) ** 2;
  let factor = a.kcal; let note = '';
  // No calorie cut for teenagers or anyone already underweight.
  if (aim === 'lose' && age < 18) { factor = 1; note = 'You’re under 18, so this doesn’t cut your food. Please plan weight loss with a doctor.'; }
  else if (aim === 'lose' && kg / m2 < 18.5) { factor = 1; note = 'Your weight is already low for your height, so this doesn’t cut your food. Please talk to a doctor first.'; }
  else if (aim === 'lose' && goalKg && goalKg < lightest(cm)) { factor = 1; note = 'Your goal weight is low for your height, so this doesn’t cut your food. Please talk to a doctor first.'; }
  const kcal = to(Math.max(burn * factor, rest, sex === 'm' ? 1500 : 1200), 10);
  const p = to(Math.min(kg, 27 * m2) * a.protein, 5); // very heavy bodies don't need protein for every kilo
  const f = to(Math.max((kcal * a.fat) / 9, 40), 5);
  const c = Math.max(50, to((kcal - p * 4 - f * 9) / 4, 5));
  return { target: { kcal, p, c, f }, burn: to(burn, 10), note };
}

export const totals = (list) => list.reduce((t, x) => ({ kcal: t.kcal + x.kcal, p: t.p + x.p, c: t.c + x.c, f: t.f + x.f }), { kcal: 0, p: 0, c: 0, f: 0 });
export const scale = (x, q) => ({ ...x, kcal: Math.round(x.kcal * q), p: Math.round(x.p * q), c: Math.round(x.c * q), f: Math.round(x.f * q) });
