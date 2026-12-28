const i = (d) => `<svg class="ic" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const dots = (...at) => i(`<g fill="#5E5DC4" stroke="none">${at.map(([x, y, r = 4]) => `<circle cx="${x}" cy="${y}" r="${r}"/>`).join('')}</g>`);
export const I = {
  one: dots([12, 12, 7]),
  three: dots([12, 6.5], [6.8, 16], [17.2, 16]),
  four: dots([7, 7], [17, 7], [7, 17], [17, 17]),
  cam: i('<path d="M4 8h3.5L9 5h6l1.500 3H20a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z"/><circle cx="12" cy="13" r="3.500"/>'),
  mic: i('<rect x="9" y="2.5" width="6" height="12" rx="3"/><path d="M5 11.5a7 7 0 0 0 14 0M12 18.5V22"/>'),
  stop: i('<rect x="6" y="6" width="12" height="12" rx="2" fill="currentColor"/>'),
  plus: i('<path d="M12 5v14M5 12h14"/>'),
  minus: i('<path d="M5 12h14"/>'),
  check: i('<path d="m5 12.5 4.5 4.5L19 7.5"/>'),
  back: i('<path d="m15 5-7 7 7 7"/>'),
  next: i('<path d="m9 5 7 7-7 7"/>'),
  down: i('<path d="m6 9.500 6 6 6-6"/>'),
  bin: i('<path d="M4 7h16M9 7V4h6v3M6.5 7l1 13h9l1-13"/>'),
};
