// Runs the real /api/food code against a stand-in AI server.
import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import handler from '../api/food.js';

let reply; let sent;
const srv = createServer((q, r) => { let b = ''; q.on('data', (d) => { b += d; }); q.on('end', () => { sent = JSON.parse(b); r.writeHead(reply.status || 200, { 'content-type': 'application/json' }); r.end(JSON.stringify(reply.body)); }); });
await new Promise((ok) => srv.listen(0, ok));
process.env.ANTHROPIC_BASE_URL = `http://127.0.0.1:${srv.address().port}`;
console.error = () => {};
test.after(() => srv.close());

const call = async (body, pass = 'let me in 1', method = 'POST') => {
  const out = {};
  await handler({ method, headers: { 'x-gym-passcode': encodeURIComponent(pass) }, body }, { status(s) { out.status = s; return this; }, json(j) { out.body = j; } });
  return out;
};
const msg = (text, stop_reason = 'end_turn') => ({ body: { id: 'm', type: 'message', role: 'assistant', model: 'x', content: [{ type: 'text', text }], stop_reason, usage: { input_tokens: 1, output_tokens: 1 } } });

test('not set up', async () => { assert.equal((await call({ text: 'x' })).status, 503); process.env.ANTHROPIC_API_KEY = 'k'; process.env.GYM_PASSCODE = 'let me in 1'; });
test('wrong passcode never reaches the AI', async () => { sent = null; assert.equal((await call({ text: 'x' }, 'nope')).status, 401); assert.equal(sent, null); });
test('bad input', async () => { for (const b of [undefined, {}, { image: '<svg>' }, { text: 'a'.repeat(501) }]) assert.equal((await call(b)).status, 400); });
test('photo → items', async () => {
  reply = msg(JSON.stringify({ items: [{ name: 'Dal', portion: '1 bowl', kcal: 180.4, protein_g: 10, carbs_g: 24, fat_g: -5 }] }));
  assert.deepEqual(await call({ image: 'aGVsbG8=' }), { status: 200, body: { items: [{ name: 'Dal', portion: '1 bowl', kcal: 180, p: 10, c: 24, f: 0 }] } });
  assert.equal(sent.messages[0].content[0].type, 'image');
});
test('refusal, bad key, busy', async () => {
  reply = msg('', 'refusal'); assert.equal((await call({ text: 'dal' })).status, 502);
  reply = { status: 401, body: { type: 'error', error: { type: 'authentication_error', message: 'no' } } }; assert.equal((await call({ text: 'dal' })).status, 503);
  reply = { status: 429, body: { type: 'error', error: { type: 'rate_limit_error', message: 'no' } } }; assert.equal((await call({ text: 'dal' })).status, 429);
});
