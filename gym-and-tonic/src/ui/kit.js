import { I } from './icons.js';
import { S, openSheet, closeSheet, refresh } from './router.js';
import { undo, getDB } from '../core/db.js';
import { dayNumber } from '../core/calc.js';
import { isTrainer } from '../platform/cloud.js';

export const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export const rupees = (n) => '₹' + Math.round(n).toLocaleString('en-IN');
export const plural = (n, one, many = one + 's') => `${n} ${n === 1 ? one : many}`;
/** Reads "72,5" and "72.5"; empty or nonsense → null. */
export const num = (s) => { const v = parseFloat(String(s).replace(',', '.')); return Number.isFinite(v) && v >= 0 ? Math.round(v * 100) / 100 : null; };

export const head = (title, right = '') => `<header class="head"><h1>${esc(title)}</h1>${right}</header>`;
/** Top of a full-screen step: Back on the left, which gym day it is on the right. */
export const stepHead = (date) => `<header class="step"><button type="button" data-act="back">${I.back}Back</button><span>Day ${dayNumber(getDB().attendance, date)}</span></header>`;
/** Minus, a big number you can also type, plus. */
export const stepper = ({ id, value, unit, label, hint = '' }) => `<div class="weigh"><button type="button" class="round" data-act="less" aria-label="Less ${label}">${I.minus}</button>
  <label><input id="${id}" inputmode="decimal" autocomplete="off" maxlength="5" value="${value ?? ''}" placeholder="${hint}" aria-label="${label} in ${unit}"><span>${unit}</span></label>
  <button type="button" class="round" data-act="more" aria-label="More ${label}">${I.plus}</button></div>`;

/** Progress is one tab with two pages. */
export const progressHead = (right = '') => `<header class="head switch"><h1 class="hide">Progress</h1>${[['attendance', 'Attendance'], ['workouts', 'Workouts']].map(([id, name]) => `<button data-act="tab" data-to="${id}" ${S.route.name === id ? 'aria-current="page"' : ''}>${name}</button>`).join('')}<span class="grow"></span>${right}</header>`;
export function tabs() {
  const at = S.route.name === 'workouts' ? 'attendance' : S.route.name;
  return `<nav class="tabs"><div>${[['today', I.one, 'Today'], ['food', I.three, 'Food'], ['attendance', I.four, 'Progress']].filter(([id]) => id !== 'food' || !isTrainer()).map(([id, ic, name]) => `<button data-act="tab" data-to="${id}" ${at === id ? 'aria-current="page"' : ''}>${ic}<span>${name}</span></button>`).join('')}</div></nav>`;
}

let timer = 0;
export function snack(text, { canUndo = false, bad = false } = {}) {
  const el = document.getElementById('snack');
  clearTimeout(timer);
  el.className = `snack show${bad ? ' bad' : ''}${['today', 'workout'].includes(S.route.name) ? ' top' : S.route.i ? ' high' : ''}`;
  el.innerHTML = `<span>${esc(text)}</span>${canUndo ? '<button>Undo</button>' : ''}`;
  el.querySelector('button')?.addEventListener('click', () => { if (undo()) { refresh(); snack('Undone'); } });
  timer = setTimeout(() => { el.className = 'snack'; }, canUndo ? 7000 : 3500);
}

export function ask({ title, text = '', yes, onYes }) {
  openSheet(() => `<h2>${esc(title)}</h2>${text ? `<p>${esc(text)}</p>` : ''}
    <div class="acts"><button class="btn main" data-act="yes">${esc(yes)}</button><button class="btn quiet" data-act="sheet-close">Cancel</button></div>`,
  { yes: () => { closeSheet(); onYes(); } });
}
