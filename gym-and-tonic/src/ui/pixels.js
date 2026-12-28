// The yellow as slow, shimmering pixels, and a small pixel athlete crossing the top of a card: football, basketball, skipping, tennis.
// One canvas, drawn at a third of its size, 12 frames a second. It stops by itself when the canvas leaves the page.
const CELL = 3; // one athlete pixel on screen; the background uses squares of two
const SPEED = 21; const PAUSE = 1.6; // athlete pixels a second; seconds between two passes
// In dark mode the athlete turns white and the pale yellow becomes a deep one; the bright yellow stays
const LIGHT = { INK: '#19181A', FAR: '#77757C', BALL: '#5E5DC4', TONES: ['#FFFFFF', '#FAF7B0', '#F2EB40'], from: 0.2, over: 0.62 };
const DARK = { INK: '#FFFFFF', FAR: '#A5A4A9', BALL: '#A9A8F2', TONES: ['#19181A', '#57541F', '#F2EB40'], from: 0.5, over: 0.5 };
let { INK, FAR, BALL, TONES, from, over } = LIGHT;
const night = matchMedia('(prefers-color-scheme: dark)');
const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
const ACTS = ['football', 'basketball', 'skipping', 'tennis'];

/** `ground()` gives the element the athlete runs on, or nothing for the background alone. */
export function pixels(canvas, ground = () => null) {
  const g = canvas.getContext('2d');
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  let W = 0; let H = 0; let last = -1;
  const px = (x, y, c, w = 1, h = w) => { g.fillStyle = c; g.fillRect(Math.round(x), Math.round(y), w, h); };
  const line = (x, y, X, Y, c, w = 2) => { const n = Math.ceil(Math.max(Math.abs(X - x), Math.abs(Y - y), 1)); for (let i = 0; i <= n; i++) px(x + (X - x) * i / n - w / 2, y + (Y - y) * i / n - w / 2, c, w); };
  const ball = (x, y, c = BALL, r = 2) => { px(x - r, y - r + 1, c, r * 2, r * 2 - 2); px(x - r + 1, y - r, c, r * 2 - 2, r * 2); };
  const go = (p, deg, len) => [p[0] + Math.sin(deg * Math.PI / 180) * len, p[1] + Math.cos(deg * Math.PI / 180) * len]; // 0 = down, 90 = ahead

  function sky(t, floor) {
    for (let y = 0; y < H; y += 2) {
      // with an athlete: pale right behind them, then deeper. Without: one slow climb
      const k = Math.min(1, Math.max(0, floor ? (y < floor ? (y - floor + 24) / 24 * 0.42 : 0.42 + (y - floor) / (H - floor) * 0.8) : (y / H - from) / over));
      for (let x = 0; x < W; x += 2) {
        const wave = Math.sin(x * 0.07 + y * 0.03 + t * 0.5) + Math.sin(x * 0.031 - y * 0.05 - t * 0.33);
        const v = Math.min(1.999, Math.max(0, k * 2 + wave * 0.17 * Math.min(1, k * 5)));
        const tone = Math.floor(v) + (v % 1 > (BAYER[(x / 2) % 4 + 4 * ((y / 2) % 4)] + 0.5) / 16 ? 1 : 0);
        if (tone) px(x, y, TONES[Math.min(2, tone)], 2);
      }
    }
  }
  /** Legs and arms are [upper, lower] angles; the lowest foot stands on `floor`, `up` lifts everything. */
  function body(x, floor, { lean = 8, near, far, armN, armF, up = 0 }) {
    const reach = ([a, b]) => go(go([0, 0], a, 4.6), b, 4.8)[1];
    const hip = [x, floor - Math.max(reach(near), reach(far)) - up - 1];
    const neck = go(hip, 180 - lean, 6.5);
    const limb = (from, [a, b], l, c, w) => { const m = go(from, a, l); const e = go(m, b, l); line(...from, ...m, c, w); line(...m, ...e, c, w); return e; };
    limb(neck, armF, 3.4, FAR, 1); const ff = limb(hip, far, 4.7, FAR, 2); px(ff[0], ff[1] - 1, FAR, 2, 1);
    line(...hip, ...neck, INK, 3);
    const nf = limb(hip, near, 4.7, INK, 2); px(nf[0], nf[1] - 1, INK, 2, 1);
    const head = go(neck, 180 - lean, 4.4); px(head[0] - 2, head[1] - 1, INK, 5, 3); px(head[0] - 1, head[1] - 2, INK, 3, 5);
    const hand = limb([neck[0], neck[1] + 1], armN, 3.4, INK, 2);
    return { hand, head, hip };
  }
  const leg = (p) => { const a = 6 + 38 * Math.sin(p); return [a, a - 14 - 72 * Math.max(0, Math.cos(p))]; };
  const arm = (p) => { const a = -40 * Math.sin(p); return [a, a + 78]; };
  const run = (p) => ({ near: leg(p), far: leg(p + Math.PI), armN: arm(p), armF: arm(p + Math.PI), up: 1.2 * Math.abs(Math.sin(p * 1 + 0.6)) });

  function athlete(t, floor, spot) {
    const lead = (spot + 14) / SPEED; // seconds until the trick
    const hold = [0.5, 1, 3.4, 0.6]; // how long each trick takes
    const lengths = hold.map((h) => (W + 34) / SPEED + h + PAUSE);
    let s = t % lengths.reduce((a, b) => a + b); let n = 0;
    while (s > lengths[n]) { s -= lengths[n]; n++; }
    const act = ACTS[n]; const u = (s - lead) / hold[n]; const during = u >= 0 && u < 1;
    const x = -14 + SPEED * (s < lead ? s : Math.max(lead, s - hold[n])) + (during && act !== 'skipping' ? u * 4 : u >= 1 && act !== 'skipping' ? 4 : 0);
    const p = s * 9.5; let pose = run(p); const since = s - lead;
    if (act === 'football') {
      if (during) pose = u < 0.35 ? { ...pose, lean: 0, near: [-48, -100], far: [6, -4], armN: [50, 90], armF: [-60, -30], up: 0 } : { lean: -12, near: [78, 70], far: [-4, -10], armN: [-60, -30], armF: [60, 95], up: 0 };
      const hit = since - hold[n] * 0.35;
      if (hit < 0) ball(Math.min(x + 8 + 2 * Math.sin(p), spot + 9), floor - 2); else ball(spot + 9 + hit * 62, Math.min(floor - 2, floor - 2 - hit * 44 + hit * hit * 46));
      body(x, floor, pose);
    } else if (act === 'basketball') {
      if (during) { const up = 9 * Math.sin(Math.PI * u); pose = { lean: 2, near: [10 + 20 * (1 - u), -30 * Math.sin(Math.PI * u)], far: [-8, -40 * Math.sin(Math.PI * u)], armN: u < 0.75 ? [150, 172] : [120, 100], armF: [140, 165], up }; } else if (since < 0) pose.armN = [40, 62 + 26 * Math.cos(p)];
      const { hand } = body(x, floor, pose); const shot = since - hold[n] * 0.5;
      if (since < 0) ball(hand[0] + 2.5, floor - 2 - Math.abs(Math.cos(p / 2)) * (floor - hand[1] - 3));
      else if (shot < 0) ball(hand[0] + 1, hand[1] - 2.5); else ball(spot + 6 + shot * 40, Math.min(floor - 2, floor - 32 - shot * 30 + shot * shot * 42));
    } else if (act === 'skipping') {
      if (during) {
        const turn = since * 10.5; const up = 3.4 * Math.max(0, Math.cos(turn)); // the rope is lowest when the feet are up
        const { hand, hip } = body(x, floor, { lean: 0, near: [8, -8], far: [2, -14], armN: [28, 74], armF: [28, 74], up });
        const tip = [hip[0] + 11 * Math.sin(turn), hip[1] - 2 + 12.4 * Math.cos(turn) + up]; let was = hand;
        for (let i = 1; i <= 6; i++) { const k = i / 6; const bow = Math.sin(k * Math.PI) * 3; const q = [hand[0] + (tip[0] - hand[0]) * k + Math.cos(turn) * bow, hand[1] + (tip[1] - hand[1]) * k - Math.sin(turn) * bow]; line(...was, ...q, BALL, 1); was = q; }
      } else { const { hand } = body(x, floor, pose); line(hand[0], hand[1], hand[0] - 3, hand[1] + 4, BALL, 1); line(hand[0] - 3, hand[1] + 4, hand[0] - 6, hand[1] + 3, BALL, 1); }
    } else {
      if (during) { const a = u < 0.4 ? -70 : -70 + 190 * Math.min(1, (u - 0.4) / 0.35); pose = { lean: 4 + 8 * u, near: [34, 8], far: [-30, -46], armN: [a, a + 14], armF: [40, 90], up: 0 }; } else pose.armN = [30, 84];
      const { hand } = body(x, floor, pose); const d = during ? pose.armN[1] : 118; const mid = go(hand, d, 3); const top = go(hand, d, 6);
      line(...hand, ...mid, FAR, 1); ball(...top, INK, 3); ball(...top, TONES[1], 2);
      const hit = since - hold[n] * 0.62; const at = [spot + 13, floor - 13];
      if (hit < 0 && hit > -1.1) ball(at[0] - hit * 46, at[1] - Math.abs(Math.sin(hit * 3)) * 7, BALL, 2); else if (hit >= 0) ball(at[0] + hit * 70, Math.min(floor - 2, at[1] - hit * 26 + hit * hit * 14), BALL, 2);
    }
  }
  function draw(t) {
    ({ INK, FAR, BALL, TONES, from, over } = night.matches ? DARK : LIGHT);
    const r = canvas.getBoundingClientRect(); if (!r.width) return;
    const w = Math.ceil(canvas.offsetWidth / CELL); const h = Math.ceil(canvas.offsetHeight / CELL);
    if (w !== W || h !== H) { W = canvas.width = w; H = canvas.height = h; }
    const e = ground()?.getBoundingClientRect(); const k = W / r.width;
    const floor = e ? Math.round((e.top - r.top) * k) : 0;
    g.clearRect(0, 0, W, H); sky(t, floor);
    if (!e) return;
    px(0, floor, TONES[2], W, 2);
    athlete(t, floor, (e.left - r.left + e.width * 0.76) * k);
  }
  function tick(ms) {
    if (!canvas.isConnected) return;
    const f = Math.floor(ms / 83);
    if (f !== last) { last = f; draw(ms / 1000); }
    requestAnimationFrame(tick);
  }
  if (still) { const once = () => draw(4.6); new ResizeObserver(once).observe(canvas); night.addEventListener('change', once); } else requestAnimationFrame(tick);
}
