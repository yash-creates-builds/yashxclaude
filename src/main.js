import '@fontsource/plus-jakarta-sans/500.css';
import '@fontsource/plus-jakarta-sans/600.css';
import '@fontsource/plus-jakarta-sans/700.css';
import '@fontsource/plus-jakarta-sans/800.css';
import './style.css';

import { getDishes, setDishCount, resetDishes, MIN_COUNT, MAX_COUNT } from './presets.js';
import { load, save, remove } from './store.js';
import { LANGS, VOICE } from './i18n.js';
import { t, setLang, dishName } from './strings.js';
import { unlockAudio, chime, startAlarm, stopAlarm, vibrate, speak, keepAwake, isAwake, hasVoiceFor, refreshVoiceSupport, voiceLang, voiceMissing } from './alerts.js';
import { openMic } from './audio.js';
import { WhistleDetector, buildParams, calibrate } from './detector.js';
import { cookerSVG, puff } from './cooker.js';
import { I } from './icons.js';
import { isNative, prepareNotifications, scheduleAlert, cancelAlert, openAppSettings } from './native.js';

/*
  Look: warm storybook (cream, white cards, brown sheet, leaf + turmeric).
  Feel: everyday-app interaction habits, adapted —
   - tabs at the bottom with labels; screens slide in/out so people keep their place
   - every tap presses in + a tiny vibration
   - live status line with animated dots while listening ("someone is typing" feel)
   - a whistle counted automatically shows a snackbar with Undo (fix mistakes in one tap)
   - segmented progress bar with one segment per whistle (chapter marks)
   - confirmations as bottom sheets, never pop-up dialogs
   - History: one tap to "Cook again"
  Accessibility: 18px base text, 56px+ targets, words under every icon, plain language.
*/

/* ------------------------------------------------------------------ state */
const app = document.getElementById('app');
const PREVIEW = import.meta.env.VITE_PREVIEW === '1';

const state = {
  screen: 'home',
  dishes: getDishes(),
  selectedId: load('lastDish', 'dal'),
  settings: { lang: null, releaseOn: true, releaseMin: 10, sens: 'normal', ai: true, ...load('settings', {}) },
  mic: load('micOk', false) ? 'granted' : 'unknown', // granted | denied | unknown
  calib: load('calib', null),
  history: load('history', []),
  session: null,
  aiStatus: 'off',
  aiLabel: null,
};

const bind = {};
let mic = null;
let detector = null;
let stopAi = null;
let meterRaf = 0;
let calibRun = null;
let releaseTimer = null;
let hiddenAt = null;
let snackTimer = null;

const $ = (sel, root = app) => root.querySelector(sel);
const $$ = (sel, root = app) => [...root.querySelectorAll(sel)];
const selected = () => state.dishes.find((d) => d.id === state.selectedId) || state.dishes[0];
const saveSettings = () => save('settings', state.settings);
const LOCALE = () => LANGS.find((l) => l.id === state.settings.lang)?.bcp ?? 'en-IN';
const fmtTime = (d) => new Date(d).toLocaleTimeString(LOCALE(), { hour: 'numeric', minute: '2-digit' });
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const plural = (n) => t('whistles', n);   // "3 whistles" / "3 सीटी" / "3 સીટી"
const dn = (d) => dishName(d.id, d.name); // dish name in the chosen language
const tick = () => vibrate(8); // tiny haptic on taps (Android)
const DISH_BG = { dal: '#FFE08A', rice: '#CFE8F7', rajma: '#F9C4BC', chole: '#FAD3A5', aloo: '#D6EBC0', khichdi: '#E2D6F3', custom: '#F3EDE5' };
const TABS = ['home', 'history', 'settings'];

function go(screen, { back = false } = {}) {
  state.screen = screen;
  state.navBack = back || (TABS.includes(screen) && TABS.indexOf(screen) < TABS.indexOf(state.lastTab ?? 'home'));
  if (TABS.includes(screen)) state.lastTab = screen;
  render();
  window.scrollTo({ top: 0 });
}

function render() {
  cancelAnimationFrame(meterRaf);
  setLang(state.settings.lang || 'en');
  document.documentElement.lang = LOCALE();
  const views = { home, history, settings, permission, listen, done, release, calibrate: calibrateView, language };
  app.innerHTML = views[state.screen]();
  app.firstElementChild?.classList.add(state.navBack ? 'screen-back' : 'screen-in');
  state.navBack = false;
  bind[state.screen]?.();
}

/* ------------------------------------------------------------- building blocks */
function bottomNav(active) {
  const item = (id, icon, label) => `<button data-tab="${id}" class="tap flex min-h-14 flex-1 flex-col items-center justify-center gap-0.5 rounded-2xl ${active === id ? 'text-ink' : 'text-muted'}" aria-current="${active === id ? 'page' : 'false'}">
      <span class="flex h-8 w-14 items-center justify-center rounded-full ${active === id ? 'bg-mist' : ''}">${icon}</span>
      <span class="text-[14px] ${active === id ? 'font-bold' : 'font-semibold'}">${label}</span></button>`;
  return `<nav class="fixed inset-x-0 bottom-0 z-30 border-t border-line bg-paper" style="padding-bottom:env(safe-area-inset-bottom)">
    <div class="mx-auto flex max-w-md px-2 py-1">
      ${item('home', I.pot(), t('tabCook'))}${item('history', I.history(), t('tabHistory'))}${item('settings', I.gear(), t('tabSettings'))}
    </div></nav>`;
}
const NAV_H = 'calc(72px + env(safe-area-inset-bottom))';

function topBar(title, { back = false, sub = '' } = {}) {
  return `<header class="flex items-center gap-3 px-4 pb-2" style="padding-top:max(1rem,env(safe-area-inset-top))">
    ${back ? `<button data-back class="tap flex h-12 w-12 shrink-0 items-center justify-center rounded-full bg-paper shadow-sm" aria-label="${t('back')}">${I.back('h-6 w-6')}</button>` : ''}
    <div class="min-w-0"><h1 class="text-[26px] font-extrabold leading-tight">${title}</h1>${sub ? `<p class="text-[16px] text-muted">${sub}</p>` : ''}</div>
  </header>`;
}

function toggle(name, on, label) {
  return `<button data-toggle="${name}" role="switch" aria-checked="${on}" aria-label="${label}"
    class="tap relative h-9 w-16 shrink-0 rounded-full transition-colors ${on ? 'bg-leaf' : 'bg-sand'}">
    <span class="absolute top-1 h-7 w-7 rounded-full bg-white shadow transition-all ${on ? 'left-8' : 'left-1'}"></span>
  </button>`;
}

// Grey square − / value / + (reader-panel style).
function stepper(attr, value, unit, less, more) {
  return `<div class="flex items-center gap-3">
    <button ${attr}="-1" class="tap btn-soft flex h-16 w-16 shrink-0 items-center justify-center rounded-2xl text-3xl font-bold" aria-label="${less}">−</button>
    <div class="flex h-16 flex-1 items-center justify-center rounded-2xl bg-mist"><span class="text-[34px] font-extrabold">${value}</span><span class="ml-1.5 text-[17px] font-semibold text-muted">${unit}</span></div>
    <button ${attr}="1" class="tap btn-soft flex h-16 w-16 shrink-0 items-center justify-center rounded-2xl text-3xl font-bold" aria-label="${more}">+</button>
  </div>`;
}

// Pill switch (like an "Audio | Text" toggle), wraps on narrow screens.
function segmented(name, value, options, label) {
  return `<div class="flex flex-wrap gap-1 rounded-[22px] bg-mist p-1" role="radiogroup" aria-label="${label}">
    ${options.map(([v, l]) => `<button data-seg="${name}" data-val="${v}" role="radio" aria-checked="${value === v}"
      class="tap min-h-12 flex-1 whitespace-nowrap rounded-full px-3 text-[16px] font-bold transition-colors ${value === v ? 'bg-brown text-cream shadow-sm' : 'text-muted'}">${l}</button>`).join('')}
  </div>`;
}

function segProgress(count, target, animateLast = false, light = false) {
  return `<div class="flex gap-1.5" aria-hidden="true">
    ${Array.from({ length: target }, (_, i) => `<div class="seg flex-1 ${light ? '!bg-mist' : ''} ${animateLast && i === count - 1 ? 'fill' : ''}">${i < count ? `<i ${light ? 'style="background:var(--brown)"' : ''}></i>` : ''}</div>`).join('')}
  </div>`;
}

// Bottom sheet with big choices (no pop-up dialogs). Resolves with the chosen value (null = dismissed).
function actionSheet({ title, text, actions }) {
  return new Promise((resolve) => {
    const el = document.createElement('div');
    el.className = 'sheet-bg fixed inset-0 z-40 flex items-end justify-center bg-ink/40';
    el.innerHTML = `<div class="sheet w-full max-w-md rounded-t-[32px] bg-paper px-6 pt-3 text-ink" role="dialog" aria-modal="true" aria-label="${esc(title)}" style="padding-bottom:max(1.5rem,env(safe-area-inset-bottom))">
      <div class="mx-auto mb-4 h-1.5 w-12 rounded-full bg-sand"></div>
      <h2 class="text-[22px] font-extrabold">${esc(title)}</h2>
      <p class="mt-1 text-[17px] text-muted">${esc(text)}</p>
      <div class="mt-5 grid gap-2">
        ${actions.map((a, i) => `<button data-act="${i}" class="tap min-h-14 rounded-full text-[18px] font-bold ${a.danger ? 'bg-mirch text-white' : a.primary ? 'btn-primary' : 'btn-soft'}">${esc(a.label)}</button>`).join('')}
      </div></div>`;
    document.body.appendChild(el);
    const close = (v) => { el.remove(); resolve(v); };
    el.querySelectorAll('[data-act]').forEach((b) => b.addEventListener('click', () => { tick(); close(actions[Number(b.dataset.act)].value); }));
    el.addEventListener('click', (e) => { if (e.target === el) close(null); });
    el.querySelector('[data-act]').focus();
  });
}

async function confirmSheet({ title, text, yes, no = t('cancel'), danger = false }) {
  const v = await actionSheet({ title, text, actions: [{ label: yes, value: true, primary: !danger, danger }, { label: no, value: false }] });
  return v === true;
}

