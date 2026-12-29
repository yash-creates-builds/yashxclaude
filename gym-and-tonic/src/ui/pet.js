// The sport pets, drawn from Yash's own pictures. Every number is a place in the original 1536 × 1024 picture.
// Colours follow the page: yellow body, --on-hi for the face, --ink for the legs (brown in light mode, white in dark).
const { sin, cos, PI, min, max, abs, hypot, acos, atan2 } = Math;
const rad = (d) => (d * PI) / 180;

/* body: shapes. eyes: x, y, tilt. legs: hip, knee, ankle, toe. at: middle and lowest point of the body. mid: middle of the drawing. */
const ART = {
  running: { mid: 314, at: [335, 386], secs: 0.72, eyes: [[391, 265, -6], [437, 253, -6]], legs: [[[282, 366], [228, 430], [168, 412], [147, 441]], [[362, 374], [408, 392], [439, 463], [470, 441]]],
    body: ['M374,174C436,174 485,214 485,268C485,334 420,386 345,386C270,386 215,352 118,349C98,347 98,328 114,322C150,311 210,293 212,279C212,264 160,274 148,264C140,255 146,242 160,238C230,222 300,174 374,174Z'] },
  football: { mid: 772, at: [766, 397], secs: 1.7, eyes: [[809, 231, -6], [852, 216, -6]], legs: [[[765, 385], [761, 430], [735, 466], [765, 467]], [[852, 346], [884, 362], [910, 379], [930, 346]]],
    body: ['M766,122C841,122 902,183 902,259C902,335 841,397 766,397C691,397 631,335 631,259C631,183 691,122 766,122Z'],
    patch: 'M711.5,133.7C752,136 766,164 750,190C740,204 725,218 712,236C694,262 660,260 632.8,235A135.5,137.5 0 0 1 711.5,133.7Z' },
  badminton: { mid: 1250, at: [1208, 419], secs: 1.5, eyes: [[1207, 334, 3], [1250, 332, 3]], legs: [[[1168, 398], [1142, 452], [1099, 414], [1083, 438]], [[1226, 406], [1246, 428], [1267, 480], [1292, 458]]],
    body: ['M1154,265C1205,254 1262,270 1299,315C1294,340 1292,352 1286,370C1274,400 1244,419 1208,419C1160,419 1122,388 1122,340C1122,310 1136,288 1154,265Z', 'M1160,249C1162,210 1158,170 1158,135C1160,104 1183,85 1208,85C1236,86 1250,106 1245,130L1209,248Q1184,245 1160,249Z',
      'M1219,250L1253,132C1262,110 1280,101 1298,101C1328,102 1345,130 1336,154C1334,160 1330,166 1326,171L1264,265Q1242,255 1219,250Z', 'M1274,270L1341,165C1352,148 1366,142 1380,142C1408,143 1424,170 1414,192C1411,200 1404,208 1396,214C1366,238 1336,268 1307,300Q1292,282 1274,270Z'] },
  swimming: { mid: 288, at: [300, 881], secs: 1.7, eyes: [[330, 776, -8], [370, 763, -8]], legs: [[[190, 834], [148, 858], [113, 836], [85, 855]], [[245, 862], [213, 890], [147, 886], [128, 917]]],
    body: ['M384,634C432,634 467,662 467,697C467,714 460,721 452,721C440,721 434,702 416,702C402,702 394,716 394,735C394,775 430,812 484,807C492,807 493,813 489,819C460,860 400,882 328,882C250,882 180,850 148,816C138,806 134,796 134,788C134,780 140,777 148,776C195,772 230,740 262,702C300,656 340,634 384,634Z'] },
  cycling: { mid: 770, at: [770, 875], secs: 0.95, eyes: [[771, 634, -8], [812, 621, -8]], legs: [[[716, 858], [700, 908], [643, 881], [634, 911]], [[828, 850], [878, 880], [846, 933], [881, 925]]],
    body: ['M770,581C852,581 919,647 919,728C919,809 852,875 770,875C688,875 621,809 621,728C621,647 688,581 770,581ZM770,664C732,664 701,694 701,732C701,770 732,801 770,801C808,801 839,770 839,732C839,694 808,664 770,664Z'] },
  hiking: { mid: 1232, at: [1215, 846], secs: 1.5, eyes: [[1219, 724, -8], [1258, 712, -8]], legs: [[[1178, 848], [1160, 880], [1131, 928], [1167, 930]], [[1300, 806], [1338, 816], [1346, 866], [1379, 845]]],
    body: ['M1248,597C1264,597 1275,608 1283,624C1293,645 1299,664 1305,678C1309,686 1313,686 1318,679C1328,664 1337,657 1346,657C1360,657 1372,666 1384,684C1400,708 1414,732 1425,760C1432,778 1426,791 1408,793C1380,793 1360,794 1322,807C1260,829 1200,851 1150,862C1110,870 1074,868 1070,842C1070,826 1080,812 1092,790L1206,628C1218,608 1232,597 1248,597Z'] },
};
const SIZE = [0.44, 0.54, 0.77, 0.94, 1]; // how big each stage is

