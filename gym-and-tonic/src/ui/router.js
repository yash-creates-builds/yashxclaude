// Tiny screen router. A screen is { view(params) → html, actions, after? }.
// One listener handles taps: data-act="name" calls actions[name](el).
const screens = {};
const shared = {};
export const S = { route: { name: 'today', params: {} }, sheet: null };
export const TABS = ['today', 'workouts', 'food', 'attendance', 'payments'];

export const screen = (name, def) => { screens[name] = def; };
export const actions = (map) => Object.assign(shared, map);
const $ = (id) => document.getElementById(id);

function show(route, anim) {
  screens[S.route.name].leave?.();
  S.route = route;
  render();
  if (anim) $('app').firstElementChild?.classList.add('enter');
  scrollTo(0, 0);
}
/** Tabs replace each other; every other screen goes on top, so the phone's Back button works. */
export function go(name, params = {}, { replace = TABS.includes(name) } = {}) {
  closeSheet();
  const route = { name, params };
  history[replace ? 'replaceState' : 'pushState'](route, '');
  show(route, !replace);
}
export const back = () => { if (TABS.includes(S.route.name)) go('today'); else history.back(); };

export function render() {
  const def = screens[S.route.name];
  $('app').innerHTML = def.view(S.route.params);
  def.after?.(S.route.params);
}
export const refresh = () => { const y = scrollY; render(); scrollTo(0, y); };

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
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape') closeSheet(); });
  addEventListener('popstate', (e) => {
    if (S.sheet) { closeSheet(); history.pushState(S.route, ''); return; }
    show(e.state?.name in screens ? e.state : { name: 'today', params: {} }, false);
  });
  actions({ 'sheet-close': closeSheet, back, tab: (el) => go(el.dataset.to) });
  const at = history.state;
  if (at?.name in screens) S.route = at; else history.replaceState(S.route, '');
  render();
}
