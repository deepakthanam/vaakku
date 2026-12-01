// Capture: device-rate float -> PCM16 mono 16 kHz in exact 3200-byte frames.
// Playback: PCM16 24 kHz -> device rate, with a queue that can be dropped at once.

const PHASES = 64;
const TAPS = 48;

// Windowed-sinc polyphase low-pass. `cutoff` is a fraction of the input rate.
function buildFilter(cutoff) {
  const table = [];
  for (let p = 0; p <= PHASES; p++) {
    const row = new Float32Array(TAPS);
    let sum = 0;
    for (let t = 0; t < TAPS; t++) {
      const x = t - (TAPS / 2 - 1) - p / PHASES;
      const s = x === 0 ? 2 * cutoff : Math.sin(2 * Math.PI * cutoff * x) / (Math.PI * x);
      row[t] = s * (0.5 + 0.5 * Math.cos((2 * Math.PI * x) / TAPS));
      sum += row[t];
    }
    for (let t = 0; t < TAPS; t++) row[t] /= sum;
    table.push(row);
  }
  return table;
}

// The read position is an integer fraction (num/outRate), so it never drifts.
class Resampler {
  constructor(inRate, outRate) {
    this.inRate = inRate;
    this.outRate = outRate;
    this.filter = buildFilter(0.46 * Math.min(1, outRate / inRate));
    this.reset();
  }
  reset() {
    this.buf = new Float32Array(TAPS - 1);
    this.pos = 0;
    this.num = 0;
  }
  push(input, emit) {
    const all = new Float32Array(this.buf.length + input.length);
    all.set(this.buf);
    all.set(input, this.buf.length);
    while (this.pos + TAPS <= all.length) {
      const row = this.filter[Math.round((this.num / this.outRate) * PHASES)];
      let v = 0;
      for (let t = 0; t < TAPS; t++) v += all[this.pos + t] * row[t];
      emit(v);
      this.num += this.inRate;
      const step = Math.floor(this.num / this.outRate);
      this.num -= step * this.outRate;
      this.pos += step;
    }
    const drop = Math.min(this.pos, all.length);
    this.buf = all.slice(drop);
    this.pos -= drop;
  }
}

class Framer {
  constructor(samples, emit) {
    this.size = samples;
    this.view = new Int16Array(samples);
    this.n = 0;
    this.emit = emit;
  }
  add(v) {
    const s = Math.max(-1, Math.min(1, v));
    this.view[this.n++] = Math.round(s < 0 ? s * 32768 : s * 32767);
    if (this.n === this.size) {
      this.emit(this.view);
      // emit() transfers the buffer away, which empties the old view.
      this.view = new Int16Array(this.size);
      this.n = 0;
    }
  }
}

class PlayQueue {
  constructor(outRate) {
    this.resampler = new Resampler(24000, outRate);
    this.flush();
  }
  flush() {
    this.chunks = [];
    this.offset = 0;
    this.length = 0;
    this.resampler.reset();
  }
  add(int16) {
    const f = new Float32Array(int16.length);
    for (let i = 0; i < f.length; i++) f[i] = int16[i] / 32768;
    const out = [];
    this.resampler.push(f, (v) => out.push(v));
    if (!out.length) return;
    this.chunks.push(Float32Array.from(out));
    this.length += out.length;
  }
  // Fills `out`; returns the number of real samples, the rest is silence.
  read(out) {
    let n = 0;
    while (n < out.length && this.chunks.length) {
      const c = this.chunks[0];
      const k = Math.min(out.length - n, c.length - this.offset);
      out.set(c.subarray(this.offset, this.offset + k), n);
      n += k;
      this.offset += k;
      if (this.offset === c.length) {
        this.chunks.shift();
        this.offset = 0;
      }
    }
    out.fill(0, n);
    this.length -= n;
    return n;
  }
}

if (typeof AudioWorkletProcessor !== 'undefined') {
  registerProcessor('vaakku-capture', class extends AudioWorkletProcessor {
    constructor() {
      super();
      this.framer = new Framer(1600, (f) => this.port.postMessage(f.buffer, [f.buffer]));
      this.resampler = new Resampler(sampleRate, 16000);
      this.silence = new Float32Array(128);
      this.open = true;
      this.port.onmessage = () => { this.open = false; };
    }
    process(inputs) {
      const ch = inputs[0] && inputs[0][0];
      if (this.open) this.resampler.push(ch || this.silence, (v) => this.framer.add(v));
      return this.open;
    }
  });

  registerProcessor('vaakku-playback', class extends AudioWorkletProcessor {
    constructor() {
      super();
      this.queue = new PlayQueue(sampleRate);
      this.open = true;
      this.port.onmessage = (e) => {
        if (e.data === 'flush') this.queue.flush();
        else if (e.data === 'stop') this.open = false;
        else this.queue.add(new Int16Array(e.data));
      };
    }
    process(inputs, outputs) {
      this.queue.read(outputs[0][0]);
      return this.open;
    }
  });
}

if (typeof module !== 'undefined') module.exports = { Resampler, Framer, PlayQueue };
