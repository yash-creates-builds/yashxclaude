import { I } from './icons.js';
import { S, openSheet, closeSheet, refresh } from './router.js';
import { undo } from '../core/db.js';

export const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export const rupees = (n) => '₹' + Math.round(n).toLocaleString('en-IN');
export const plural = (n, one, many = one + 's') => `${n} ${n === 1 ? one : many}`;
/** Reads "72,5" and "72.5"; empty or nonsense → null. */
export const num = (s) => { const v = parseFloat(String(s).replace(',', '.')); return Number.isFinite(v) && v >= 0 ? Math.round(v * 100) / 100 : null; };

export const head = (title, right = '') => `<header class="head"><h1>${esc(title)}</h1>${right}</header>`;
export function tabs() {
  const t = [['today', I.home, 'Today'], ['workouts', I.list, 'Workouts'], ['food', I.food, 'Food'], ['attendance', I.cal, 'Attendance'], ['payments', I.pay, 'Payments']];
  return `<nav class="tabs"><div>${t.map(([id, ic, name]) => `<button data-act="tab" data-to="${id}" ${S.route.name === id ? 'aria-current="page"' : ''}>${ic}<span>${name}</span></button>`).join('')}</div></nav>`;
}

let timer = 0;
export function snack(text, { canUndo = false, bad = false } = {}) {
  const el = document.getElementById('snack');
  clearTimeout(timer);
  el.className = `snack show${bad ? ' bad' : ''}${S.route.name === 'workout' ? ' high' : ''}`;
  el.innerHTML = `<span>${esc(text)}</span>${canUndo ? '<button>Undo</button>' : ''}`;
  el.querySelector('button')?.addEventListener('click', () => { if (undo()) { refresh(); snack('Undone'); } });
  timer = setTimeout(() => { el.className = 'snack'; }, canUndo ? 7000 : 3500);
}

export function ask({ title, text = '', yes, onYes }) {
  openSheet(() => `<h2>${esc(title)}</h2>${text ? `<p>${esc(text)}</p>` : ''}
    <div class="acts"><button class="btn main" data-act="yes">${esc(yes)}</button><button class="btn quiet" data-act="sheet-close">Cancel</button></div>`,
  { yes: () => { closeSheet(); onYes(); } });
}
