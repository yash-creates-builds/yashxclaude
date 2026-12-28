import { screen, refresh, go } from '../ui/router.js';
import { ask, snack, plural, esc } from '../ui/kit.js';
import { I } from '../ui/icons.js';
import { getDB, change, replaceAll, tidy } from '../core/db.js';
import { AIMS } from '../core/goal.js';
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
const out = '<button class="btn quiet" data-act="out">Log out</button>';

screen('settings', {
  view() {
    const db = getDB();
    if (isTrainer()) return `<main class="screen"><header class="head sub"><button class="icon" data-act="back" aria-label="Back">${I.back}</button><h1>${esc(login().name)}</h1></header><p class="hint">${status()}</p>${out}</main>`;
    return `<main class="screen"><header class="head sub"><button class="icon" data-act="back" aria-label="Back">${I.back}</button><h1>Profile</h1></header>
      <button class="row line" data-act="aim"><span class="grow">My goal</span><span>${db.profile ? `${AIMS[db.profile.aim].name}` : 'Set my goal'}</span>${I.next}</button>
      <button class="row line" data-act="fee"><span class="grow">Gym fee</span><span>${feeText(db.payments)}</span>${I.next}</button>
      <button class="row line" data-act="people"><span class="grow">People and PINs</span>${I.next}</button>
      <h2>Gym days a week</h2>
      <div class="chips wide">${[1, 2, 3, 4, 5, 6, 7].map((n) => `<button data-act="goal" data-n="${n}" aria-pressed="${n === db.settings.goal}">${n}</button>`).join('')}</div>
      <h2>Backup</h2>
      <p class="hint">${status()}. A backup is an extra copy for you to keep.</p>
      <button class="btn dark" data-act="save">Save a backup</button>
      <label class="link file">Restore a backup<input type="file" accept="application/json,.json" data-change="load"></label>
      <details><summary>Put it on your home screen</summary><p class="hint">iPhone: open in Safari, tap Share, then “Add to Home Screen”. Android: open in Chrome, tap the ⋮ menu, then “Install app”. It asks for your private link once: get a new one under People and PINs.</p></details>
      <details><summary>Voice</summary><p class="hint">Your browser turns speech into text, and may use Google’s or Apple’s servers to do it. Become doesn’t record or store your voice.</p></details>
      <details><summary>Meal photos</summary><p class="hint">A photo is sent to Anthropic’s AI (Claude) to estimate the calories. Become keeps only the numbers, not the photo.</p></details>
      ${out}</main>`;
  },
  actions: {
    aim: () => go('goal'),
    fee: () => go('payments'),
    goal: (el) => { change((d) => { d.settings.goal = Number(el.dataset.n); }); refresh(); },
    people: () => go('people'),
    out: async () => { await Promise.race([sync(), new Promise((ok) => { setTimeout(ok, 5000); })]); const n = unsent(); ask({ title: 'Log out?', text: `${n ? `${plural(n, 'change')} not saved online yet will be lost. ` : ''}You’ll need a private link to log in here again.`, yes: 'Log out', onYes: logout }); },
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
