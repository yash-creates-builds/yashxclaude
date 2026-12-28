// Sends a shrunken photo or a description to /api/food and brings back the estimate.
const KEY = 'gymandtonic.pass'; // kept apart from the diary, so it never ends up in a backup file
const pass = () => { try { return localStorage.getItem(KEY) || ''; } catch { return ''; } };
export const hasPass = () => !!pass();
export const setPass = (p) => { try { if (p) localStorage.setItem(KEY, p); else localStorage.removeItem(KEY); } catch { /* private mode */ } };

/** Longest side 1024 px: enough for the AI, quick on mobile data. */
export async function shrink(file) {
  const url = URL.createObjectURL(file);
  try {
    const img = new Image();
    img.src = url;
    await img.decode();
    const k = Math.min(1, 1024 / Math.max(img.naturalWidth, img.naturalHeight));
    const c = document.createElement('canvas');
    c.width = Math.round(img.naturalWidth * k); c.height = Math.round(img.naturalHeight * k);
    c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
    return c.toDataURL('image/jpeg', 0.82);
  } finally { URL.revokeObjectURL(url); }
}

const WHY = {
  setup: 'Photo reading isn’t set up yet. It needs an AI key on the server. You can add food by hand.',
  busy: 'The AI is busy. Try again in a minute.',
  unreadable: 'I couldn’t read that one. Try a clearer photo, or add it by hand.',
};
/** → { items } or { error: message, code } */
export async function estimate(body) {
  let r;
  try {
    r = await fetch('/api/food', { method: 'POST', headers: { 'content-type': 'application/json', 'x-gym-passcode': encodeURIComponent(pass()) }, body: JSON.stringify(body), signal: AbortSignal.timeout(65000) });
  } catch { return { error: 'No connection. Try again, or add it by hand.' }; }
  let j = null;
  try { j = await r.json(); } catch { /* not our server's answer */ }
  if (r.ok && Array.isArray(j?.items)) return j.items.length ? j : { error: 'I couldn’t see any food in that. Try again, or add it by hand.' };
  const code = j?.error || (r.status === 404 || r.status === 405 ? 'setup' : 'failed');
  return { code, error: WHY[code] || 'That didn’t work. Try again, or add it by hand.' };
}