// Snackbar with an optional action (e.g. Undo), auto-hides.
const PANEL_HINT = () => t('panelHint');

function snackbar(text, action, onAction, ms = 6000) {
  document.querySelector('.snack')?.remove();
  clearTimeout(snackTimer);
  // On the listening screen the message lives inside the bottom panel, so it never covers the count.
  const slot = document.getElementById('panelMsg');
  if (slot) {
    slot.innerHTML = `<span class="snack flex w-full items-center gap-3 rounded-2xl bg-ink px-4 py-2 text-left text-cream"><span class="flex-1 text-[16px] font-semibold">${esc(text)}</span>${action ? `<button class="tap flex min-h-10 items-center gap-1.5 rounded-full px-2 text-[16px] font-extrabold text-haldi">${I.undo('h-5 w-5')}${esc(action)}</button>` : ''}</span>`;
    slot.querySelector('button')?.addEventListener('click', () => { tick(); slot.innerHTML = PANEL_HINT(); onAction?.(); });
    snackTimer = setTimeout(() => { if (document.getElementById('panelMsg') === slot) slot.innerHTML = PANEL_HINT(); }, ms);
    return;
  }
  const el = document.createElement('div');
  el.className = 'snack fixed inset-x-3 z-40 mx-auto flex max-w-md items-center gap-3 rounded-2xl bg-ink px-4 py-3 text-cream shadow-xl';
  const overPanel = state.screen === 'listen' && state.session && !state.session.error && state.session.cookers.length === 1;
  el.style.bottom = `calc(${overPanel ? 176 : 96}px + env(safe-area-inset-bottom))`;
  el.setAttribute('role', 'status');
  el.innerHTML = `<p class="flex-1 text-[17px] font-semibold">${esc(text)}</p>${action ? `<button class="tap flex min-h-12 items-center gap-1.5 rounded-full px-3 text-[17px] font-extrabold text-haldi">${I.undo('h-5 w-5')}${esc(action)}</button>` : ''}`;
  document.body.appendChild(el);
  el.querySelector('button')?.addEventListener('click', () => { tick(); el.remove(); onAction?.(); });
  snackTimer = setTimeout(() => el.remove(), ms);
}

/* ------------------------------------------------------------------- HOME */
function home() {
  const d = selected();
  return `
  <main class="relative overflow-hidden" style="padding-bottom:calc(170px + env(safe-area-inset-bottom))">
    <div class="pointer-events-none absolute -right-16 -top-16 h-40 w-40 rounded-full bg-leaf" aria-hidden="true"></div>
    <header class="relative px-5" style="padding-top:max(1.5rem,env(safe-area-inset-top))">
      <div class="flex items-start justify-between gap-3">
        <h1 class="text-[44px] font-extrabold leading-none tracking-tight">Seeti</h1>
        <button data-lang-quick class="tap relative z-10 flex min-h-12 items-center gap-1.5 rounded-full bg-paper px-4 text-[16px] font-bold shadow-sm" aria-label="${t('langTitle')}">${I.voice('h-5 w-5')}${LANGS.find((l) => l.id === state.settings.lang)?.label}</button>
      </div>
      <p class="mt-2 max-w-[15rem] text-[17px] font-semibold text-muted">${t('tagline')}</p>
    </header>

    <section class="mt-7 px-5">
      <h2 class="text-[21px] font-extrabold">${t('whatCooking')}</h2>
      <div class="mt-3 grid grid-cols-3 gap-x-3 gap-y-4" role="radiogroup" aria-label="Dish">
        ${state.dishes.map((x) => `
          <button class="dish tap text-left ${x.id === 'custom' ? 'col-span-3 flex items-center gap-4' : ''}" data-dish="${x.id}" role="radio" aria-checked="${x.id === d.id}">
            <span class="dish-art relative flex aspect-square items-center justify-center overflow-hidden rounded-3xl ${x.id === 'custom' ? 'w-20 shrink-0' : ''}" style="background:${DISH_BG[x.id]}">
              <span class="absolute -bottom-5 -right-5 h-16 w-16 rounded-full bg-white/35"></span>
              <span class="relative text-[44px] leading-none">${x.emoji}</span>
              ${x.id === d.id ? `<span class="absolute right-1.5 top-1.5 flex h-7 w-7 items-center justify-center rounded-full bg-ink text-cream">${I.check('h-4 w-4')}</span>` : ''}
            </span>
            <span class="${x.id === 'custom' ? '' : 'mt-1.5 block'}"><span class="block text-[17px] font-bold leading-tight">${dn(x)}</span>
            <span class="block text-[15px] font-semibold text-muted">${plural(x.count)}${x.id === 'custom' ? ` · ${t('setBelow')}` : ''}</span></span>
          </button>`).join('')}
      </div>
    </section>

    <section class="mx-5 mt-6 rounded-3xl bg-paper p-5 shadow-sm">
      <div class="flex items-baseline justify-between gap-2">
        <h2 class="text-[21px] font-extrabold">${t('howMany')}</h2>
        <span class="text-[15px] font-semibold text-muted">${esc(t('forDish', dn(d)))}</span>
      </div>
      <div class="mt-4">${stepper('data-step', d.count, '', t('lessWhistle'), t('moreWhistle'))}</div>
      <p class="mt-3 text-[15px] text-muted">${t('remembers')}</p>
    </section>

    <div class="fixed inset-x-0 z-20 px-5" style="bottom:calc(80px + env(safe-area-inset-bottom))">
      <div class="mx-auto max-w-md">
        <button data-start class="tap btn-primary flex w-full items-center gap-4 rounded-full p-2 pr-6 shadow-lg">
          <span class="flex h-14 w-14 shrink-0 items-center justify-center rounded-full bg-cream text-brown">${I.ear('h-7 w-7')}</span>
          <span class="flex-1 text-left"><span class="block text-[20px] font-extrabold leading-tight">${t('startListening')}</span>
          <span class="block text-[15px] font-semibold text-sand">${esc(dn(d))} · ${plural(d.count)}</span></span>
          <span class="text-2xl" aria-hidden="true">→</span>
        </button>
      </div>
    </div>
    ${bottomNav('home')}
  </main>`;
}

function bindTabs() {
  $$('[data-tab]').forEach((b) => b.addEventListener('click', () => { tick(); if (state.screen !== b.dataset.tab) go(b.dataset.tab); }));
}

bind.home = () => {
  bindTabs();
  $$('[data-dish]').forEach((b) => b.addEventListener('click', () => {
    tick();
    state.selectedId = b.dataset.dish;
    save('lastDish', state.selectedId);
    const y = window.scrollY;
    state.navBack = null;
    app.innerHTML = home();
    bind.home();
    window.scrollTo({ top: y });
  }));
  $$('[data-step]').forEach((b) => b.addEventListener('click', () => {
    tick();
    const d = selected();
    setDishCount(d.id, Math.max(MIN_COUNT, Math.min(MAX_COUNT, d.count + Number(b.dataset.step))));
    state.dishes = getDishes();
    const y = window.scrollY;
    app.innerHTML = home();
    bind.home();
    window.scrollTo({ top: y });
  }));
  $('[data-start]').addEventListener('click', () => { tick(); unlockAudio(); needMic(() => startSession()); });
  $('[data-lang-quick]').addEventListener('click', () => { tick(); go('language'); });
};

/* ---------------------------------------------------------------- HISTORY */
function relDay(t) {
  const d = new Date(t);
  const today = new Date();
  const y = new Date(); y.setDate(today.getDate() - 1);
  const same = (a, b) => a.toDateString() === b.toDateString();
  return same(d, today) ? t('today') : same(d, y) ? t('yesterday') : d.toLocaleDateString(LOCALE(), { day: 'numeric', month: 'short' });
}

function history() {
  const h = state.history;
  return `
  <main style="padding-bottom:calc(96px + env(safe-area-inset-bottom))">
    ${topBar(t('tabHistory'), { sub: t('historySub') })}
    ${h.length ? `<section class="mx-4 mt-2 overflow-hidden rounded-3xl bg-paper shadow-sm">
      ${h.map((e, i) => {
        const dish = state.dishes.find((x) => x.id === e.dishId) || { emoji: '🍲', name: e.name, id: 'custom' };
        return `<div class="flex items-center gap-3 px-4 py-3 ${i ? 'border-t border-line' : ''}">
          <span class="flex h-14 w-14 shrink-0 items-center justify-center rounded-2xl text-3xl" style="background:${DISH_BG[dish.id] || DISH_BG.custom}">${dish.emoji}</span>
          <div class="min-w-0 flex-1">
            <p class="text-[19px] font-bold leading-tight">${esc(dishName(e.dishId, e.name))}</p>
            <p class="text-[15px] text-muted">${plural(e.count)} · ${relDay(e.at)} ${fmtTime(e.at)}</p>
          </div>
          <button data-again="${i}" class="tap btn-soft min-h-12 shrink-0 rounded-full px-4 text-[16px] font-bold" aria-label="${t('again')}: ${esc(dishName(e.dishId, e.name))}">${t('again')}</button>
        </div>`;
      }).join('')}
    </section>` : `
    <section class="mx-4 mt-6 rounded-3xl bg-paper p-6 text-center shadow-sm">
      <span class="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-mist text-muted">${I.history('h-8 w-8')}</span>
      <h2 class="mt-3 text-[21px] font-extrabold">${t('emptyTitle')}</h2>
      <p class="mt-1 text-[17px] text-muted">${t('emptyText')}</p>
      <button data-tab-go="home" class="tap btn-primary mt-5 min-h-14 rounded-full px-6 text-[18px] font-bold">${t('startCooking')}</button>
    </section>`}
    ${bottomNav('history')}
  </main>`;
}

bind.history = () => {
  bindTabs();
  $('[data-tab-go]')?.addEventListener('click', () => go('home'));
  $$('[data-again]').forEach((b) => b.addEventListener('click', () => {
    tick();
    const e = state.history[Number(b.dataset.again)];
    if (state.dishes.some((x) => x.id === e.dishId)) { state.selectedId = e.dishId; save('lastDish', e.dishId); }
    unlockAudio();
    needMic(() => startSession(e.count));
  }));
};

