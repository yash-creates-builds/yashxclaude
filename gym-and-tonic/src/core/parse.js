// Turns a spoken or typed sentence into exercises with sets.
//   "bench press 3 sets of 10 at 40 kg then squats 12 reps 60 kilos, 10 reps 70"
//   → [{ ex: Bench press, sets: [{n:10,kg:40} ×3] }, { ex: Squat, sets: [{n:12,kg:60},{n:10,kg:70}] }]
// ex is null when no exercise was named ("8 reps at 45") — the app adds those sets to the current one.
import { CATALOG } from './exercises.js';

/* ---------------------------------------------------------------- words */
const ONES = { zero: 0, one: 1, two: 2, three: 3, four: 4, five: 5, six: 6, seven: 7, eight: 8, nine: 9, ten: 10, eleven: 11, twelve: 12, thirteen: 13, fourteen: 14, fifteen: 15, sixteen: 16, seventeen: 17, eighteen: 18, nineteen: 19 };
const TENS = { twenty: 20, thirty: 30, forty: 40, fourty: 40, fifty: 50, sixty: 60, seventy: 70, eighty: 80, ninety: 90 };

function numberWords(words) {
  const out = [];
  for (let i = 0; i < words.length; i++) {
    const w = words[i];
    let v = null;
    if (w === 'hundred' || (w === 'a' && words[i + 1] === 'hundred')) { v = 100; if (w === 'a') i++; }
    else if (w in TENS) { v = TENS[w]; if (ONES[words[i + 1]] > 0 && ONES[words[i + 1]] < 10) v += ONES[words[++i]]; }
    else if (w in ONES) { v = ONES[w]; if (words[i + 1] === 'hundred') { v *= 100; i++; } }
    if (v === null) { out.push(w); continue; }
    if (v >= 100) {
      const j = words[i + 1] === 'and' ? i + 2 : i + 1;
      if (words[j] in TENS) { v += TENS[words[j]]; i = j; if (ONES[words[i + 1]] > 0 && ONES[words[i + 1]] < 10) v += ONES[words[++i]]; }
      else if (words[j] in ONES && ONES[words[j]] > 0) { v += ONES[words[j]]; i = j; }
    }
    if (words[i + 1] === 'point' && words[i + 2] in ONES) { v = Number(`${v}.${ONES[words[i + 2]]}`); i += 2; }
    out.push(String(v));
  }
  return out;
}

const JOIN = [[/\bdumb ?bell?s?\b|\bdumbells?\b|\bdbs?\b/g, 'dumbbell'], [/\bbar bells?\b/g, 'barbell'], [/\bdead lift/g, 'deadlift'],
  [/\bpush ?ups?\b/g, 'push up'], [/\bpull ?ups?\b/g, 'pull up'], [/\bchin ?ups?\b/g, 'chin up'], [/\bsit ?ups?\b/g, 'sit up'], [/\bstep ?ups?\b/g, 'step up'],
  [/\bpull downs?\b/g, 'pulldown'], [/\bpush downs?\b/g, 'pushdown'], [/\bbenchpress\b/g, 'bench press'], [/\bgirls?\b/g, 'curl'], [/\bflys\b|\bflyes\b|\bflies\b/g, 'fly'],
  [/\bbiceps\b/g, 'bicep'], [/\btriceps\b/g, 'tricep'], [/\btrade ?mill\b/g, 'treadmill'], [/\bcalves\b/g, 'calf']];
const singular = (w) => (w.length > 3 && w.endsWith('s') && !w.endsWith('ss') ? w.slice(0, -1) : w);

