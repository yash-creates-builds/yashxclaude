import { screen, refresh, go } from '../ui/router.js';
import { ask, snack, plural, esc, backBar, seven } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, replaceAll, tidy } from '../core/db.js';
import { goalsText, hasGoals } from './goals.js';
import { login, isTrainer, logout, sync, unsent, online } from '../platform/cloud.js';
import { today, fmt } from '../core/dates.js';
import { membership } from '../core/calc.js';

/** The gym fee in a few words. */
export function feeText(payments) {
  const m = membership(payments, today()); const day = (d) => fmt(d, { day: 'numeric', month: 'short' });
  return { none: () => 'Add payment', active: () => `${plural(m.left, 'day')} left`, soon: () => (m.left ? `Due in ${plural(m.left, 'day')}` : 'Due today'), expired: () => `Ended ${day(m.until)}`, upcoming: () => `Starts ${day(m.from)}` }[m.state]();
}

export async function saveBackup() {
  const file = new File([JSON.stringify(getDB(), null, 1)], `become-${today()}.json`, { type: 'application/json' });
  if (matchMedia('(pointer: coarse)').matches && navigator.canShare?.({ files: [file] })) {
    try { await navigator.share({ files: [file] }); return; } catch (e) { if (e.name === 'AbortError') return; }
  }
  const a = document.createElement('a');
  a.href = URL.createObjectURL(file); a.download = file.name; a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 10000);
  snack('Backup saved');
}
const status = () => { const n = unsent(); return n ? `${plural(n, 'change')} waiting for internet` : online() === 'offline' ? 'No connection right now' : 'Everything is saved online'; };
const out = '<button class="link" data-act="out">Log out</button>';

screen('settings', {
  view() {
    const db = getDB();
    if (isTrainer()) return `<main class="screen">${backBar('<h1>Profile</h1>')}<section class="card"><h3>${esc(login().name)}</h3><p class="hint">${status()}</p></section><span class="grow"></span>${out}</main>`;
    const row = (act, icon, name, text = '') => `<button class="row" data-act="${act}">${icon}<span class="grow">${name}</span><span>${esc(text)}</span>${I.open}</button>`;
    return `<main class="screen">${backBar('<h1>Profile</h1>')}
      <section class="card list">${row('aim', I.target, 'My goals', goalsText(db.profile))}${row('fee', I.wallet, 'Gym fee', feeText(db.payments))}${row('people', I.users, 'People and PINs')}</section>
      <section class="card"><h3 style="margin-bottom:12px">Gym days a week</h3>${seven('goal', db.settings.goal)}</section>
      <section class="card"><h3>Backup</h3><p class="hint" style="margin:6px 0 14px">${status()}. A backup is an extra copy for you to keep.</p>
        <div class="two"><button class="soft" data-act="save">Save</button><label class="soft">Restore<input type="file" accept="application/json,.json" data-change="load" aria-label="Restore a backup"></label></div></section>
      <section class="card list"><details><summary>Put it on your home screen</summary><p class="hint">iPhone: open in Safari, tap Share, then “Add to Home Screen”. Android: open in Chrome, tap the ⋮ menu, then “Install app”. It asks for your code once: get a new one under People and PINs.</p></details>
      <details><summary>Voice</summary><p class="hint">Your browser turns speech into text, and may use Google’s or Apple’s servers to do it. Become doesn’t record or store your voice.</p></details>
      <details><summary>Meal photos</summary><p class="hint">A photo is sent to Anthropic’s AI (Claude) to estimate the calories. Become keeps only the numbers, not the photo.</p></details></section>
      <span class="grow"></span>${out}</main>`;
  },
  actions: {
    aim: () => go(hasGoals(getDB().profile) ? 'goals' : 'goals-edit'),
    fee: () => go('payments'),
    goal: (el) => { change((d) => { d.settings.goal = Number(el.dataset.n); }); refresh(); },
    people: () => go('people'),
    out: async () => { await Promise.race([sync(), new Promise((ok) => { setTimeout(ok, 5000); })]); const n = unsent(); ask({ title: 'Log out?', text: `${n ? `${plural(n, 'change')} not saved online yet will be lost. ` : ''}You’ll need a code to log in here again.`, yes: 'Log out', onYes: logout }); },
    save: saveBackup,
    load: async (el) => {
      let raw = null;
      try { raw = JSON.parse(await el.files[0].text()); } catch { /* handled below */ }
      el.value = '';
      if (!raw || !Array.isArray(raw.workouts) || !Array.isArray(raw.attendance)) { snack('That isn’t a Become backup file.', { bad: true }); return; }
      const t = tidy(raw);
      ask({ title: 'Replace your diary?', text: `The file has ${plural(t.workouts.length, 'workout')}, ${plural(t.attendance.length, 'gym day')} and ${plural(t.payments.length, 'payment')}. It replaces everything here.`, yes: 'Replace my diary', onYes: () => { replaceAll(raw); go('today'); snack('Backup restored', { canUndo: true }); } });
    },
  },
});
