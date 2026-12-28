// Dates are plain 'YYYY-MM-DD' strings in local time, so they never shift across time zones.
const pad = (n) => String(n).padStart(2, '0');

export const toISO = (d = new Date()) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
export const today = () => toISO();
export const parse = (iso) => { const [y, m, d] = iso.split('-').map(Number); return new Date(y, m - 1, d || 1); };
export const addDays = (iso, n) => { const d = parse(iso); d.setDate(d.getDate() + n); return toISO(d); };
export const daysBetween = (a, b) => Math.round((parse(b) - parse(a)) / 86400000);

/** Same day n months later; 31 Jan + 1 month → 28/29 Feb. */
export function addMonths(iso, n) {
  const d = parse(iso);
  const first = new Date(d.getFullYear(), d.getMonth() + n, 1);
  const last = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
  return toISO(new Date(first.getFullYear(), first.getMonth(), Math.min(d.getDate(), last)));
}
export const shiftMonth = (ym, n) => addMonths(ym + '-01', n).slice(0, 7);
/** Monday of that week. */
export const weekStart = (iso) => addDays(iso, -((parse(iso).getDay() + 6) % 7));

export const fmt = (iso, opts = { day: 'numeric', month: 'short', year: 'numeric' }) => parse(iso).toLocaleDateString('en-IN', opts);
export const isDate = (s) => typeof s === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s) && toISO(parse(s)) === s;
