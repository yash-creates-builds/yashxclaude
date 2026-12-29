// Gym membership fees: what you paid, what it covers, when the next one is due.
import { I } from '../ui/icons.js';
import { screen, refresh, openSheet, closeSheet } from '../ui/router.js';
import { rupees, esc, num, snack, plural, subHead, label, pill } from '../ui/kit.js';
import { getDB, change, uid } from '../core/db.js';
import { today, fmt, isDate, daysBetween } from '../core/dates.js';
import { membership, nextStart, paidUntil, costPerVisit } from '../core/calc.js';

const PLANS = [[1, '1 month'], [3, '3 months'], [6, '6 months'], [12, '1 year']];
const MODES = ['UPI', 'Cash', 'Card', 'Bank'];

function form(old) {
  const last = [...getDB().payments].sort((a, b) => b.from.localeCompare(a.from))[0];
  const f = old ? { ...old } : { amount: last?.amount || null, months: last?.months || 1, mode: last?.mode || 'UPI', paidOn: today(), from: nextStart(getDB().payments, today()), note: '' };
  const visit = old && costPerVisit(old, getDB().attendance, today());
  if (!old) f.to = paidUntil(f.from, f.months);
  const chips = (name, list, val) => `<div class="chips">${list.map(([v, t]) => `<button type="button" data-act="${name}" data-v="${v}" aria-pressed="${v === val}">${t}</button>`).join('')}</div>`;
  const paint = () => {
    for (const b of document.querySelectorAll('.pay-form [data-act=plan]')) b.setAttribute('aria-pressed', Number(b.dataset.v) === f.months);
    for (const b of document.querySelectorAll('.pay-form [data-act=mode]')) b.setAttribute('aria-pressed', b.dataset.v === f.mode);
    for (const k of ['from', 'to']) document.getElementById('p-' + k).value = f[k] || '';
  };
  const cover = () => { if (f.months && isDate(f.from)) f.to = paidUntil(f.from, f.months); };
  openSheet(() => `<form class="pay-form" data-submit="save"><h2>${old ? 'Edit payment' : 'Add payment'}</h2>
    <label class="money"><span>₹</span><input id="p-amount" ${old ? '' : 'data-focus'} inputmode="numeric" autocomplete="off" maxlength="8" value="${f.amount ?? ''}" placeholder="1500" aria-label="Amount in rupees"></label>
    <h3>It covers</h3>${chips('plan', PLANS, f.months)}
    <details><summary>More details</summary><div class="two"><label>From<input class="field" type="date" id="p-from" data-change="date" value="${f.from}"></label><label>To<input class="field" type="date" id="p-to" data-change="date" value="${f.to}"></label></div>
    <h3>Paid by</h3>${chips('mode', MODES.map((m) => [m, m]), f.mode)}
    <div class="two"><label>Paid on<input class="field" type="date" id="p-paidOn" data-change="date" value="${f.paidOn}"></label><label>Note<input class="field" id="p-note" maxlength="80" value="${esc(f.note)}" placeholder="Optional"></label></div>${visit?.n ? `<p class="hint">${rupees(visit.each)} per visit so far, over ${plural(visit.n, 'visit')}</p>` : ''}</details>
    <p class="err" role="alert"></p>
    <div class="acts"><button class="btn">Save payment</button>${old ? '<button type="button" class="link" data-act="del">Delete payment</button>' : ''}</div></form>`, {
    plan: (el) => { f.months = Number(el.dataset.v); cover(); paint(); },
    mode: (el) => { f.mode = el.dataset.v; paint(); },
    date: (el) => { const k = el.id.slice(2); f[k] = el.value; if (k === 'from') cover(); if (k === 'to') f.months = null; paint(); },
    save: () => {
      f.amount = num(document.getElementById('p-amount').value);
      f.note = document.getElementById('p-note').value.trim();
      const err = !f.amount ? 'Enter the amount you paid.' : ![f.from, f.to, f.paidOn].every(isDate) ? 'Fill in all the dates.' : f.to < f.from ? '“To” must be after “From”.' : '';
      if (err) { document.querySelector('.err').textContent = err; if (f.amount) document.querySelector('.pay-form details').open = true; return; }
      change((d) => { if (old) Object.assign(d.payments.find((p) => p.id === old.id), f); else d.payments.push({ id: uid(), ...f }); });
      closeSheet(); refresh(); snack('Payment saved', { canUndo: true });
    },
    del: () => { change((d) => { d.payments = d.payments.filter((p) => p.id !== old.id); }); closeSheet(); refresh(); snack('Payment deleted', { canUndo: true }); },
  });
}

screen('payments', {
  view() {
    const db = getDB(); const now = today(); const m = membership(db.payments, now);
    const list = [...db.payments].sort((a, b) => b.from.localeCompare(a.from) || b.paidOn.localeCompare(a.paidOn));
    const day = (d) => fmt(d, { day: 'numeric', month: 'short' });
    const words = { none: 'No payments yet', active: `Paid until ${fmt(m.until || now)}`, soon: `Pay again by ${fmt(m.until || now)}`, expired: 'Payment due', upcoming: `Starts ${fmt(m.from || now)}` }[m.state];
    const paid = db.payments.filter((p) => p.from <= now && p.to >= now).map((p) => p.from).sort()[0]; // when the stretch you're in began
    const inside = m.left !== undefined && m.state !== 'expired';
    return `<main class="screen">${subHead('Gym fee')}
      <section class="card">${label(I.wallet, words)}${inside
    ? `<div class="big"><span class="num">${m.left}</span>${m.left === 1 ? 'day' : 'days'} left</div>${pill(Math.round((daysBetween(paid, now) / Math.max(1, daysBetween(paid, m.until))) * 100))}<div class="ends"><span>${day(paid)}</span><span>${day(m.until)}</span></div>`
    : `<p class="hint" style="margin-top:8px">${{ none: 'Add what you paid and I’ll count the days left.', expired: `Your membership ended on ${fmt(m.until || now)}.`, upcoming: `Paid until ${fmt(m.until || now)}.` }[m.state]}</p>`}</section>
      <button class="btn" data-act="add">Add payment</button>
      ${list.length ? `<section class="card list">${list.map((p) => `<button class="row" data-act="edit" data-id="${p.id}"><span class="grow"><b>${rupees(p.amount)}</b><small>${fmt(p.from)} to ${fmt(p.to)}${p.note ? `, ${esc(p.note)}` : ''}</small></span>${I.open}</button>`).join('')}</section>` : ''}</main>`;
  },
  actions: { add: () => form(null), edit: (el) => form(getDB().payments.find((p) => p.id === el.dataset.id)) },
});
