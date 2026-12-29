// The first screen: which gym day it is, every day as a dot, food and weight, and one button.
import { screen, go, refresh } from '../ui/router.js';
import { tabs, label, pill } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { viewMenu, dotCard, fitDots, period, daysIn } from '../ui/dots.js';
import { getDB, running } from '../core/db.js';
import { today, fmt } from '../core/dates.js';
import { dayNumber, membership } from '../core/calc.js';
import { totals } from '../core/goal.js';
import { weightPoints, spark } from '../ui/weight-chart.js';
import { isTrainer } from '../platform/cloud.js';
import { openAt } from './attendance.js';
import { feeText } from './settings.js';
import { myPet, justGrew } from './pet.js';
import { pet } from '../ui/pet.js';
import { STAGES } from '../core/pet.js';

let view = 'year';
let menu = false;
let ro = null;

/** Nothing in the diary yet. */
const brandNew = (db) => ![db.attendance, db.workouts, db.food, db.payments].some((x) => x.length) && !db.profile;

const day = (d) => fmt(d, { day: 'numeric', month: 'short' });
function foodCard(db, now) {
  const { kcal } = totals(db.food.filter((x) => x.date === now)); const goal = db.profile?.target?.kcal;
  return `<button class="card" data-act="food">${label(I.food, 'Food', I.open)}<div class="big"><span class="num">${Math.round(goal ? Math.abs(goal - kcal) : kcal)}</span>${goal ? (kcal > goal ? 'kcal over' : 'kcal left') : 'kcal'}</div>
    ${goal ? `${pill(Math.round((kcal / goal) * 100))}<div class="ends"><span>0</span><span>${goal.toLocaleString('en-IN')}</span></div>` : '<div class="ends"><span>eaten today</span></div>'}</button>`;
}
function weightCard(db) {
  const p = weightPoints(db.workouts).slice(-12);
  return `<button class="card" data-act="weight">${label(I.scale, 'Weight', I.open)}<div class="big"><span class="num">${p.length ? p.at(-1).kg : '–'}</span>kg</div>
    ${p.length > 1 ? `${spark(p)}<div class="ends"><span>${day(p[0].date)}</span><span>${day(p.at(-1).date)}</span></div>` : `<div class="ends"><span>${p.length ? day(p[0].date) : 'not weighed yet'}</span></div>`}</button>`;
}

screen('today', {
  view() {
    const db = getDB(); const now = today(); const run = running(); const first = brandNew(db);
    const n = dayNumber(db.attendance, run?.date || now);
    const done = !run && db.workouts.some((w) => w.date === now);
    const title = `Day ${n === 1 ? 'one' : n}${done ? ' done' : ''}`;
    const due = ['soon', 'expired'].includes(membership(db.payments, now).state);
    const went = daysIn(period(view, now)).filter((d) => db.attendance.includes(d)).length;
    const mine = !first && !isTrainer() && myPet(); const grew = mine && justGrew();
    return `<main class="screen today ${first ? 'first' : 'tabbed'}"><header class="top"><span class="brand">Become</span><button data-act="profile">Profile</button></header>
      <section class="card hero">${label(I.bolt, 'Today', fmt(now, { weekday: 'short', day: 'numeric', month: 'short' }))}<div class="${mine ? 'has-pet' : ''}"><h1 class="${title.length > 8 ? 'long' : title.length > 6 ? 'mid' : ''}">${title}</h1><p>${grew ? 'Your pet grew!' : done ? 'Keep moving.' : 'Let’s move.'}</p>${mine ? `<button class="mine" data-act="pet" aria-label="Your pet, ${STAGES[mine.stage].toLowerCase()}">${pet(mine.id, mine.stage, { close: true, move: grew })}</button>` : ''}</div><hr>
        <div class="bar"><span>${went} ${went === 1 ? 'day' : 'days'} this ${view}</span>${viewMenu(view, menu)}</div><div class="fit">${dotCard(view, db.attendance)}</div></section>
      ${due ? `<section class="card list"><button class="row" data-act="fee">${I.wallet}<span class="grow">Gym fee</span><span>${feeText(db.payments)}</span>${I.open}</button></section>` : ''}
      ${first ? '' : `<div class="${isTrainer() ? '' : 'two '}minis">${isTrainer() ? '' : foodCard(db, now)}${weightCard(db)}</div>`}
      <span class="grow"></span>${run ? `<button class="btn" data-act="resume" data-id="${run.id}">Continue session</button>` : `<button class="btn" data-act="begin">${first ? 'Start' : 'Start session'}</button>`}
      ${first ? '' : tabs()}</main>`;
  },
  after() {
    ro?.disconnect();
    const box = document.querySelector('.fit');
    ro = new ResizeObserver(() => { if (box.isConnected) fitDots(box); });
    ro.observe(box); fitDots(box);
  },
  escape() { if (menu) { menu = false; refresh(); } },
  leave() { menu = false; ro?.disconnect(); },
  actions: {
    begin: () => go('weigh'),
    food: () => go('food'),
    weight: () => go('workouts'),
    resume: (el) => go('workout', { id: el.dataset.id }),
    progress: () => { if (!brandNew(getDB())) openAt(view); },
    profile: () => go('settings'),
    fee: () => go('payments'),
    pet: () => go('pet'),
    menu: () => { menu = !menu; refresh(); },
    view: (el) => { view = el.dataset.v; menu = false; refresh(); },
  },
});