/** Same clean form for what you say and for the exercise names, so they can be compared. */
export function clean(text) {
  let s = ' ' + String(text).toLowerCase() + ' ';
  s = s.replace(/×/g, ' x ').replace(/[’']/g, '').replace(/(\d),(?=\d{3}\b)/g, '$1');
  s = s.replace(/(\d)\s*-\s*(?=\d)/g, '$1 , ').replace(/-/g, ' ');
  s = s.replace(/\.(?!\d)/g, ' ; ').replace(/([,;\n@+&])/g, (m) => (m === '\n' ? ' ; ' : m === '&' ? ' and ' : m === '+' ? ' , ' : ` ${m} `));
  s = s.replace(/(\d)([a-z])/g, '$1 $2').replace(/\bx(\d)/g, 'x $1');
  s = s.replace(/[^a-z0-9.,;@ ]/g, ' ');
  for (const [re, to] of JOIN) s = s.replace(re, to);
  const words = numberWords(s.split(/\s+/).filter(Boolean));
  return words.map((w) => (/^[a-z]/.test(w) ? singular(w) : w)).join(' ');
}

const UNIT = {
  set: 'SET', sex: 'SET', sat: 'SET', cent: 'SET',
  rep: 'N', wrap: 'N', rap: 'N', rip: 'N', repetition: 'N', time: 'N',
  kg: 'KG', kgs: 'KG', kilo: 'KG', kilogram: 'KG', kilogramme: 'KG', kilos: 'KG',
  lb: 'LB', lbs: 'LB', pound: 'LB', min: 'MIN', minute: 'MIN', sec: 'SEC', second: 'SEC', hour: 'HR',
};
const isNum = (w) => /^\d+(\.\d+)?$/.test(w);
const FILLER = new Set(('i did do done have had just today now my a an the of at with for on by x into and then next also some um uh ok okay please add log exercise workout set rep kg each per side hand weight bodyweight body no only was were it to '
  + 'more another total after that finished completed we lets let start started first last in me than , ; @ .').split(' '));

/* ---------------------------------------------------------------- finding the exercise */
function aliasList(custom) {
  const list = [];
  for (const ex of [...custom, ...CATALOG]) for (const a of [ex.name, ...(ex.also || [])]) list.push({ ex, words: clean(a).split(' ') });
  return list.sort((a, b) => b.words.length - a.words.length);
}

function findExercises(words, aliases) {
  const hits = [];
  for (let i = 0; i < words.length;) {
    const hit = aliases.find((a) => a.words.every((w, k) => w === words[i + k]));
    if (hit) { hits.push({ ex: hit.ex, start: i, end: i + hit.words.length }); i += hit.words.length; } else i++;
  }
  // "incline … press": an exact name wins; nothing else to do here.
  return hits;
}

function distance(a, b) {
  let prev = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const row = [i];
    for (let j = 1; j <= b.length; j++) row[j] = Math.min(prev[j] + 1, row[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    prev = row;
  }
  return prev[b.length];
}

/** Close spelling / mis-heard name → known exercise. */
function fuzzy(name, aliases) {
  let best = null;
  for (const a of aliases) {
    const t = a.words.join(' ');
    const score = 1 - distance(name, t) / Math.max(name.length, t.length);
    if (!best || score > best.score) best = { ex: a.ex, score };
  }
  return best && best.score >= 0.75 ? best.ex : null;
}

/** The known exercise with exactly this name (or a usual other name for it). */
export function exactExercise(text, custom = []) {
  const t = clean(text);
  return t ? aliasList(custom).find((a) => a.words.join(' ') === t)?.ex || null : null;
}

/* ---------------------------------------------------------------- reading the numbers */
const round = (n) => Math.round(n * 100) / 100;

function readSets(words, unit) {
  let s = words.join(' ');
  // "first set 12 rep second set 10" / "set 1 12 rep" — the counters are not data
  s = s.replace(/\b(first|second|third|fourth|fifth|last|next) set\b/g, ';').replace(/(^|[^\d ] ?)set \d+(?= (?:, )?\d)/g, '$1;');
  // "3 x 10", "3 by 10", "3 into 10"; a big first number is the weight: "40 x 10"
  s = s.replace(/(\d+(?:\.\d+)?) (kg|kilo)? ?(?:x|by|into) (\d+)(?! (?:kg|kilo))/g, (_, a, k, b) => (k || Number(a) > 10 ? `${a} kg ${b} rep` : `${a} set ${b} rep`));
  const w = s.split(' ').filter(Boolean);

  // 1. numbers with their unit, plus a hint from the word before
  const toks = [];
  let hint = null;
  let fresh = true; // true when a separator came before this number
  for (let i = 0; i < w.length; i++) {
    if (isNum(w[i])) {
      const u = UNIT[w[i + 1]];
      toks.push({ v: Number(w[i]), u: u || null, hint, fresh });
      if (u) i++;
      hint = null; fresh = false;
    } else if (w[i] === 'at' || w[i] === 'with' || w[i] === '@') hint = 'KG';
    else if (w[i] === 'of' || w[i] === 'for') hint = 'N';
    else if (w[i] === ',' || w[i] === ';' || w[i] === 'and') fresh = true;
  }
  for (const t of toks) {
    if (t.u === 'LB') { t.v = round(t.v * 0.45359237); t.u = 'KG'; }
    if (t.u === 'HR') { t.v *= 60; t.u = 'MIN'; }
  }

  // 2. timed exercises only care about time
  if (unit !== 'reps') {
    const want = unit === 'min' ? 'MIN' : 'SEC';
    const times = toks.filter((t) => t.u === 'MIN' || t.u === 'SEC');
    const val = (t) => (!t.u || t.u === 'N' || t.u === want ? t.v : want === 'MIN' ? round(t.v / 60) : t.v * 60);
    const sets = toks.find((t) => t.u === 'SET');
    const src = times.length ? times : toks.filter((t) => t !== sets && t.u !== 'KG');
    if (!src.length) return [];
    if (sets && src.length === 1) return Array.from({ length: clampSets(sets.v) }, () => ({ n: val(src[0]), kg: null }));
    return src.map((t) => ({ n: val(t), kg: null }));
  }
  let list = toks.filter((t) => t.u !== 'MIN' && t.u !== 'SEC');

  // 3. give every bare number a unit
  const bare = list.filter((t) => !t.u);
  if (bare.length === list.length && !list.some((t) => t.hint)) {
    if (list.length === 3 && list[0].v <= 6 && !list[1].fresh) { list[0].u = 'SET'; list[1].u = 'N'; list[2].u = 'KG'; }
    else if (list.length === 2 && list[0].v <= 6 && list[1].v > list[0].v && !list[1].fresh) { list[0].u = 'SET'; list[1].u = 'N'; }
  }
  const nSets = list.find((t) => t.u === 'SET')?.v;
  for (let i = 0; i < list.length; i++) {
    if (list[i].u) continue;
    let j = i;
    while (j < list.length && !list[j].u && (j === i || !list[j].hint)) j++;
    const run = list.slice(i, j);
    const next = j < list.length && !list[j].hint ? list[j] : null;
    const have = (u) => list.slice(0, i).some((t) => t.u === u);
    let u;
    if (run[0].hint) u = run[0].hint;
    else if (next?.u === 'KG') u = run.length + 1 === nSets || have('N') ? 'KG' : 'N';
    else if (next?.u === 'N') u = run.length === 1 && run[0].v >= 20 && run[0].v > next.v ? 'KG' : 'N';
    else if (have('N') && !have('KG')) u = 'KG';
    else if (have('KG') && have('N')) u = list[i - 1].u === 'KG' ? 'N' : 'KG';
    else u = 'N';
    // "10 rep 40 kg 8 45": after a pair, bare numbers keep alternating reps, weight
    if (!run[0].hint && have('KG') && have('N') && run.length % 2 === 0 && !next) {
      const firstKG = list.findIndex((t) => t.u === 'KG') < list.findIndex((t) => t.u === 'N');
      run.forEach((t, k) => { t.u = (k % 2 === 0) === firstKG ? 'KG' : 'N'; });
    } else run.forEach((t) => { t.u = u; });
    i = j - 1;
  }

  // 4. build the sets
  if (nSets) {
    const groups = [[]];
    let seen = false;
    for (const t of list) {
      if (t.u === 'SET' && seen) groups.push([]);
      if (t.u === 'SET') seen = true;
      groups.at(-1).push(t);
    }
    return groups.flatMap((g) => {
      const n = clampSets(g.find((t) => t.u === 'SET').v);
      const reps = g.filter((t) => t.u === 'N').map((t) => t.v);
      const kgs = g.filter((t) => t.u === 'KG').map((t) => t.v);
      return Array.from({ length: Math.max(n, Math.min(reps.length, 20)) }, (_, i) => ({ n: reps[i] ?? reps.at(-1) ?? null, kg: kgs[i] ?? kgs.at(-1) ?? null }));
    });
  }
  const kgs = list.filter((t) => t.u === 'KG');
  if (!list.some((t) => t.u === 'N')) return kgs.map((t) => ({ n: null, kg: t.v }));
  const out = [];
  if (list[0].u === 'KG') {
    let kg = null;
    for (const t of list) { if (t.u === 'KG') kg = t.v; else out.push({ n: t.v, kg }); }
  } else {
    let from = 0;
    for (const t of list) {
      if (t.u === 'N') out.push({ n: t.v, kg: null });
      else { for (let i = from; i < out.length; i++) out[i].kg = t.v; from = out.length; }
    }
    for (let i = from; i < out.length; i++) out[i].kg = kgs.at(-1)?.v ?? null;
  }
  return out.slice(0, 20);
}
const clampSets = (n) => Math.max(1, Math.min(20, Math.round(n)));

/* ---------------------------------------------------------------- the whole sentence */
const title = (s) => s.charAt(0).toUpperCase() + s.slice(1);

/** @returns {{ex: object|null, newName: string|null, sets: {n:number|null, kg:number|null}[]}[]} */
export function parseWorkout(text, custom = []) {
  const aliases = aliasList(custom);
  const chunks = clean(text).split(/ ?(?:;|\band then\b|\bthen\b|\bafter that\b|\bfollowed by\b) ?/).map((c) => c.split(' ').filter(Boolean)).filter((c) => c.length);
  const out = [];
  const push = (ex, newName, words) => {
    const sets = readSets(words, ex?.unit || (ex || newName ? 'reps' : out.at(-1)?.ex?.unit) || 'reps');
    if (!ex && !newName) {
      if (!sets.length) return;
      if (out.length) { out.at(-1).sets.push(...sets); return; }
    }
    out.push({ ex, newName, sets });
  };

  for (const words of chunks) {
    const hits = findExercises(words, aliases);
    if (!hits.length) {
      const left = words.filter((w) => /^[a-z]/.test(w) && !FILLER.has(w) && !UNIT[w]).join(' ');
      if (left.length < 3) { push(null, null, words); continue; }
      const ex = fuzzy(left, aliases);
      push(ex, ex ? null : title(left), words);
      continue;
    }
    let from = 0;
    hits.forEach((h, i) => {
      const next = hits[i + 1];
      let to = words.length;
      if (next) {
        to = next.start;
        // "3 set of 10 bench press and 3 set of 12 squat": numbers after the last and/comma belong to the next one
        const numbersFirst = words.slice(from, h.start).some(isNum);
        if (numbersFirst) {
          const gap = words.slice(h.end, next.start);
          const cut = Math.max(gap.lastIndexOf('and'), gap.lastIndexOf(','));
          to = h.end + (cut >= 0 ? cut : gap.findIndex(isNum) >= 0 ? gap.findIndex(isNum) : gap.length);
        }
      }
      push(h.ex, null, [...words.slice(from, h.start), ',', ...words.slice(h.end, to)]);
      from = to;
    });
  }
  return out;
}
