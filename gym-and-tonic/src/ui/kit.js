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

/** Back on the left, a few words on the right. */
export const backBar = (right = '') => `<header class="top"><button type="button" class="up" data-act="back">${I.back}Back</button>${right}</header>`;
/** Top of a page that opens from another: Back, then its name. */
export const subHead = (title) => `${backBar()}<h1 class="title">${esc(title)}</h1>`;
/** Top of a full-screen step: Back on the left, which gym day it is on the right. */
export const stepHead = (date) => backBar(`<span>Day ${dayNumber(getDB().attendance, date)}</span>`);
/** The one question of a step. */
export const question = (title, sub = '') => `<div class="ask"><h1>${title}</h1>${sub ? `<p>${sub}</p>` : ''}</div>`;
/** Minus, a big number you can also type, plus. `size`: '' for a sheet, 'card' for a page, 'small' inside a card. */
export const stepper = ({ id, value, unit, label, hint = '', size = 'card', input = '' }) => `<div class="weigh ${size}"><button type="button" class="round" data-act="less" aria-label="Less ${label}">${I.minus}</button>
  <label><input id="${id}" ${input} inputmode="decimal" autocomplete="off" maxlength="5" value="${value ?? ''}" placeholder="${hint}" aria-label="${label} in ${unit}"><span>${unit}</span></label>
  <button type="button" class="round" data-act="more" aria-label="More ${label}">${I.plus}</button></div>`;
export const label = (icon, text, right = '') => `<div class="label">${icon}<span class="grow">${text}</span>${right}</div>`;
/** Progress as a pill: filled part, then the hatched rest. */
export const pill = (pct, ink = false) => `<div class="pill${ink ? ' ink' : ''}" aria-hidden="true">${pct > 0 ? `<i style="width:${Math.max(4, Math.min(100, pct))}%"></i>` : ''}${pct < 100 ? '<u></u>' : ''}</div>`;
export const seven = (act, on) => `<div class="seven">${[1, 2, 3, 4, 5, 6, 7].map((n) => `<button data-act="${act}" data-n="${n}" aria-pressed="${n === on}">${n}</button>`).join('')}</div>`;

/** Progress is one tab with two pages. */
export const progressHead = (right = '') => `<header class="top switch"><h1 class="hide">Progress</h1>${[['attendance', 'Attendance'], ['workouts', 'Workouts']].map(([id, name]) => `<button data-act="tab" data-to="${id}" ${S.route.name === id ? 'aria-current="page"' : ''}>${name}</button>`).join('')}<span class="grow"></span>${right}</header>`;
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
    <div class="acts"><button class="btn" data-act="yes">${esc(yes)}</button><button class="link" data-act="sheet-close">Cancel</button></div>`,
  { yes: () => { closeSheet(); onYes(); } });
}