function addHistory(c, s) {
  state.history = [{ dishId: c.dish.id, name: c.dish.name, count: c.count, at: Date.now(),
    mins: c.finishedAt ? Math.max(1, Math.round((c.finishedAt - s.startedAt) / 60000)) : null }, ...state.history].slice(0, 20);
  save('history', state.history);
}

/* --------------------------------------------------------------- SETTINGS */
function settingCard(title, sub, control = '', below = '') {
  return `<section class="rounded-3xl bg-paper p-5 shadow-sm">
    <div class="flex items-start justify-between gap-4">
      <div class="min-w-0"><h2 class="text-[19px] font-extrabold leading-tight">${title}</h2><p class="mt-1 text-[16px] leading-snug text-muted">${sub}</p></div>
      ${control}
    </div>${below ? `<div class="mt-4">${below}</div>` : ''}
  </section>`;
}

function settings() {
  const st = state.settings;
  return `
  <main style="padding-bottom:calc(96px + env(safe-area-inset-bottom))">
    ${topBar(t('tabSettings'))}
    <div class="mt-2 space-y-3 px-4">
      ${settingCard(t('langTitle'), t('langSub'), '',
        segmented('lang', st.lang, LANGS.map((l) => [l.id, l.label]), t('langTitle'))
        + (voiceMissing(st.lang) ? `<p class="mt-3 rounded-2xl bg-mist p-3 text-[15px] text-ink-2">${t('voiceMissing', LANGS.find((l) => l.id === st.lang)?.label)}</p>` : '')
        + `<button data-voice-test class="tap btn-soft mt-3 flex min-h-12 items-center gap-2 rounded-full px-5 text-[16px] font-bold">${I.voice('h-5 w-5')}${t('hearSample')}</button>`)}
      ${micCard()}
      ${settingCard(t('calibTitle'), state.calib ? t('calibDone') : t('calibSub'),
        '', `<button data-go="calibrate" class="tap btn-primary min-h-12 rounded-full px-6 text-[17px] font-bold">${state.calib ? t('doAgain') : t('start')}</button>`)}
      ${settingCard(t('safeTitle'), t('safeSub'),
        toggle('releaseOn', st.releaseOn, t('safeTitle')),
        st.releaseOn ? stepper('data-rel', st.releaseMin, t('min'), t('lessTime'), t('moreTime')) : '')}
      ${settingCard(t('phoneTitle'), t('phoneSub'), '',
        segmented('sens', st.sens, [['low', t('sensLow')], ['normal', t('sensNormal')], ['high', t('sensHigh')]], t('phoneTitle')))}
      ${settingCard(t('aiTitle'), t('aiSub'), toggle('ai', st.ai, t('aiTitle')))}
      ${settingCard(t('resetTitle'), t('resetSub'), '',
        `<button data-reset class="tap btn-soft min-h-12 rounded-full px-6 text-[17px] font-bold">${t('reset')}</button>`)}
      <p class="flex items-center gap-2 px-1 pb-2 text-[15px] text-muted">${I.lock('h-5 w-5 shrink-0')} ${t('privacyNote')}</p>
    </div>
    ${bottomNav('settings')}
  </main>`;
}

bind.settings = () => {
  bindTabs();
  const rerender = () => { const y = window.scrollY; state.navBack = null; app.innerHTML = settings(); bind.settings(); window.scrollTo({ top: y }); };
  const before = state.mic;
  checkMicPermission().then((m) => { if (m !== before && state.screen === 'settings') rerender(); });
  $$('[data-seg]').forEach((b) => b.addEventListener('click', () => {
    tick();
    state.settings[b.dataset.seg] = b.dataset.val;
    saveSettings();
    rerender();
    if (b.dataset.seg === 'lang') { unlockAudio(); sayLang(state.settings.lang); refreshVoiceSupport().then(rerender); }
  }));
  $('[data-voice-test]').addEventListener('click', () => { tick(); unlockAudio(); sayLang(state.settings.lang); });
  bindMicCard(rerender);
  $$('[data-toggle]').forEach((b) => b.addEventListener('click', () => {
    tick();
    state.settings[b.dataset.toggle] = !state.settings[b.dataset.toggle];
    saveSettings();
    rerender();
  }));
  $$('[data-rel]').forEach((b) => b.addEventListener('click', () => {
    tick();
    state.settings.releaseMin = Math.max(1, Math.min(30, state.settings.releaseMin + Number(b.dataset.rel)));
    saveSettings();
    rerender();
  }));
  $('[data-reset]').addEventListener('click', async () => {
    if (!(await confirmSheet({ title: t('resetConfirmTitle'), text: t('resetConfirmText'), yes: t('yesReset') }))) return;
    resetDishes();
    state.dishes = getDishes();
    rerender();
    snackbar(t('resetDone'));
  });
  $('[data-go="calibrate"]').addEventListener('click', () => { tick(); needMic(() => go('calibrate')); });
};

// Microphone card: shows whether Seeti may use the mic, with buttons to allow it or open the phone's settings.
function micCard() {
  const m = state.mic;
  const sub = m === 'granted' ? t('micAllowed') : m === 'denied' ? t('micBlocked') : t('micAsk');
  const btn = (attr, label, primary) => `<button ${attr} class="tap ${primary ? 'btn-primary' : 'btn-soft'} min-h-12 rounded-full px-5 text-[16px] font-bold">${label}</button>`;
  const buttons = [
    m !== 'granted' ? btn('data-mic-allow', t('micAllowBtn'), true) : '',
    isNative ? btn('data-mic-settings', t('micOpenSettings'), m === 'denied') : '',
  ].join('');
  const help = isNative ? (m === 'denied' ? t('micSettingsHelp') : '') : t('micWebHelp');
  return settingCard(t('micTitle'), sub, `<span class="flex h-11 w-11 shrink-0 items-center justify-center rounded-2xl bg-mist">${I.mic('h-6 w-6')}</span>`,
    `${buttons ? `<div class="flex flex-wrap gap-2">${buttons}</div>` : ''}${help ? `<p class="mt-3 text-[15px] text-muted">${help}</p>` : ''}`);
}

async function checkMicPermission() {
  try {
    const p = await navigator.permissions?.query({ name: 'microphone' });
    if (p?.state === 'granted') state.mic = 'granted';
    else if (p?.state === 'denied') state.mic = 'denied';
  } catch { /* not supported everywhere */ }
  return state.mic;
}

function bindMicCard(rerender) {
  $('[data-mic-allow]')?.addEventListener('click', async () => {
    tick();
    try {
      const s = await navigator.mediaDevices.getUserMedia({ audio: true });
      s.getTracks().forEach((tr) => tr.stop());
      save('micOk', true);
      state.mic = 'granted';
    } catch (e) {
      snackbar(micErrorText(e));
    }
    rerender();
  });
  $('[data-mic-settings]')?.addEventListener('click', () => { tick(); openAppSettings(); });
}

/* ------------------------------------------------------------- LANGUAGE (first launch + home button) */
function language() {
  const samples = { hi: 'नमस्ते 🙏', en: 'Hello 👋', gu: 'નમસ્તે 🙏' };
  return `
  <main class="flex min-h-dvh flex-col px-5" style="padding-top:max(1.5rem,env(safe-area-inset-top));padding-bottom:max(1.5rem,env(safe-area-inset-bottom))">
    ${state.settings.lang ? `<button data-back class="tap flex h-12 w-12 items-center justify-center rounded-full bg-paper shadow-sm" aria-label="${t('back')}">${I.back('h-6 w-6')}</button>` : ''}
    <div class="mx-auto mt-6 w-40 overflow-hidden rounded-3xl bg-[#FFD98E]">${cookerSVG({ flame: true })}</div>
    <h1 class="mt-6 text-center text-[26px] font-extrabold leading-snug">अपनी भाषा चुनें<br>Choose your language<br>તમારી ભાષા પસંદ કરો</h1>
    <div class="mt-6 grid gap-3">
      ${LANGS.map((l) => `<button data-pick-lang="${l.id}" class="tap flex min-h-16 items-center justify-between rounded-3xl px-6 text-left ${state.settings.lang === l.id ? 'btn-primary' : 'bg-paper shadow-sm'}">
        <span class="text-[24px] font-extrabold">${l.label}</span><span class="text-[17px] font-semibold opacity-80">${samples[l.id]}</span></button>`).join('')}
    </div>
    <p class="mt-auto pt-6 text-center text-[15px] text-muted">${state.settings.lang ? t('chooseLangSub') : 'बाद में बदल सकते हैं · You can change it later · પછી બદલી શકો છો'}</p>
  </main>`;
}

bind.language = () => {
  $('[data-back]')?.addEventListener('click', () => go('home', { back: true }));
  $$('[data-pick-lang]').forEach((b) => b.addEventListener('click', async () => {
    tick();
    unlockAudio();
    state.settings.lang = b.dataset.pickLang;
    saveSettings();
    await refreshVoiceSupport();
    sayLang(state.settings.lang);
    go('home', { back: true });
  }));
};

/* ------------------------------------------------------------- PERMISSION */
let afterPermission = null;

async function needMic(next) {
  if (PREVIEW) return next();
  let granted = load('micOk', false);
  try {
    const p = await navigator.permissions?.query({ name: 'microphone' });
    if (p) { granted = p.state === 'granted'; if (p.state === 'denied') state.mic = 'denied'; }
  } catch { /* not supported everywhere */ }
  if (granted) return next();
  afterPermission = next;
  go('permission');
}