const n = (v) => String(Math.round(v * 10) / 10);
const P = (p) => `${n(p[0])},${n(p[1])}`;
const mix = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
const shin = ([h, k, a]) => `M${P(h)}L${P(mix(h, k, 0.35))}Q${P(k)} ${P(mix(k, a, 0.7))}L${P(a)}`;
const foot = ([, , a, t]) => `M${P(a)}L${P(t)}`;
const from = (p, deg, r) => [p[0] + sin(rad(deg)) * r, p[1] + cos(rad(deg)) * r]; // 0° = straight down, + = forward
/** A leg from its angles: thigh, how far the knee bends, which way the foot points. */
function bend(hip, thigh, knee, toe, len, footLen = 36) { const k = from(hip, thigh, len * 1.08); const a = from(k, thigh - knee, len); return [hip, k, a, from(a, thigh - knee + toe, footLen)]; }
/** A leg that has to end at one place, for pedalling. */
function reach(hip, end, l1, l2, toe) {
  const dx = end[0] - hip[0]; const dy = end[1] - hip[1]; const d = min(hypot(dx, dy), l1 + l2 - 1);
  const a = atan2(dx, dy) + acos((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d));
  return [hip, [hip[0] + sin(a) * l1, hip[1] + cos(a) * l1], end, from(end, toe, 36)];
}

/** One moment of a pet's movement, `u` from 0 to 1: its two legs, how high it is, how far it leans. `s` = how long the legs are. */
function pose(id, u, s) {
  const { legs } = ART[id]; const h = legs.map((l) => l[0]); const p = 2 * PI * u; const two = (f) => [0, 1].map((j) => f(h[j], j));
  if (id === 'running') return { legs: two((x, j) => { const q = p + PI * j + 2.6; return bend(x, 10 + 48 * sin(q), 14 + 78 * max(0, cos(q)), 100, 54 * s); }), up: [0, -9 * abs(sin(p + 0.9))], lean: 2 * sin(2 * p) };
  if (id === 'cycling') return { legs: two((x, j) => { const q = p + PI * j; return reach(x, [x[0] + 8 + 30 * s * sin(q), x[1] + (62 - 24 * cos(q)) * s], 50 * s, 46 * s, 82 + 14 * sin(q)); }), up: [0, -3 * cos(2 * p)], lean: 2.5 * sin(p) };
  if (id === 'hiking') return { legs: two((x, j) => { const q = p + PI * j; const k = max(0, sin(q)); return bend(x, -16 + 34 * k + 14 * cos(q), 10 + 58 * k, 92, 44 * s); }), up: [0, -7 * abs(sin(p))], lean: 3 * sin(p) };
  if (id === 'swimming') return { legs: two((x, j) => { const q = 2 * p + PI * j; return bend(x, -72 + 17 * sin(q), 14 + 14 * cos(q), 30, 40 * s); }), up: [6 * sin(p), 7 * cos(p)], lean: 4 * sin(p) };
  if (id === 'football') {
    const keys = [[0, -30, 60], [0.22, -48, 85], [0.42, 72, 8], [0.55, 78, 14], [0.8, 10, 40], [1, -30, 60]];
    const i = max(1, keys.findIndex((k) => u <= k[0])); const [a, x, y] = keys[i - 1]; const [b, x2, y2] = keys[i]; const e = (1 - cos((PI * (u - a)) / (b - a))) / 2; const thigh = x + (x2 - x) * e;
    return { legs: [legs[0].map((q) => mix(legs[0][0], q, s)), bend([845, 350], thigh, y + (y2 - y) * e, 96, 42 * s)], up: [0, 0], lean: -thigh * 0.11 };
  }
  const air = u >= 0.25 && u <= 0.85 ? sin((PI * (u - 0.25)) / 0.6) : 0; const dip = min(1, max(0, 1 - abs(u - 0.14) / 0.14) + 0.6 * max(0, 1 - abs(u - 0.93) / 0.08));
  return { legs: [bend(h[0], 8 - 62 * air + 34 * dip, 16 + 44 * air + 74 * dip, 95, 44 * s), bend(h[1], 8 + 30 * air + 34 * dip, 16 - 4 * air + 74 * dip, 95, 44 * s)], up: [0, -44 * air + 22 * dip], lean: -5 * air };
}

/** The still pose of each stage. The last one is the pose in Yash's picture. */
function stand(id, stage) {
  const { legs } = ART[id]; if (stage === 4) return legs;
  const hips = id === 'hiking' ? [[1170, 842], [1285, 842]] : id === 'badminton' ? [[1180, 398], [1236, 398]] : legs.map((l) => l[0]);
  const swim = id === 'swimming' && stage > 1;
  const way = swim ? [[-76, 8], [-58, 10]] : { 1: [[-14, 8], [10, 8]], 2: [[-42, 46], [34, 12]], 3: [[-50, 44], [44, 8]] }[stage];
  return way.map(([t, k], j) => bend(hips[j], t, k, swim ? 30 : 95, [0, 24, 42, 56][stage] * (id === 'swimming' ? 0.78 : 1), [0, 26, 32, 36][stage]));
}

