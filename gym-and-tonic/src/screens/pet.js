// Your pet: it grows as you get closer to your goal weight.
import { screen, go, refresh } from '../ui/router.js';
import { subHead, pill, label } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { pet } from '../ui/pet.js';
import { weightPoints } from '../ui/weight-chart.js';
import { getDB, change } from '../core/db.js';
import { PETS, STAGES, growth, petOf } from '../core/pet.js';
import { toGo } from './goals.js';

const SEEN = 'gymandtonic.pet'; // the last stage shown on this device, so Today can say that it grew
const stamp = (p) => `${p?.goalKg}/${p?.startKg || ''}/`;
export const myPet = () => { const { profile: p, workouts } = getDB(); const points = weightPoints(workouts); return { id: petOf(p), now: points.at(-1)?.kg, ...growth(p, points) }; };
/** True once the pet has reached a stage you haven't seen yet. */
export function justGrew() {
  const p = getDB().profile; const { stage } = myPet(); if (!stage) return false;
  let was = ''; try { was = localStorage.getItem(SEEN) || ''; } catch { return false; }
  return !was.startsWith(stamp(p)) || Number(was.slice(stamp(p).length)) < stage;
}
const saw = (stage) => { try { localStorage.setItem(SEEN, stamp(getDB().profile) + stage); } catch { /* it will say so again */ } };
const LINE = ['Fast asleep', 'Up and about', 'Halfway there', 'Nearly there', 'Fully grown'];

screen('pet', {
  view() {
    const p = getDB().profile; const { id, now, pct, stage } = myPet(); const goal = p?.goalKg;
    const what = `${PETS[id]} pet, ${STAGES[stage].toLowerCase()}`;
    return `<main class="screen">${subHead('Your pet')}
      <section class="card mypet">${pet(id, stage, { move: true, title: what })}<h2>${LINE[stage]}</h2>
        ${goal && now ? `${pill(pct)}<div class="ends"><span>Now ${now} kg</span><span>${toGo(now, goal)}</span></div>`
    : `<p class="hint">${goal ? 'It starts growing once you weigh in at a session.' : 'Set a goal weight, and it grows as you get closer.'}</p>`}</section>
      <section class="card">${label('', 'How it grows')}<div class="grows">${STAGES.map((name, i) => `<div class="${i === stage ? 'at' : i > stage ? 'later' : ''}" ${i === stage ? 'aria-current="step"' : ''}>${pet(id, i, { title: name })}<small>${i * 25}%</small></div>`).join('')}</div></section>
      <section class="card">${label('', 'Choose your pet')}<div class="petpick">${Object.entries(PETS).map(([k, name]) => `<button data-act="choose" data-v="${k}" aria-pressed="${k === id}">${pet(k, 3)}<small>${name}</small></button>`).join('')}</div></section>
      ${goal ? '' : `<span class="grow"></span><button class="btn" data-act="goal">${I.target}Set a goal weight</button>`}</main>`;
  },
  after() { saw(myPet().stage); },
  actions: {
    choose: (el) => { change((d) => { d.profile = { aims: [], goalKg: null, startKg: null, ...d.profile, pet: el.dataset.v }; }); refresh(); },
    goal: () => go('goals-edit'),
  },
});
