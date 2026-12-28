// Tiny screen router. A screen is { view(params) → html, actions, after?, leave? }.
// One listener handles taps: data-act="name" calls actions[name](el).
const screens = {};
const shared = {};
export const S = { route: { name: 'today', params: {}, i: 0 }, sheet: null }; // i = how many screens are under this one
export const TABS = ['today', 'food', 'attendance', 'workouts'];

export const screen = (name, def) => { screens[name] = def; };
export const actions = (map) => Object.assign(shared, map);
const $ = (id) => document.getElementById(id);

let unwinding = null; // runs once the browser has gone back to the right place in its history

function show(route, anim) {
  screens[S.route.name].leave?.(route.name);
  S.route = route;
  $('snack').className = 'snack';
  render();
  if (anim) $('app').firstElementChild?.classList.add('enter');
  scrollTo(0, 0);
}
/** Puts a screen at depth `i`: 0 = a tab, 1 = on top of a tab, and so on. Screens it skips are dropped, so Back can't return to them. */
export function goAt(i, name, params = {}) {
  closeSheet();
  const from = S.route.i || 0;
  const route = { name, params, i };
  const write = () => history[i > from || (i && i < from) ? 'pushState' : 'replaceState'](route, '');
  const steps = i > from ? 0 : i === from ? 0 : from - i + (i ? 1 : 0);
  if (steps) { unwinding = write; history.go(-steps); } else write();
  show(route, i > 0);
}
/** Tabs replace each other; every other screen goes on top, so the phone's Back button works. */
export const go = (name, params = {}) => goAt(TABS.includes(name) ? 0 : (S.route.i || 0) + 1, name, params);
export const back = () => { if (S.route.i) history.back(); else go('today'); };
/** Remembers what was filled in on this screen, so Back and a reload keep it. */
export function keep(more) { Object.assign(S.route.params, more); history.replaceState(S.route, ''); }

export function render() {
  const def = screens[S.route.name];
  $('app').innerHTML = def.view(S.route.params);
  def.after?.(S.route.params);
}
const keyOf = (el) => el?.dataset && Object.entries(el.dataset).map(([k, v]) => `[data-${k}="${CSS.escape(v)}"]`).join('');
export function refresh() {
  const y = scrollY; const key = $('app').contains(document.activeElement) && keyOf(document.activeElement);
  render();
  scrollTo(0, y);
  if (key) $('app').querySelector(key)?.focus({ preventScroll: true });
}

let opener = null;
export function openSheet(view, acts = {}) {
  opener = document.activeElement;
  S.sheet = { view, acts };
  $('snack').className = 'snack';
  $('sheet').innerHTML = `<div class="scrim" data-act="sheet-close"></div><div class="sheet" role="dialog" aria-modal="true" tabindex="-1">${view()}</div>`;
  $('sheet').hidden = false;
  document.body.classList.add('locked');
  const f = $('sheet').querySelector('[data-focus]') || $('sheet').querySelector('.sheet');
  f.focus({ preventScroll: true });
  if (f.select) f.select();
}
export const refreshSheet = () => { if (S.sheet) $('sheet').querySelector('.sheet').innerHTML = S.sheet.view(); };
export function closeSheet() {
  if (!S.sheet) return;
  S.sheet = null;
  $('sheet').hidden = true;
  $('sheet').innerHTML = '';
  document.body.classList.remove('locked');
  if (opener?.isConnected) opener.focus({ preventScroll: true });
}

const find = (name) => S.sheet?.acts[name] || screens[S.route.name].actions?.[name] || shared[name];

export function start() {
  document.addEventListener('click', (e) => {
    const el = e.target.closest('[data-act]');
    if (el && !el.disabled) find(el.dataset.act)?.(el, e);
  });
  for (const type of ['input', 'change']) document.addEventListener(type, (e) => { const n = e.target.dataset?.[type]; if (n) find(n)?.(e.target, e); });
  document.addEventListener('submit', (e) => { e.preventDefault(); find(e.target.dataset.submit)?.(e.target, e); });
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape') { if (S.sheet) closeSheet(); else screens[S.route.name].escape?.(); } });
  addEventListener('popstate', (e) => {
    if (unwinding) { const f = unwinding; unwinding = null; f(); return; }
    if (S.sheet) { closeSheet(); history.pushState(S.route, ''); return; }
    show(e.state?.name in screens ? { i: 0, ...e.state } : { name: 'today', params: {}, i: 0 }, false);
  });
  actions({ 'sheet-close': closeSheet, back, tab: (el) => go(el.dataset.to) });
  const at = history.state;
  if (at?.name in screens) S.route = { i: 0, ...at }; else history.replaceState(S.route, '');
  render();
}