const line = (d, w, inner = '') => `<path d="${d}" stroke-width="${w}">${inner}</path>`;
const limbs = (list) => `<g class="limb">${list}</g>`;
function eyes(id, look, big) {
  return ART[id].eyes.map(([x, y, tilt]) => {
    const turn = `transform="rotate(${tilt} ${x} ${y})"`;
    if (look === 'open') return `<ellipse cx="${x}" cy="${y}" rx="${n(11.3 * big)}" ry="${n(17 * big)}" ${turn}/>`;
    const q = 15 * big; const v = (look === 'asleep' ? 24 : -24) * big; const y0 = y - v / 3;
    return `<path class="lid" d="M${n(x - q)},${n(y0)}C${n(x - q)},${n(y0 + v)} ${n(x + q)},${n(y0 + v)} ${n(x + q)},${n(y0)}" ${turn} stroke-width="${n(8.5 * big)}"/>`;
  }).join('');
}
const torso = (id, look, big = 1) => `${ART[id].body.map((d) => `<path class="skin" d="${d}"/>`).join('')}<g class="face">${ART[id].patch ? `<path class="patch" d="${ART[id].patch}"/>` : ''}${eyes(id, look, big)}</g>`;
const low = (legs) => max(...legs.flatMap((l) => [l[2][1], l[3][1]])) + 12;

function still(id, stage) {
  const { at: [x, y], eyes: [e1, e2] } = ART[id]; const tilt = id === 'hiking' && stage < 4 ? ` transform="rotate(16 ${x} ${y})"` : '';
  if (stage === 0) {
    const mid = min(max(id === 'cycling' ? x + 12 : (e1[0] + e2[0]) / 2, x + 4), x + 40);
    return { art: `<g class="breathe"><g${tilt}>${torso(id, 'asleep', 1.15)}</g></g>${limbs([-30, 30].map((d) => line(`M${mid + d - 4},${y - 2}L${mid + d + 5},${y - 26}`, 30)).join(''))}`, ground: y + 13 };
  }
  const legs = stand(id, stage); const w = [0, 25, 22, 20, 20][stage];
  const ground = stage === 4 ? low(legs) + 46 : id === 'swimming' && stage > 1 ? max(low(legs), y) + 20 * (stage - 1) : low(legs);
  return { art: limbs(legs.map((l) => line(shin(l), w) + line(foot(l), w + 3)).join('')) + `<g${tilt}>${torso(id, stage === 4 ? 'happy' : 'open', [0, 1.25, 1.1, 1, 1][stage])}</g>`, ground };
}
const FRAMES = 16;
function moving(id, stage) {
  const { at: [x, y], secs } = ART[id]; const s = [0, 0.55, 0.85, 1, 1][stage]; const w = [0, 25, 22, 20, 20][stage];
  const all = Array.from({ length: FRAMES + 1 }, (_, i) => pose(id, i / FRAMES, s));
  const run = (tag, attr, vals) => `<${tag} ${attr} values="${vals.join(';')}" dur="${secs}s" repeatCount="indefinite"/>`;
  const legs = [0, 1].map((j) => [[shin, w], [foot, w + 3]].map(([f, k]) => line(f(all[0].legs[j]), k, run('animate', 'attributeName="d"', all.map((a) => f(a.legs[j]))))).join('')).join('');
  const turn = (type, vals) => run('animateTransform', `attributeName="transform" type="${type}"`, vals);
  return {
    art: `<g>${turn('translate', all.map((a) => P(a.up)))}${limbs(legs)}<g>${turn('rotate', all.map((a) => `${n(a.lean)} ${x} ${y}`))}${torso(id, stage === 4 ? 'happy' : 'open', [0, 1.25, 1.1, 1, 1][stage])}</g></g>`,
    ground: max(...all.map((a) => low(a.legs) + a.up[1]), id === 'swimming' ? y + 20 : 0),
  };
}
const calm = () => globalThis.matchMedia?.('(prefers-reduced-motion: reduce)').matches;

/**
 * A pet as an SVG picture. `stage` 0 to 4. `move` plays its sport (a newborn only breathes).
 * `close` moves the camera nearer to the small ones, for small places.
 */
export function pet(id, stage, { move = false, close = false, title = '' } = {}) {
  const { art, ground } = move && stage && !calm() ? moving(id, stage) : still(id, stage);
  const zoom = SIZE[stage]; const see = close ? zoom ** 0.6 : 1; const W = 470 * see; const H = 496 * see;
  return `<svg class="pet" viewBox="${n(-W / 2)} ${n(8 - H)} ${n(W)} ${n(H)}" ${title ? `role="img" aria-label="${title}"` : 'aria-hidden="true"'}><g transform="scale(${zoom}) translate(${n(-ART[id].mid)} ${n(-ground)})">${art}</g></svg>`;
}
