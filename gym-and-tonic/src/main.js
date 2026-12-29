import '@fontsource/geist-mono/latin-400.css';
import '@fontsource/geist-mono/latin-ext-400.css';
import '@fontsource/geist-mono/latin-500.css';
import '@fontsource/geist-mono/latin-ext-500.css';
import './style.css';
import { load, onSaveFail } from './core/db.js';
import { S, TABS, start, refresh, closeSheet } from './ui/router.js';
import { startSync, login, opened } from './platform/cloud.js';
import { enter, lock } from './screens/login.js';
import { snack } from './ui/kit.js';
import { today } from './core/dates.js';
import './screens/today.js';
import './screens/start.js';
import './screens/workout.js';
import './screens/workouts.js';
import './screens/food.js';
import './screens/goals.js';
import './screens/goal.js';
import './screens/pet.js';
import './screens/day.js';
import './screens/attendance.js';
import './screens/payments.js';
import './screens/settings.js';
import './screens/people.js';

load();
onSaveFail(() => snack('Couldn’t save: this browser’s storage is full or blocked.', { bad: true }));
addEventListener('diary-changed', () => { if (login() && opened()) refresh(); });

const typing = () => /^(INPUT|TEXTAREA)$/.test(document.activeElement?.tagName) || ['start', 'weigh', 'exercise', 'minutes', 'goals-edit'].includes(S.route.name);
enter(() => {
  start();
  startSync({
    idle: () => !S.sheet && !typing(), // never swap the diary under someone's fingers
    changed: refresh,
    refused: () => snack('Only the owner can remove that.', { bad: true }),
    locked: () => { closeSheet(); lock(undefined, 'Your PIN was changed. Use the new one.'); },
  });
  // Left alone for half an hour? Ask for the PIN again.
  let left = 0;
  document.addEventListener('visibilitychange', () => { if (document.hidden) left = Date.now(); else if (left && Date.now() - left > 18e5 && opened()) { closeSheet(); lock(); } });
});

// Midnight passed, or opened again the next morning? Show the new day.
let day = today();
const newDay = () => { if (login() && opened() && day !== today() && !S.sheet && TABS.includes(S.route.name)) { day = today(); refresh(); } };
document.addEventListener('visibilitychange', () => { if (!document.hidden) newDay(); });
setInterval(newDay, 20000);

navigator.storage?.persist?.().catch(() => {});
if (import.meta.env.PROD && 'serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js').catch(() => {});