function permission() {
  const row = (icon, title, text) => `<li class="flex gap-4"><span class="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-mist">${icon}</span>
    <div><p class="text-[19px] font-extrabold">${title}</p><p class="text-[17px] text-muted">${text}</p></div></li>`;
  return `
  <main class="flex min-h-dvh flex-col">
    ${topBar(t('permTitle'), { back: true })}
    <div class="flex flex-1 flex-col px-5">
      <div class="mx-auto mt-2 w-48 overflow-hidden rounded-3xl bg-[#FFD98E]">${cookerSVG({ flame: false })}</div>
      <h2 class="mt-5 text-center text-[26px] font-extrabold leading-tight">${t('permHead')}</h2>
      <ul class="mt-6 space-y-5">
        ${row(I.bell(), t('whyT'), t('whyX'))}
        ${row(I.lock(), t('privT'), t('privX'))}
        ${row(I.phone(), t('openT'), t('openX'))}
      </ul>
      <p id="permErr" class="mt-5 hidden rounded-2xl bg-[#FDECEA] p-4 text-[17px] text-[#B3121C]"></p>
      ${isNative ? `<button data-open-settings class="tap btn-soft mt-3 hidden min-h-12 rounded-full px-5 text-[17px] font-bold">${t('micOpenSettings')}</button>` : ''}
      <div class="mt-auto py-5" style="padding-bottom:max(1.25rem,env(safe-area-inset-bottom))">
        <button data-allow class="tap btn-primary min-h-14 w-full rounded-full text-[20px] font-extrabold">${t('permTitle')}</button>
        <p class="mt-3 text-center text-[15px] text-muted">${t('phoneWillAsk')}</p>
      </div>
    </div>
  </main>`;
}

bind.permission = () => {
  $('[data-back]').addEventListener('click', () => go('home', { back: true }));
  $('[data-allow]').addEventListener('click', async () => {
    tick();
    unlockAudio();
    try {
      const s = await navigator.mediaDevices.getUserMedia({ audio: true });
      s.getTracks().forEach((t) => t.stop());
      save('micOk', true);
      state.mic = 'granted';
      const next = afterPermission;
      afterPermission = null;
      next ? next() : go('home');
    } catch (e) {
      const el = $('#permErr');
      el.classList.remove('hidden');
      el.textContent = micErrorText(e);
      if (e?.name === 'NotAllowedError') $('[data-open-settings]')?.classList.remove('hidden');
    }
  });
  $('[data-open-settings]')?.addEventListener('click', () => { tick(); openAppSettings(); });
};

function micErrorText(e) {
  if (PREVIEW) return t('errPreview');
  if (!window.isSecureContext) return t('errSecure');
  if (e?.name === 'NotAllowedError') { state.mic = 'denied'; save('micOk', false); return isNative ? t('errBlocked') : `${t('errBlocked')} ${t('micWebHelp')}`; }
  if (e?.name === 'NotFoundError') return t('errNotFound');
  if (e?.name === 'NotReadableError') return t('errBusy');
  return t('errGeneric');
}

/* --------------------------------------------------------------- SESSION */
const newCooker = (dish, target) => ({ dish, target, count: 0, finishedAt: null, releaseEnd: null, released: false, extraMs: 0 });
const openCookers = (s = state.session) => s.cookers.map((c, i) => i).filter((i) => s.cookers[i].count < s.cookers[i].target);
const isMulti = (s = state.session) => s.cookers.length > 1;
const say = (text) => speak(text, state.settings.lang);
const V = () => VOICE[voiceLang(state.settings.lang)];
// Dish name in the language the voice will actually speak.
const sayDish = (d) => { const vl = voiceLang(state.settings.lang); setLang(vl); const n = dn(d); setLang(state.settings.lang || 'en'); return n; };
const sayLang = (lang) => speak(VOICE[voiceLang(lang)].count(1), voiceLang(lang));

let watchTimer = null;
let releaseTicker = null;
let whichSheet = null;

async function startSession(targetOverride) {
  const d = selected();
  state.session = {
    cookers: [newCooker(d, targetOverride ?? d.count)],
    log: [], startedAt: new Date(), phase: 'learning', error: null,
    unassigned: 0, lastWhistleAt: null, nudgedAt: null, flags: {},
  };
  state.aiStatus = 'off';
  go('listen');
  try {
    mic = await openMic();
    save('micOk', true);
    state.mic = 'granted';
  } catch (e) {
    state.session.error = micErrorText(e);
    render();
    return;
  }
  mic.stream.getAudioTracks()[0]?.addEventListener('ended', () => {
    if (state.screen === 'listen') addNote(t('noteMicStopped'));
  });
  detector = new WhistleDetector(mic, buildParams(state.calib, state.settings.sens), {
    onWhistle: ({ source, at }) => onDetected(source, at),
    onPhase: (p) => { if (state.session) { state.session.phase = p; updateStatus(); } },
  });
  detector.start();
  keepAwake(true).then(updateWakeNote);
  say(V().hello);
  prepareNotifications();
  if (state.settings.ai) startAiLayer();
  clearInterval(watchTimer);
  watchTimer = setInterval(watchdog, 1000);
  try {
    const b = await navigator.getBattery?.();
    if (b && !b.charging && b.level < 0.15) addNote(t('noteBattery'));
  } catch { /* not supported */ }
}

async function startAiLayer() {
  state.aiStatus = 'loading';
  try {
    const { startYamnet } = await import('./yamnet.js');
    if (!mic || state.screen !== 'listen') return;
    stopAi = await startYamnet(mic, (score, label) => {
      detector?.setAiScore(score);
      state.aiLabel = score > 0.15 ? label : null;
    });
    state.aiStatus = 'on';
  } catch (e) {
    console.warn('AI layer unavailable', e);
    state.aiStatus = 'error';
    if (!PREVIEW) addNote(navigator.onLine ? t('noteAiFail') : t('noteAiOffline'));
  }
  updateStatus();
}

function stopListening() {
  detector?.stop();
  detector = null;
  stopAi?.();
  stopAi = null;
  mic?.close();
  mic = null;
  clearInterval(watchTimer);
  watchTimer = null;
  cancelAnimationFrame(meterRaf);
  document.querySelector('.snack')?.remove();
  closeWhich();
}

function endSession() {
  state.session?.cookers.forEach((_, i) => cancelAlert(100 + i));
  stopListening();
  clearInterval(releaseTicker);
  releaseTicker = null;
  keepAwake(false);
}

/* Checks every second: silent mic, non-stop noise, and "no whistle for too long". */
function watchdog() {
  const s = state.session;
  if (!s || !detector || state.screen !== 'listen') return;
  const L = detector.live;
  if (L.phase === 'learning') return;

  if (L.deadFor >= 30 && !s.flags.dead) {
    s.flags.dead = true;
    vibrate([300, 100, 300]);
    addNote(t('noteDead'));
    snackbar(t('snackDead'));
  } else if (L.deadFor === 0) {
    s.flags.dead = false;
  }

  if (L.loudFor >= 30 && !s.flags.noisy && state.settings.sens !== 'low') {
    s.flags.noisy = true;
    noisySheet();
  }

  if (!openCookers().length || document.querySelector('.alarm')) return;
  const times = s.log.filter((e) => e.n).map((e) => +new Date(e.time));
  let limit = 15 * 60_000;
  if (times.length >= 2) {
    const avgGap = (times.at(-1) - times[0]) / (times.length - 1);
    limit = Math.max(3 * 60_000, 2 * avgGap);
  }
  const since = s.nudgedAt || s.lastWhistleAt || +s.startedAt;
  if (Date.now() - since > limit) {
    s.nudgedAt = Date.now();
    nudgeSheet();
  }
}

async function nudgeSheet() {
  vibrate([400, 150, 400]);
  chime();
  say(V().noWhistle);
  const v = await actionSheet({
    title: t('nudgeTitle'),
    text: t('nudgeText'),
    actions: [
      { label: t('keepListening'), value: 'keep', primary: true },
      { label: t('moveCloser'), value: 'closer' },
      { label: t('countByHand'), value: 'hand' },
    ],
  });
  if (v === 'closer') snackbar(t('closerTip'));
  if (v === 'hand') {
    stopListening();
    state.session.phase = 'manual';
    keepAwake(true);
    render();
    addNote(t('noteByHand'));
  }
}

async function noisySheet() {
  vibrate(200);
  const v = await actionSheet({
    title: t('noisyTitle'),
    text: t('noisyText'),
    actions: [
      { label: t('useNoisy'), value: 'low', primary: true },
      { label: t('keepAsIs'), value: 'keep' },
    ],
  });
  if (v === 'low') {
    state.settings.sens = 'low';
    saveSettings();
    detector?.setParams(buildParams(state.calib, 'low'));
    snackbar(t('switchedNoisy'));
  }
}

/* A whistle was heard: give it to the right cooker. */
function onDetected(source, at) {
  const s = state.session;
  if (!s) return;
  const open = openCookers();
  if (!open.length) return;
  s.lastWhistleAt = Date.now();
  if (open.length === 1) return countWhistle(open[0], source, at);
  askWhich(source, at);
}

function closeWhich() {
  whichSheet?.el.remove();
  clearTimeout(whichSheet?.timer);
  whichSheet = null;
}

// "Which cooker whistled?" — big buttons; no answer in 15 s → kept as "not assigned".
function askWhich(source, at, fromChip = false) {
  const s = state.session;
  if (whichSheet) { if (!fromChip) { s.unassigned += 1; renderCards(); } return; }
  const open = openCookers();
  vibrate([150, 80, 150]);
  if (!fromChip) { chime(); say(V().which); }
  const el = document.createElement('div');
  el.className = 'sheet-bg fixed inset-0 z-40 flex items-end justify-center bg-ink/40';
  el.innerHTML = `<div class="sheet w-full max-w-md rounded-t-[32px] bg-paper px-6 pt-3 text-ink" role="dialog" aria-modal="true" aria-label="${t('whichTitle')}" style="padding-bottom:max(1.5rem,env(safe-area-inset-bottom))">
    <div class="mx-auto mb-4 h-1.5 w-12 rounded-full bg-sand"></div>
    <h2 class="text-[24px] font-extrabold">${t('whichTitle')}</h2>
    <div class="mt-4 grid grid-cols-2 gap-3">
      ${open.map((i) => { const c = s.cookers[i]; return `<button data-pick="${i}" class="tap flex flex-col items-center gap-1 rounded-3xl p-4" style="background:${DISH_BG[c.dish.id] || DISH_BG.custom}">
        <span class="text-[44px] leading-none">${c.dish.emoji}</span><span class="text-[19px] font-extrabold">${esc(dn(c.dish))}</span><span class="text-[15px] font-semibold text-ink-2">${t('ofN', c.count, c.target)}</span></button>`; }).join('')}
    </div>
    <button data-pick="none" class="tap btn-soft mt-3 min-h-14 w-full rounded-full text-[18px] font-bold">${t('neither')}</button>
    ${fromChip ? '' : `<p class="mt-3 text-center text-[15px] text-muted">${t('whichLater')}</p>`}
  </div>`;
  document.body.appendChild(el);
  whichSheet = { el, timer: null };
  const done = (v) => {
    closeWhich();
    if (v === 'later') { s.unassigned += 1; renderCards(); return; }
    if (fromChip) { s.unassigned = Math.max(0, s.unassigned - 1); renderCards(); }
    if (v !== 'none') countWhistle(Number(v), fromChip ? 'manual' : source, at, true);
  };
  el.querySelectorAll('[data-pick]').forEach((b) => b.addEventListener('click', () => { tick(); done(b.dataset.pick); }));
  if (!fromChip) whichSheet.timer = setTimeout(() => done('later'), 15_000);
  else el.addEventListener('click', (e) => { if (e.target === el) closeWhich(); });
}

