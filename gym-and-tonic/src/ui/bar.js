// The barbell. Each gym day this week slides one pair of plates on; dashed plates are still to go.
const COLORS = ['#FAED26', '#FFFFFF', '#FAED26', '#FFFFFF', '#FAED26', '#FFFFFF', '#FAED26'];
const EDGE = ['#CFC30C', '#C4C4C6', '#CFC30C', '#C4C4C6', '#CFC30C', '#C4C4C6', '#CFC30C'];

export function barbell(done, goal) {
  const n = Math.min(7, Math.max(done, goal));
  const w = n > 5 ? 17 : 21;
  const mid = 180; const cy = 84;
  let s = `<rect x="8" y="${cy - 3.5}" width="344" height="7" rx="3.5" fill="#A5A4A9"/><rect x="8" y="${cy - 3.5}" width="344" height="2.6" rx="1.3" fill="#FFFFFF"/>`;
  for (const side of [-1, 1]) {
    const at = (off, width) => (side < 0 ? mid - off - width : mid + off);
    s += `<rect x="${at(34, 8)}" y="${cy - 11}" width="8" height="22" rx="2.5" fill="#FFFFFF"/>`;
    for (let k = 0; k < n; k++) {
      const h = 146 - k * 11;
      const x = at(44 + k * (w + 2), w);
      const y = cy - h / 2;
      if (k < done) {
        s += `<g class="plate" style="--d:${k * 70}ms;--from:${side * 60}px"><rect x="${x}" y="${y}" width="${w}" height="${h}" rx="5" fill="${COLORS[k]}"/>`
          + `<rect x="${side < 0 ? x : x + w - 5}" y="${y}" width="5" height="${h}" rx="2.5" fill="${EDGE[k]}"/></g>`;
      } else s += `<rect x="${x + 1}" y="${y + 1}" width="${w - 2}" height="${h - 2}" rx="4.5" fill="none" stroke="#85848A" stroke-width="1.6" stroke-dasharray="4 4"/>`;
    }
  }
  return `<svg class="barbell" viewBox="0 0 360 168" role="img" aria-label="${done} of ${goal} gym days this week">${s}</svg>`;
}
