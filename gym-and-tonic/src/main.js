import '@fontsource/montserrat/latin-400.css';
import '@fontsource/montserrat/latin-ext-400.css';
import '@fontsource/montserrat/latin-600.css';
import '@fontsource/montserrat/latin-700.css';
import '@fontsource/montserrat/latin-ext-700.css';
import './style.css';
import { load, onSaveFail } from './core/db.js';
import { S, start, refresh } from './ui/router.js';
import { snack } from './ui/kit.js';
import { today } from './core/dates.js';
import './screens/today.js';
import './screens/workout.js';
import './screens/workouts.js';
import './screens/food.js';
import './screens/goal.js';
import './screens/attendance.js';
import './screens/payments.js';
import './screens/settings.js';

load();
onSaveFail(() => snack('Couldn’t save: this browser’s storage is full or blocked.', { bad: true }));
start();
addEventListener('diary-changed', refresh);

// Opened again the next morning? Show the new day.
let day = today();
document.addEventListener('visibilitychange', () => { if (!document.hidden && day !== today()) { day = today(); if (!S.sheet) refresh(); } });

navigator.storage?.persist?.().catch(() => {});
if (import.meta.env.PROD && 'serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js').catch(() => {});