function countWhistle(i, source = 'sound', at = new Date(), chosen = false) {
  const s = state.session;
  const c = s?.cookers[i];
  if (!c || c.count >= c.target) return;
  c.count += 1;
  s.log.push({ n: c.count, ci: i, time: at, source });
  vibrate(source === 'manual' ? 30 : [180, 80, 180]);
  puff($('#liveCooker'));
  updateCount(true);
  renderLog();
  const prefix = isMulti() ? `${sayDish(c.dish)}. ` : '';
  if (c.count >= c.target) { cookerDone(i); return; }
  chime();
  const left = c.target - c.count;
  setTimeout(() => say(prefix + V().count(c.count) + (left === 1 ? '. ' + V().oneLeft : '')), 350);
  if (source !== 'manual' && !chosen) {
    snackbar(`${isMulti() ? dn(c.dish) + ': ' : ''}${t('counted', t('nth', c.count))}`, t('undo'), () => undoWhistle(i));
  }
}

function undoWhistle(i) {
  const s = state.session;
  const c = s?.cookers[i];
  if (!c || c.count === 0 || c.finishedAt) return;
  for (let k = s.log.length - 1; k >= 0; k--) {
    if (s.log[k].n === c.count && s.log[k].ci === i) { s.log.splice(k, 1); break; }
  }
  c.count -= 1;
  vibrate(30);
  updateCount();
  renderLog();
}

function addNote(text) {
  state.session?.log.push({ type: 'note', text, time: new Date() });
  renderLog();
}

// One cooker reached its whistles.
function cookerDone(i) {
  const s = state.session;
  const c = s.cookers[i];
  c.finishedAt = new Date();
  addHistory(c, s);
  if (!openCookers().length) stopListening();
  queueAlarm({
    title: 'gasOffTitle',
    kind: 'gasOff',
    dish: c.dish,
    onStop: () => afterGasOff(i),
  });
}

function afterGasOff(i) {
  const s = state.session;
  const c = s.cookers[i];
  if (state.settings.releaseOn) {
    c.releaseEnd = Date.now() + state.settings.releaseMin * 60_000;
    scheduleAlert(100 + i, t('safeNotifTitle', dn(c.dish)), t('safeNotifBody'), new Date(c.releaseEnd));
  } else c.released = true;
  if (!isMulti()) {
    if (c.releaseEnd) { keepAwake(true); go('release'); } else { endSession(); go('done'); }
    return;
  }
  // Two cookers: timers live on the cards; the other cooker keeps counting.
  render();
  startReleaseTicker();
  maybeAllDone();
}

function startReleaseTicker() {
  if (releaseTicker) return;
  releaseTicker = setInterval(() => {
    const s = state.session;
    if (!s) return;
    s.cookers.forEach((c, i) => {
      if (!c.releaseEnd || c.released) return;
      const left = c.releaseEnd - Date.now();
      const el = $(`[data-rel-left="${i}"]`);
      if (el) el.textContent = fmtLeft(left);
      if (left <= 0) {
        c.released = true;
        queueAlarm({
          title: 'openNowTitle',
          kind: 'released',
          dish: c.dish,
          onStop: () => { renderCards(); maybeAllDone(); },
        });
      }
    });
  }, 500);
}

function maybeAllDone() {
  const s = state.session;
  if (!s || openCookers().length || s.cookers.some((c) => !c.released) || document.querySelector('.alarm')) return;
  endSession();
  go('done');
}

const fmtLeft = (ms) => { const t = Math.max(0, ms); return `${String(Math.floor(t / 60000)).padStart(2, '0')}:${String(Math.floor((t % 60000) / 1000)).padStart(2, '0')}`; };

/* ---------------------------------------------------------------- LISTEN */
function logList(log) {
  const multi = isMulti();
  if (!log.length) return `<p class="py-2 text-[16px] text-sand">${t('emptyLog')}</p>`;
  return `<ol class="space-y-2">${log.map((e, i) => {
    const fresh = i === log.length - 1 ? 'arrive' : '';
    if (e.type === 'note') return `<li class="${fresh} rounded-2xl bg-brown-2 px-4 py-2.5 text-[16px] text-cream">${esc(e.text)}</li>`;
    const dish = multi ? state.session.cookers[e.ci].dish : null;
    return `<li class="${fresh} flex items-center gap-3 rounded-2xl bg-brown-2 px-4 py-2.5">
        <span class="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-haldi text-ink">${dish ? `<span class="text-[17px]">${dish.emoji}</span>` : I.check('h-5 w-5')}</span>
        <span class="flex-1 text-[18px] font-bold">${dish ? `${esc(dn(dish))} · ` : ''}${t('nth', e.n)}${e.source === 'manual' ? ` <span class="text-[15px] font-semibold text-sand">· ${t('byYou')}</span>` : ''}</span>
        <span class="text-[15px] text-sand">${fmtTime(e.time)}</span>
      </li>`;
  }).join('')}</ol>`;
}

function cookerCard(c, i) {
  const open = c.count < c.target;
  const status = open ? t('toGo', c.target - c.count)
    : c.released ? t('ready')
    : c.releaseEnd ? t('safeIn', `<span data-rel-left="${i}" class="tabular-nums">${fmtLeft(c.releaseEnd - Date.now())}</span>`)
    : t('gasOffNow');
  return `<div class="rounded-[28px] bg-paper p-4 text-ink ${open ? '' : 'ring-4 ring-leaf'}">
    <div class="flex items-center gap-2">
      <span class="flex h-11 w-11 shrink-0 items-center justify-center rounded-2xl text-2xl" style="background:${DISH_BG[c.dish.id] || DISH_BG.custom}">${c.dish.emoji}</span>
      <span class="min-w-0 truncate text-[19px] font-extrabold">${esc(dn(c.dish))}</span>
    </div>
    <p class="mt-3 leading-none"><span class="text-[64px] font-extrabold tabular-nums">${c.count}</span><span class="text-[22px] font-extrabold text-muted"> / ${c.target}</span></p>
    <div class="mt-3">${segProgress(c.count, c.target, false, true)}</div>
    <p class="mt-2 text-[16px] font-bold text-ink-2">${status}</p>
    ${open ? `<div class="mt-3 grid grid-cols-2 gap-2">
      <button data-cminus="${i}" class="tap btn-soft flex h-12 items-center justify-center rounded-xl text-2xl font-bold" aria-label="− ${esc(dn(c.dish))}">−</button>
      <button data-cplus="${i}" class="tap btn-soft flex h-12 items-center justify-center rounded-xl text-2xl font-bold" aria-label="+ ${esc(dn(c.dish))}">+</button></div>` : ''}
  </div>`;
}

function renderCards() {
  const s = state.session;
  const el = $('#cards');
  if (el && s) el.innerHTML = s.cookers.map(cookerCard).join('');
  const chip = $('#unassigned');
  if (chip && s) {
    chip.classList.toggle('hidden', !s.unassigned || !openCookers().length);
    chip.classList.toggle('flex', !!s.unassigned && !!openCookers().length);
    chip.querySelector('span').textContent = t('unassigned', s.unassigned);
  }
}

const lastWhistleText = (s) => { const w = s.log.filter((e) => e.n).at(-1); return w ? fmtTime(w.time) : '—'; };

