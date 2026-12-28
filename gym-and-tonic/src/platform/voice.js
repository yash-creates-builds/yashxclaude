// Speech to text, using the browser's own engine (Chrome, Edge, Safari). Nothing is recorded by Gym and Tonic.
const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
export const canListen = !!SR;

const WHY = {
  'not-allowed': 'Microphone is blocked. Allow it in your browser settings, or type it.',
  'service-not-allowed': 'Voice is off on this phone. Use the mic on your keyboard, or type it.',
  'audio-capture': 'No microphone found. Type it instead.',
  network: 'Voice needs internet. Type it instead.',
  'no-speech': 'I didn’t hear anything. Try again.',
};

let rec = null;
/** onText(text) while you speak · onDone(text) once · onError(message) */
export function listen({ onText, onDone, onError }) {
  stop();
  const r = new SR();
  rec = r;
  r.lang = 'en-IN';
  r.interimResults = true;
  r.continuous = false;
  let text = '';
  let failed = false;
  r.onresult = (e) => { text = Array.from(e.results, (x) => x[0].transcript).join(' ').trim(); onText(text); };
  r.onerror = (e) => { if (e.error === 'aborted') return; failed = true; onError(WHY[e.error] || 'Voice didn’t work. Type it instead.'); };
  // Some iPhones never mark a result "final", so the last text heard is used.
  r.onend = () => { if (rec === r) rec = null; if (!failed) onDone(text); };
  try { r.start(); } catch { rec = null; onError('Voice didn’t start. Try again.'); }
}
/** Stop listening and use what was heard, even if the phone's speech engine never answers. */
export function finish() {
  const r = rec;
  if (!r) return;
  r.stop();
  setTimeout(() => { if (rec === r) { const end = r.onend; stop(); end(); } }, 1500);
}
export function stop() { if (!rec) return; const r = rec; rec = null; r.onend = r.onresult = r.onerror = null; r.abort(); }
