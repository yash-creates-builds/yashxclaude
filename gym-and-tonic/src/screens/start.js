// "What do you weigh today?" — asked before every workout.
import { openSheet, closeSheet, go } from '../ui/router.js';
import { I } from '../ui/icons.js';
import { num, snack } from '../ui/kit.js';
import { change, lastWeight, present, uid } from '../core/db.js';
import { today, fmt } from '../core/dates.js';

export function weightSheet({ title, value, yes, onOk, skip = null }) {
  const box = () => document.getElementById('kg');
  const step = (d) => { const v = Math.max(0, (num(box().value) ?? 60) + d); box().value = Math.round(v * 10) / 10; };
  openSheet(() => `<form data-submit="ok"><h2>${title}</h2>
    <div class="weigh"><button type="button" class="round" data-act="less" aria-label="Less">${I.minus}</button>
      <label><input id="kg" data-focus inputmode="decimal" autocomplete="off" maxlength="5" value="${value ?? ''}" placeholder="70" aria-label="Body weight in kg"><span>kg</span></label>
      <button type="button" class="round" data-act="more" aria-label="More">${I.plus}</button></div>
    <div class="acts"><button class="btn main">${yes}</button>${skip ? '<button type="button" class="btn quiet" data-act="skip">Skip weight today</button>' : ''}</div></form>`, {
    less: () => step(-0.1), more: () => step(0.1),
    skip: () => { closeSheet(); skip(); },
    ok: () => {
      const v = num(box().value);
      if (!v || v < 20 || v > 400) { box().focus(); box().closest('label').classList.add('wrong'); return; }
      closeSheet();
      onOk(v);
    },
  });
}

export function startWorkout(date = today()) {
  const begin = (bodyKg) => {
    const now = Date.now();
    const past = date !== today();
    const w = change((d) => {
      const x = { id: uid(), date, startedAt: now, endedAt: past ? now : null, bodyKg, exercises: [] };
      d.workouts.push(x);
      present(d, date);
      return x;
    });
    go('workout', { id: w.id });
    snack(past ? `Marked present on ${fmt(date, { day: 'numeric', month: 'short' })}` : 'Marked present. Have a good one!');
  };
  weightSheet({ title: 'What do you weigh today?', value: lastWeight(), yes: 'Start workout', onOk: begin, skip: () => begin(null) });
}