/*
  Listening screen, modelled on the storybook "detail" page:
  illustration on top → brown sheet with the big count as the title, a round ear button,
  status chips, a stats row → a white bottom panel with grey − / + squares to fix the count.
*/
function listen() {
  const s = state.session;
  if (s.error) {
    return `
    <main class="flex min-h-dvh flex-col">
      ${topBar(esc(dn(s.cookers[0].dish)), { back: true })}
      <div class="flex flex-1 flex-col px-5">
        <span class="mx-auto mt-4 flex h-20 w-20 items-center justify-center rounded-full bg-[#FDECEA] text-[#B3121C]">${I.mic('h-10 w-10')}</span>
        <h2 class="mt-4 text-center text-[24px] font-extrabold">${t('micDidNotStart')}</h2>
        <p class="mt-2 text-center text-[18px] text-ink-2">${esc(s.error)}</p>
        <div class="mt-auto grid gap-3 py-5" style="padding-bottom:max(1.25rem,env(safe-area-inset-bottom))">
          <button data-manual class="tap btn-primary min-h-14 rounded-full text-[19px] font-extrabold">${t('countByHand')}</button>
          ${isNative && state.mic === 'denied' ? `<button data-open-settings class="tap btn-soft min-h-14 rounded-full text-[18px] font-bold">${t('micOpenSettings')}</button>` : ''}
          <button data-retry class="tap btn-soft min-h-14 rounded-full text-[18px] font-bold">${t('tryMicAgain')}</button>
        </div>
      </div>
    </main>`;
  }
  const multi = isMulti();
  const c0 = s.cookers[0];
  const listening = s.phase !== 'manual' && openCookers(s).length > 0;
  const chip = (inner, id = '') => `<span ${id ? `id="${id}"` : ''} class="inline-flex min-h-10 items-center gap-2 rounded-full bg-brown-2 px-4 text-[16px] font-bold">${inner}</span>`;

  return `
  <main class="flex min-h-dvh flex-col bg-brown text-cream">
    <div class="relative overflow-hidden bg-[#FFD98E]">
      <div class="absolute inset-x-0 top-0 z-10 flex items-center justify-between px-4" style="padding-top:max(.75rem,env(safe-area-inset-top))">
        <button data-stop class="tap flex min-h-12 items-center gap-2 rounded-full bg-white/90 px-4 text-[17px] font-bold text-ink shadow-sm" aria-label="${t('stop')}">${I.back('h-5 w-5')} ${t('stop')}</button>
        <span id="aiBadge" class="hidden rounded-full bg-white/90 px-3 py-2 text-[14px] font-bold text-ink shadow-sm">${t('smartBadge')}</span>
      </div>
      <div class="absolute inset-x-0 bottom-0 border-t-[3px] border-ink bg-brown-3" style="height:calc(32px + ${multi ? 'min(240px, 26dvh)' : 'min(290px, 30dvh)'} * 0.1)" aria-hidden="true"></div>
      <div id="cookerWrap" class="relative mx-auto w-full pb-8 pt-14" style="max-width:${multi ? 'min(240px, 26dvh)' : 'min(290px, 30dvh)'}">${cookerSVG({ scene: true, id: 'liveCooker' })}</div>
    </div>

    <section class="relative -mt-10 flex-1 rounded-t-[36px] bg-brown px-6 pt-7" style="padding-bottom:calc(${multi ? 32 : 168}px + env(safe-area-inset-bottom))">
      ${multi ? `
        <div class="flex items-center justify-between gap-4">
          <div><h1 class="text-[30px] font-extrabold leading-tight">${t('twoCookers')}</h1>
          <p class="text-[17px] font-semibold text-sand">${t('asksWhich')}</p></div>
          ${earButton()}
        </div>
        <button id="unassigned" class="tap mt-4 hidden w-full items-center gap-2 rounded-2xl bg-haldi px-4 py-3 text-left text-[17px] font-bold text-ink">${I.bell('h-5 w-5 shrink-0')}<span></span></button>
        <div id="cards" class="mt-4 grid grid-cols-2 gap-3"></div>` : `
        <div class="flex items-end justify-between gap-4">
          <div class="min-w-0">
            <p class="text-[19px] font-bold text-sand">${c0.dish.emoji} ${esc(dn(c0.dish))}</p>
            <p class="mt-1 leading-none" aria-live="polite"><span id="bigCount" class="text-[112px] font-extrabold tabular-nums tracking-tight">${c0.count}</span><span class="text-[30px] font-extrabold text-sand"> / ${c0.target}</span></p>
            <p class="mt-1 text-[19px] font-bold">${t('whistlesWord')}</p>
          </div>
          ${earButton()}
        </div>
        <div class="mt-5" id="progress">${segProgress(c0.count, c0.target)}</div>`}

      <div class="mt-5 flex flex-wrap gap-2">
        ${chip(`<span class="live-dot ${listening ? '' : 'hidden'}"></span><span id="status"></span><span id="dots" class="dots"><span></span><span></span><span></span></span>`)}
        ${multi ? '' : chip(`<span id="toGo">${t('toGo', c0.target - c0.count)}</span>`)}
      </div>

      <div class="mt-5 grid grid-cols-2 border-y border-brown-2 py-4">
        <div class="flex items-center gap-3">${I.clock('h-6 w-6 text-sand')}<div><p class="text-[18px] font-extrabold leading-tight">${fmtTime(s.startedAt)}</p><p class="text-[14px] font-semibold text-sand">${t('started')}</p></div></div>
        <div class="flex items-center gap-3 border-l border-brown-2 pl-4">${I.bell('h-6 w-6 text-sand')}<div><p id="lastAt" class="text-[18px] font-extrabold leading-tight">${lastWhistleText(s)}</p><p class="text-[14px] font-semibold text-sand">${t('lastWhistle')}</p></div></div>
      </div>

      <div class="mt-5 ${listening ? '' : 'hidden'}">
        <div class="flex items-center justify-between"><h2 class="text-[17px] font-extrabold">${t('sound')}</h2><span class="text-[14px] font-semibold text-sand">${t('passLine')}</span></div>
        <div class="relative mt-2 h-4 overflow-hidden rounded-full bg-brown-2" aria-hidden="true">
          <div id="meterLevel" class="h-full w-0 rounded-full bg-sand transition-[width] duration-75"></div>
          <div id="meterThr" class="absolute top-0 h-full w-1.5 rounded bg-haldi" style="left:0"></div>
        </div>
        <p id="meterNote" class="mt-2 text-[17px] text-sand">${t('gettingReady')}</p>
      </div>

      ${!multi && listening ? `<button data-add class="tap mt-5 flex min-h-12 w-full items-center justify-center gap-2 rounded-full border-2 border-brown-2 text-[17px] font-bold">${t('addSecond')}</button>` : ''}

      <h2 class="mt-7 text-[19px] font-extrabold">${t('whistlesHeading')}</h2>
      <div id="log" class="mt-3">${logList(s.log)}</div>
    </section>

    ${multi ? '' : `
    <div class="fixed inset-x-0 bottom-0 z-20" style="padding-bottom:env(safe-area-inset-bottom)">
      <div class="mx-auto max-w-md rounded-t-[28px] bg-paper px-5 pb-4 pt-4 text-ink shadow-[0_-8px_24px_rgba(59,35,20,.18)]">
        <div class="flex items-center gap-3">
          <button data-minus class="tap btn-soft flex h-16 w-16 shrink-0 items-center justify-center rounded-2xl text-3xl font-bold" aria-label="${t('lessWhistle')}">−</button>
          <div class="flex h-16 flex-1 flex-col items-center justify-center rounded-2xl bg-mist">
            <span id="panelCount" class="text-[24px] font-extrabold leading-none tabular-nums">${t('ofN', c0.count, c0.target)}</span>
            <span class="text-[13px] font-semibold text-muted">${t('fixCount')}</span>
          </div>
          <button data-plus class="tap btn-primary flex h-16 w-16 shrink-0 items-center justify-center rounded-2xl text-3xl font-bold" aria-label="${t('moreWhistle')}">+</button>
        </div>
        <div id="panelMsg" class="mt-2 flex min-h-12 items-center justify-center text-center text-[15px] text-muted" aria-live="polite">${PANEL_HINT()}</div>
      </div>
    </div>`}
  </main>`;
}

// Round dark ear button (like the "listen" button in the reference). Ring fills while a whistle is held.
function earButton() {
  return `<div class="relative h-[76px] w-[76px] shrink-0" aria-hidden="true">
    <span class="absolute inset-0 rounded-full bg-ink"></span>
    <svg viewBox="0 0 76 76" class="absolute inset-0 -rotate-90">
      <circle cx="38" cy="38" r="35" fill="none" stroke="rgba(255,248,239,.18)" stroke-width="4"/>
      <circle id="earRing" class="ear-ring" cx="38" cy="38" r="35" fill="none" stroke="var(--haldi)" stroke-width="4" stroke-linecap="round" pathLength="100" stroke-dasharray="100" stroke-dashoffset="100"/>
    </svg>
    <span id="earDot" class="absolute inset-3 rounded-full bg-cream/15 transition-transform duration-100"></span>
    <span class="absolute inset-0 flex items-center justify-center text-cream">${I.ear('h-8 w-8')}</span>
  </div>`;
}

bind.listen = () => {
  const s = state.session;
  if (s.error) {
    $('[data-back]').addEventListener('click', () => { endSession(); go('home', { back: true }); });
    $('[data-retry]').addEventListener('click', () => startSession(s.cookers[0].target));
    $('[data-manual]').addEventListener('click', () => { s.error = null; s.phase = 'manual'; render(); keepAwake(true); });
    $('[data-open-settings]')?.addEventListener('click', () => { tick(); openAppSettings(); });
    return;
  }
  $('[data-stop]').addEventListener('click', async () => {
    tick();
    const counted = s.cookers.reduce((a, c) => a + c.count, 0);
    const unfinished = openCookers().length;
    if (counted > 0 && unfinished && !(await confirmSheet({ title: t('stopTitle'), text: t('stopText'), yes: t('yesStop'), no: t('keepCounting'), danger: true }))) return;
    endSession();
    go('home', { back: true });
  });
  const manualPlus = (i) => { detector?.pauseFor(6); s.lastWhistleAt = Date.now(); countWhistle(i, 'manual'); };
  const manualMinus = (i) => {
    const c = s.cookers[i];
    if (!c.count) return snackbar(t('nothingToRemove'));
    undoWhistle(i);
    snackbar(`${isMulti() ? dn(c.dish) + ': ' : ''}${t('removed', c.count, c.target)}`);
  };
  $('[data-plus]')?.addEventListener('click', () => manualPlus(0));
  $('[data-minus]')?.addEventListener('click', () => manualMinus(0));
  $('#cards')?.addEventListener('click', (e) => {
    const p = e.target.closest('[data-cplus]');
    const m = e.target.closest('[data-cminus]');
    if (p) manualPlus(Number(p.dataset.cplus));
    if (m) manualMinus(Number(m.dataset.cminus));
  });
  $('#unassigned')?.addEventListener('click', () => { tick(); askWhich('manual', new Date(), true); });
  $('[data-add]')?.addEventListener('click', addCookerSheet);
  renderCards();
  updateStatus();
  updateWakeNote();
  if (detector) meterLoop();
  if (isMulti()) startReleaseTicker();
};

