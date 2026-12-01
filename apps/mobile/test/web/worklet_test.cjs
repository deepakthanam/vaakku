// Run: node test/web/worklet_test.cjs
const assert = require('assert');
const { Resampler, Framer, PlayQueue } = require('../../web/audio/vaakku_worklet.js');

for (const rate of [16000, 44100, 48000]) {
  const frames = [];
  // Transfers the buffer, as postMessage does in the worklet.
  const framer = new Framer(1600, (f) => frames.push(new Int16Array(structuredClone(f.buffer, { transfer: [f.buffer] }))));
  const r = new Resampler(rate, 16000);
  let n = 0;
  for (let t = 0; t < rate * 10; t += 128) {
    const b = new Float32Array(128);
    for (let i = 0; i < 128; i++) b[i] = 0.5 * Math.sin((2 * Math.PI * 1000 * (t + i)) / rate);
    r.push(b, (v) => { n++; framer.add(v); });
  }
  assert(Math.abs(n - 160000) < 100, `rate ${rate}: ${n} samples in 10 s`);
  assert.strictEqual(frames.length, Math.floor(n / 1600));
  assert(frames.every((f) => f.byteLength === 3200));
  const f = frames[20];
  let z = 0, peak = 0;
  for (let i = 1; i < 1600; i++) {
    if (f[i - 1] < 0 && f[i] >= 0) z++;
    peak = Math.max(peak, f[i]);
  }
  assert(Math.abs(z - 100) <= 1, `1 kHz stays 1 kHz (${z} cycles in 100 ms)`);
  assert(Math.abs(peak - 16384) < 400, `level kept (${peak})`);
}

// 10 kHz must be filtered out rather than folded down to 6 kHz.
{
  const r = new Resampler(48000, 16000);
  const x = Float32Array.from({ length: 48000 }, (_, i) => 0.5 * Math.sin((2 * Math.PI * 10000 * i) / 48000));
  let peak = 0, n = 0;
  r.push(x, (v) => { if (n++ > 200) peak = Math.max(peak, Math.abs(v)); });
  assert(peak < 0.02, `alias peak ${peak}`);
}

{
  const q = new PlayQueue(48000);
  q.add(new Int16Array(24000).fill(8000));
  assert(Math.abs(q.length - 48000) < 100);
  const out = new Float32Array(128);
  q.read(out);
  q.read(out);
  assert(out[100] > 0.2);
  q.flush();
  assert.strictEqual(q.read(out), 0);
  assert(out.every((v) => v === 0), 'silent in the next 128-sample block after a flush');
  q.add(new Int16Array(2400).fill(8000));
  assert(q.read(out) > 0, 'plays again after a flush');
}
console.log('worklet ok');
