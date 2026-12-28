// The welcome screen: which gym day it is, every day as a dot, and one button.
import { screen, go, refresh } from '../ui/router.js';
import { tabs } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { pixels } from '../ui/pixels.js';
import { viewMenu, dotCard, fitDots } from '../ui/dots.js';
import { getDB, running } from '../core/db.js';
import { today } from '../core/dates.js';
import { dayNumber, membership } from '../core/calc.js';
import { openAt } from './attendance.js';
import { feeText } from './settings.js';

let view = 'year';
let menu = false;
let ro = null;

/** Nothing in the diary yet. */
const brandNew = (db) => ![db.attendance, db.workouts, db.food, db.payments].some((x) => x.length) && !db.profile;

screen('today', {
  view() {
    const db = getDB(); const now = today(); const run = running(); const first = brandNew(db);
    const n = dayNumber(db.attendance, run?.date || now);
    const done = !run && db.workouts.some((w) => w.date === now);
    const day = `Day ${n === 1 ? 'one' : n}`;
    const due = ['soon', 'expired'].includes(membership(db.payments, now).state);
    return `<main class="welcome${first ? ' first' : ''}"><canvas class="pix" aria-hidden="true"></canvas><div class="col">
      <header><span class="brand">Become</span><button data-act="profile">Profile</button></header>
      <h1>${done ? `${day} done.<br>Keep moving.` : `${day}.<br>Let’s move.`}</h1>
      <section class="card">${viewMenu(view, menu)}<div class="fit">${dotCard(view, db.attendance)}</div></section>
      ${due ? `<button class="due" data-act="fee"><span class="grow">Gym fee</span>${feeText(db.payments)}${I.next}</button>` : ''}
      ${run ? `<button class="btn main big" data-act="resume" data-id="${run.id}">Continue session</button>` : `<button class="btn main big" data-act="begin">${first ? 'Start' : 'Start session'}</button>`}
      </div>${first ? '' : tabs()}</main>`;
  },
  after() {
    ro?.disconnect();
    const box = document.querySelector('.fit');
    ro = new ResizeObserver(() => { if (box.isConnected) fitDots(box); });
    ro.observe(box); fitDots(box);
    pixels(document.querySelector('.welcome .pix'), () => (innerHeight >= 640 ? document.querySelector('.welcome .card') : null));
  },
  escape() { if (menu) { menu = false; refresh(); } },
  leave() { menu = false; ro?.disconnect(); },
  actions: {
    begin: () => go('start'),
    resume: (el) => go('workout', { id: el.dataset.id }),
    progress: () => { if (!brandNew(getDB())) openAt(view); },
    profile: () => go('settings'),
    fee: () => go('payments'),
    menu: () => { menu = !menu; refresh(); },
    view: (el) => { view = el.dataset.v; menu = false; refresh(); },
  },
});