// Pick the second cooker's dish.
function addCookerSheet() {
  tick();
  const el = document.createElement('div');
  el.className = 'sheet-bg fixed inset-0 z-40 flex items-end justify-center bg-ink/40';
  el.innerHTML = `<div class="sheet w-full max-w-md rounded-t-[32px] bg-paper px-6 pt-3 text-ink" role="dialog" aria-modal="true" aria-label="${t('addSecond')}" style="padding-bottom:max(1.5rem,env(safe-area-inset-bottom))">
    <div class="mx-auto mb-4 h-1.5 w-12 rounded-full bg-sand"></div>
    <h2 class="text-[22px] font-extrabold">${t('addSheetTitle')}</h2>
    <p class="mt-1 text-[16px] text-muted">${t('addSheetText')}</p>
    <div class="mt-4 grid grid-cols-3 gap-3">
      ${state.dishes.map((x) => `<button data-adddish="${x.id}" class="tap flex flex-col items-center gap-1 rounded-3xl p-3" style="background:${DISH_BG[x.id]}">
        <span class="text-[36px] leading-none">${x.emoji}</span><span class="text-[16px] font-bold leading-tight">${dn(x)}</span><span class="text-[14px] font-semibold text-ink-2">${plural(x.count)}</span></button>`).join('')}
    </div>
    <button data-addcancel class="tap btn-soft mt-4 min-h-14 w-full rounded-full text-[18px] font-bold">${t('cancel')}</button>
  </div>`;
  document.body.appendChild(el);
  const close = () => el.remove();
  el.addEventListener('click', (e) => { if (e.target === el) close(); });
  el.querySelector('[data-addcancel]').addEventListener('click', close);
  el.querySelectorAll('[data-adddish]').forEach((b) => b.addEventListener('click', () => {
    tick();
    const d = state.dishes.find((x) => x.id === b.dataset.adddish);
    state.session.cookers.push(newCooker(d, d.count));
    close();
    render();
    snackbar(t('added', dn(d)));
  }));
}


function updateStatus() {
  const s = state.session;
  const el = $('#status');
  if (!el || !s) return;
  let text = t(`st_${s.phase}`) || t('st_listening');
  if (!detector && s.phase !== 'manual') text = openCookers().length ? t('st_micOff') : t('st_allDone');
  const c0 = s.cookers[0];
  if (!isMulti() && s.phase === 'listening' && c0.target - c0.count === 1) text = t('st_oneMore');
  el.textContent = text;
  $('#dots')?.classList.toggle('hidden', !detector || ['cooldown', 'manual'].includes(s.phase));
  $('#aiBadge')?.classList.toggle('hidden', state.aiStatus !== 'on');
  $('#liveCooker')?.classList.toggle('hearing', s.phase === 'hearing');
}

function updateCount(added = false) {
  const s = state.session;
  const last = $('#lastAt');
  if (last) last.textContent = lastWhistleText(s);
  if (isMulti()) { renderCards(); updateStatus(); return; }
  const c = s.cookers[0];
  const big = $('#bigCount');
  if (big) {
    big.textContent = c.count;
    big.classList.remove('pop');
    void big.offsetWidth;
    big.classList.add('pop');
    big.style.display = 'inline-block';
  }
  const pc = $('#panelCount');
  if (pc) pc.textContent = t('ofN', c.count, c.target);
  const tg = $('#toGo');
  if (tg) tg.textContent = c.count >= c.target ? t('done') : t('toGo', c.target - c.count);
  const pg = $('#progress');
  if (pg) pg.innerHTML = segProgress(c.count, c.target, added);
  updateStatus();
}

function renderLog() {
  const el = $('#log');
  if (el && state.session) el.innerHTML = logList(state.session.log);
}

function updateWakeNote() {
  const s = state.session;
  if (state.screen !== 'listen' || !s || isAwake() || s.wakeNoted) return;
  s.wakeNoted = true;
  addNote(t('noteWake'));
}

const dbToPct = (db) => Math.max(0, Math.min(100, ((db + 90) / 80) * 100));

function meterLoop() {
  const level = $('#meterLevel');
  if (!level) return;
  const L = detector?.live;
  if (L) {
    level.style.width = dbToPct(L.levelDb) + '%';
    level.style.background = L.hot ? 'var(--haldi)' : '';
    $('#meterThr').style.left = dbToPct(L.threshold) + '%';
    $('#earRing').setAttribute('stroke-dashoffset', String(100 - L.progress * 100));
    const loud = Math.max(0, Math.min(1, (L.levelDb - L.baseline) / 25));
    $('#earDot').style.transform = `scale(${0.6 + loud * 0.5})`;
    const note = $('#meterNote');
    if (note) {
      note.textContent = L.phase === 'learning' ? t('learnPct', Math.round(L.learnProgress * 100))
        : L.deadFor > 5 ? t('cantHear')
        : L.phase === 'cooldown' ? t('againIn', Math.ceil(L.cooldownLeft))
        : L.hot ? t('soundsLike')
        : L.levelDb > L.baseline + 4 ? t('someSound')
        : t('quiet');
    }
  }
  meterRaf = requestAnimationFrame(meterLoop);
}

/* ----------------------------------------------------------------- ALARM */
const alarmQueue = [];

function queueAlarm(opts) {
  if (document.querySelector('.alarm')) { alarmQueue.push(opts); return; }
  showAlarm(opts);
}

// title = string key; shown in the chosen language, with English underneath for non-English users.
function showAlarm({ title, kind, dish, onStop }) {
  const lang = state.settings.lang || 'en';
  const titleText = t(title);
  setLang('en'); const sub = t(title); setLang(lang);
  const multi = state.session && isMulti();
  const overlay = document.createElement('div');
  overlay.className = 'alarm fixed inset-0 z-50 flex flex-col items-center justify-center px-6 text-center text-white';
  overlay.setAttribute('role', 'alertdialog');
  overlay.setAttribute('aria-label', (multi ? dn(dish) + ': ' : '') + titleText);
  overlay.tabIndex = 0;
  const c = state.session?.cookers.find((x) => x.dish === dish);
  overlay.innerHTML = `
    <span class="shake flex h-28 w-28 items-center justify-center rounded-full bg-white/20">${kind === 'gasOff' ? I.fire('h-16 w-16') : I.bell('h-16 w-16')}</span>
    ${multi ? `<p class="mt-6 rounded-full bg-white/20 px-5 py-2 text-[24px] font-extrabold">${esc(dn(dish))}</p>` : ''}
    <h1 class="mt-4 text-[46px] font-extrabold leading-tight">${esc(titleText)}</h1>
    ${lang !== 'en' ? `<p class="mt-2 text-[24px] font-bold">${esc(sub)}</p>` : ''}
    ${c ? `<p class="mt-4 text-[19px] font-semibold">${esc(dn(c.dish))} · ${plural(c.count)}</p>` : ''}
    <button class="tap mt-10 min-h-16 rounded-full bg-white px-10 text-[22px] font-extrabold text-[#B3121C]">${t('okDone')}</button>
    <p class="mt-3 text-[16px] font-semibold text-white/90">${t('tapStop')}</p>`;
  document.body.appendChild(overlay);
  overlay.focus();
  startAlarm(lang, kind, multi ? sayDish(dish) : '');
  if (document.hidden) scheduleAlert(kind === 'gasOff' ? 300 : 301, `${dn(dish)}: ${titleText}`, sub);
  detector?.pauseFor(3600); // don't count the alarm's own beeps as a whistle
  let stopped = false;
  const stop = () => {
    if (stopped) return;
    stopped = true;
    stopAlarm();
    detector?.pauseFor(2);
    overlay.remove();
    onStop?.();
    const next = alarmQueue.shift();
    if (next) showAlarm(next);
  };
  overlay.addEventListener('click', stop, { once: true });
  overlay.addEventListener('keydown', (e) => { if (['Escape', 'Enter', ' '].includes(e.key)) { e.preventDefault(); stop(); } });
}

/* --------------------------------------------------------------- RELEASE (one cooker) */
function release() {
  return `
  <main class="flex min-h-dvh flex-col">
    ${topBar(t('safeTitle'), { sub: t('steamInside') })}
    <div class="flex flex-1 flex-col items-center px-5 text-center">
      <h2 class="mt-2 text-[24px] font-extrabold">${t('dontOpen')}</h2>
      <p class="mt-1 text-[18px] text-muted">${t('willTell')}</p>
      <div class="relative mt-6 aspect-square w-64 max-w-full">
        <svg viewBox="0 0 100 100" class="h-full w-full -rotate-90" aria-hidden="true">
          <circle cx="50" cy="50" r="44" fill="none" stroke="var(--mist)" stroke-width="7"/>
          <circle id="ring" cx="50" cy="50" r="44" fill="none" stroke="var(--brown)" stroke-width="7" stroke-linecap="round" pathLength="100" stroke-dasharray="100" stroke-dashoffset="0"/>
        </svg>
        <div class="absolute inset-0 flex flex-col items-center justify-center">
          <span id="clock" class="text-[56px] font-extrabold tabular-nums">--:--</span>
          <span class="text-[17px] font-semibold text-muted">${t('minutesLeft')}</span>
        </div>
      </div>
      <div class="mt-6 grid w-full grid-cols-2 gap-3">
        <button data-addmin class="tap btn-soft min-h-14 rounded-2xl text-[19px] font-bold">${t('plus1min')}</button>
        <button data-skip class="tap btn-soft min-h-14 rounded-2xl text-[19px] font-bold">${t('skip')}</button>
      </div>
      <p class="mt-6 rounded-2xl bg-mist p-4 text-[16px] text-ink-2">${t('keepOpenTimer')}</p>
    </div>
  </main>`;
}

bind.release = () => {
  const c = state.session.cookers[0];
  const total = () => state.settings.releaseMin * 60_000 + (c.extraMs || 0);
  const tickClock = () => {
    const left = Math.max(0, c.releaseEnd - Date.now());
    const clock = $('#clock');
    if (!clock) return;
    clock.textContent = fmtLeft(left);
    $('#ring').setAttribute('stroke-dashoffset', String(100 - (left / total()) * 100));
    if (left <= 0) {
      clearInterval(releaseTimer);
      document.removeEventListener('visibilitychange', tickClock);
      if (document.querySelector('.alarm')) return;
      c.released = true;
      showAlarm({
        title: 'openNowTitle',
        kind: 'released',
        dish: c.dish,
        onStop: () => { endSession(); go('done'); },
      });
    }
  };
  clearInterval(releaseTimer);
  releaseTimer = setInterval(tickClock, 250);
  document.addEventListener('visibilitychange', tickClock);
  tickClock();
  $('[data-addmin]').addEventListener('click', () => { tick(); c.releaseEnd += 60_000; c.extraMs = (c.extraMs || 0) + 60_000; scheduleAlert(100, t('safeNotifTitle', dn(c.dish)), t('safeNotifBody'), new Date(c.releaseEnd)); tickClock(); snackbar(t('added1')); });
  $('[data-skip]').addEventListener('click', () => { tick(); clearInterval(releaseTimer); document.removeEventListener('visibilitychange', tickClock); endSession(); go('done'); });
};

/* ------------------------------------------------------------------ DONE */
function done() {
  const s = state.session;
  const lines = s.cookers.map((c) => {
    const mins = c.finishedAt ? Math.max(1, Math.round((c.finishedAt - s.startedAt) / 60000)) : null;
    return `${esc(dn(c.dish))} · ${plural(c.count)}${mins ? ` · ${t('minShort', mins)}` : ''}`;
  });
  return `
  <main class="flex min-h-dvh flex-col bg-brown text-cream">
    <div class="overflow-hidden bg-[#FFD98E] pt-6">${cookerSVG({ count: isMulti() ? null : s.cookers[0].count, scene: true, flame: false })}</div>
    <section class="relative -mt-8 flex flex-1 flex-col rounded-t-[32px] bg-brown px-5 pt-6" style="padding-bottom:max(1.25rem,env(safe-area-inset-bottom))">
      <h1 class="text-[32px] font-extrabold">${t('doneTitle')}</h1>
      ${lines.map((l) => `<p class="mt-1 text-[18px] text-sand">${l}</p>`).join('')}
      <div class="mt-5">${logList(s.log)}</div>
      <div class="mt-auto grid gap-3 pt-6">
        <button data-home class="tap min-h-14 rounded-full bg-cream text-[19px] font-extrabold text-brown">${t('done')}</button>
      </div>
    </section>
  </main>`;
}

bind.done = () => {
  $('[data-home]').addEventListener('click', () => { tick(); state.session = null; go('home', { back: true }); });
};

/* ------------------------------------------------------------ CALIBRATE */
const cal = { step: 'intro', result: null, error: null };

function calibrateView() {
  const r = cal.result;
  const steps = [t('calStep1'), t('calStep2'), t('calStep3')];
  const body = {
    intro: `
      <ol class="mt-2 space-y-3">
        ${steps.map((t, i) => `<li class="flex items-center gap-4 rounded-3xl bg-paper p-4 shadow-sm"><span class="flex h-11 w-11 shrink-0 items-center justify-center rounded-2xl bg-mist text-[20px] font-extrabold">${i + 1}</span><p class="text-[18px] font-semibold">${t}</p></li>`).join('')}
      </ol>
      <div class="mt-auto grid gap-3 py-5">
        <button data-cal-start class="tap btn-primary min-h-14 rounded-full text-[20px] font-extrabold">${t('start')}</button>
        ${state.calib ? `<button data-cal-clear class="tap btn-soft min-h-14 rounded-full text-[18px] font-bold">${t('forget')}</button>` : ''}
      </div>`,
    run: `
      <p id="calStatus" class="mt-2 text-center text-[24px] font-extrabold">${t('stayQuiet')}</p>
      <div class="mx-auto mt-3 w-56 overflow-hidden rounded-3xl bg-[#FFD98E]">${cookerSVG({ flame: true, id: 'calSvg' })}</div>
      <div class="mt-5 h-3 overflow-hidden rounded-full bg-mist"><div id="calLevel" class="h-full w-0 rounded-full bg-brown transition-[width] duration-75"></div></div>
      <p id="calNote" class="mt-2 text-center text-[17px] text-muted"></p>
      <div class="mt-auto grid gap-3 py-5">
        <button data-cal-now disabled class="tap btn-primary min-h-14 rounded-full text-[19px] font-extrabold disabled:opacity-40">${t('thatWas')}</button>
        <button data-cal-cancel class="tap btn-soft min-h-14 rounded-full text-[18px] font-bold">${t('cancel')}</button>
      </div>`,
    result: r ? `
      <span class="mx-auto mt-6 flex h-20 w-20 items-center justify-center rounded-full bg-leaf text-white">${I.check('h-12 w-12')}</span>
      <h2 class="mt-4 text-center text-[26px] font-extrabold">${t('gotIt')}</h2>
      <p class="mt-1 text-center text-[19px]">${t('learned')}</p>
      <p class="mt-4 rounded-2xl bg-mist p-4 text-[17px]">${r.snrDb < 8 ? t('soft') : t('clear')}</p>
      <div class="mt-auto grid gap-3 py-5">
        <button data-cal-save class="tap btn-primary min-h-14 rounded-full text-[20px] font-extrabold">${t('save')}</button>
        <button data-cal-start class="tap btn-soft min-h-14 rounded-full text-[18px] font-bold">${t('tryAgain')}</button>
      </div>` : '',
    fail: `
      <h2 class="mt-8 text-center text-[24px] font-extrabold">${t('didntHear')}</h2>
      <p class="mt-2 text-center text-[18px] text-ink-2">${esc(cal.error || '')}</p>
      <div class="mt-auto grid gap-3 py-5">
        <button data-cal-start class="tap btn-primary min-h-14 rounded-full text-[20px] font-extrabold">${t('tryAgain')}</button>
        <button data-cal-cancel class="tap btn-soft min-h-14 rounded-full text-[18px] font-bold">${t('back')}</button>
      </div>`,
  }[cal.step];
  return `
  <main class="flex min-h-dvh flex-col">
    ${topBar(t('calibTitle'), { back: true, sub: t('takes1') })}
    <div class="flex flex-1 flex-col px-5" style="padding-bottom:env(safe-area-inset-bottom)">${body}</div>
  </main>`;
}

function endCalMic() {
  calibRun?.cancel();
  calibRun = null;
  mic?.close();
  mic = null;
}

bind.calibrate = () => {
  const back = () => { endCalMic(); cal.step = 'intro'; cal.result = null; keepAwake(false); go('settings', { back: true }); };
  $('[data-back]')?.addEventListener('click', back);
  $$('[data-cal-cancel]').forEach((b) => b.addEventListener('click', back));
  $('[data-cal-clear]')?.addEventListener('click', async () => {
    if (!(await confirmSheet({ title: t('forgetTitle'), text: t('forgetText'), yes: t('yesForget') }))) return;
    remove('calib');
    state.calib = null;
    go('settings', { back: true });
    snackbar(t('forgotten'));
  });
  $('[data-cal-save]')?.addEventListener('click', () => {
    state.calib = cal.result;
    save('calib', cal.result);
    cal.step = 'intro';
    cal.result = null;
    endCalMic();
    keepAwake(false);
    go('settings', { back: true });
    snackbar(t('savedCal'));
  });
  $$('[data-cal-start]').forEach((b) => b.addEventListener('click', async () => {
    tick();
    unlockAudio();
    endCalMic();
    cal.step = 'run';
    render();
    try {
      mic = await openMic();
    } catch (e) {
      cal.step = 'fail';
      cal.error = micErrorText(e);
      render();
      return;
    }
    keepAwake(true);
    calibRun = calibrate(mic, {
      onUpdate: (u) => {
        const st = $('#calStatus');
        if (!st) return;
        st.textContent = u.phase === 'learning' ? t('stayQuiet') : u.phase === 'hearing' ? t('hearIt') : t('waiting');
        $('#calSvg')?.classList.toggle('hearing', u.phase === 'hearing');
        const now = $('[data-cal-now]');
        if (now) now.disabled = (u.heardSec || 0) < 0.5;
        $('#calLevel').style.width = dbToPct(u.levelDb) + '%';
        $('#calNote').textContent = u.phase === 'learning' ? t('pctReady', Math.round(u.progress * 100))
          : (u.heardSec || 0) > 0 ? t('heardSec', (u.heardSec || 0).toFixed(1)) : t('barMoves');
      },
      onDone: (res) => {
        calibRun = null; mic?.close(); mic = null;
        cal.result = res; cal.step = 'result';
        vibrate(120); chime(); render();
      },
      onFail: (why) => {
        calibRun = null; mic?.close(); mic = null;
        cal.step = 'fail';
        cal.error = why === 'timeout' ? t('calTimeout') : t('calShort');
        render();
      },
    });
  }));
  $('[data-cal-now]')?.addEventListener('click', () => calibRun?.finishNow());
};

/* --------------------------------------------------------- page lifecycle */
document.addEventListener('visibilitychange', () => {
  if (state.screen !== 'listen' || !state.session || !mic) return;
  if (document.visibilityState === 'hidden') {
    hiddenAt = new Date();
  } else if (hiddenAt) {
    mic.resume().catch(() => {});
    if (mic.stream.getAudioTracks().some((tr) => tr.readyState === 'ended')) addNote(t('noteMicStopped'));
    if ((Date.now() - hiddenAt) / 1000 > 5) addNote(t('paused', fmtTime(hiddenAt), fmtTime(new Date())));
    hiddenAt = null;
  }
});

window.addEventListener('beforeunload', (e) => {
  const s = state.session;
  if (state.screen === 'listen' && s && !s.error && openCookers(s).length) { e.preventDefault(); e.returnValue = ''; }
});

/* ---------------------------------------------------------------- start */
if (!state.settings.lang) state.screen = 'language';
render();
refreshVoiceSupport().then(() => { if (state.screen === 'settings') render(); });
// Coming back from the phone's Settings app: re-check the microphone permission.
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible' && state.screen === 'settings') {
    const before = state.mic;
    checkMicPermission().then((m) => { if (m !== before) render(); });
  }
});

if ('serviceWorker' in navigator && import.meta.env.PROD && !PREVIEW && !isNative) {
  window.addEventListener('load', () => navigator.serviceWorker.register('/sw.js').catch(() => {}));
}
if (!PREVIEW && state.settings.ai && 'requestIdleCallback' in window && navigator.onLine && !navigator.connection?.saveData) {
  requestIdleCallback(() => import('./yamnet.js').then((m) => m.preloadYamnet()).catch(() => {}), { timeout: 8000 });
}

window.__seeti = { state, hasVoiceFor };
