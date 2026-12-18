// BandBox — audio engine: sample loading, mixer, live scheduler, offline WAV render, MIDI export
(function (root) {
  const BB = (root.BB = root.BB || {});

  const PAN = { drums: 0, bass: 0, piano: -0.22, guitar: 0.28, strings: -0.12, solo: 0.08, count: 0, metro: 0 };
  const SEND = { drums: 0.1, bass: 0.03, piano: 0.18, guitar: 0.16, strings: 0.32, solo: 0.24, count: 0, metro: 0 };
  const BASE = { drums: 0.7, bass: 3, piano: 5.5, guitar: 4, strings: 4.5, solo: 4.2, count: 0.8, metro: 0.8 };
  const NAME_RE = /"([A-G]b?)(-?\d)":\s*"data:audio\/(?:mp3|mpeg);base64,([^"]+)"/g;
  const FL = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];

  function b64ToBuf(b64) {
    const bin = atob(b64);
    const u = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i);
    return u.buffer;
  }

  function makeIR(ctx, secs = 2.2, decay = 3.2) {
    const len = Math.floor(ctx.sampleRate * secs);
    const buf = ctx.createBuffer(2, len, ctx.sampleRate);
    let seed = 12345;
    const rnd = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff * 2 - 1; };
    for (let ch = 0; ch < 2; ch++) {
      const d = buf.getChannelData(ch);
      let lp = 0;
      for (let i = 0; i < len; i++) {
        const t = i / len;
        lp = lp * 0.6 + rnd() * 0.4; // soften the highs a bit
        d[i] = lp * Math.pow(1 - t, decay) * (i < ctx.sampleRate * 0.008 ? i / (ctx.sampleRate * 0.008) : 1);
      }
    }
    return buf;
  }

  function buildGraph(ctx) {
    const comp = ctx.createDynamicsCompressor();
    comp.threshold.value = -16; comp.ratio.value = 3; comp.attack.value = 0.006; comp.release.value = 0.25; comp.knee.value = 8;
    const master = ctx.createGain();
    master.gain.value = 0.9;
    master.connect(comp); comp.connect(ctx.destination);
    const reverb = ctx.createConvolver();
    reverb.buffer = makeIR(ctx);
    const rg = ctx.createGain(); rg.gain.value = 0.32;
    reverb.connect(rg); rg.connect(master);
    const tracks = {};
    for (const tr of [...BB.TRACKS, 'count', 'metro']) {
      const g = ctx.createGain();
      const p = ctx.createStereoPanner(); p.pan.value = PAN[tr];
      const s = ctx.createGain(); s.gain.value = SEND[tr];
      g.connect(p); p.connect(master); p.connect(s); s.connect(reverb);
      tracks[tr] = g;
    }
    return { master, tracks, comp };
  }

  class Engine {
    constructor() {
      this.ctx = new (root.AudioContext || root.webkitAudioContext)({ latencyHint: 'interactive' });
      this.graph = buildGraph(this.ctx);
      this.inst = {}; // name -> Map(midi -> AudioBuffer)
      this.instPromise = {};
      this.drums = {}; // kit -> {name: buffer}
      this.drumPromise = {};
      this.active = new Set();
      this.playing = false;
      this.song = null;
      this.timer = null;
    }

    async fetchBuf(url) {
      const r = await fetch(url);
      if (!r.ok) throw new Error('Missing ' + url);
      return r.arrayBuffer();
    }

    loadInstrument(name, onProgress) {
      if (this.instPromise[name]) return this.instPromise[name];
      this.instPromise[name] = (async () => {
        const r = await fetch('sf/' + name + '-mp3.js');
        const text = await r.text();
        const list = [];
        let m;
        NAME_RE.lastIndex = 0;
        while ((m = NAME_RE.exec(text))) list.push([FL.indexOf(m[1]) + (parseInt(m[2], 10) + 1) * 12, m[3]]);
        const map = new Map();
        let done = 0;
        await Promise.all(list.map(async ([midi, b64]) => {
          try { map.set(midi, await this.ctx.decodeAudioData(b64ToBuf(b64))); } catch (e) { /* skip bad sample */ }
          done++;
          if (onProgress && done % 8 === 0) onProgress(done / list.length);
        }));
        this.inst[name] = map;
        return map;
      })();
      return this.instPromise[name];
    }

    loadKit(kit) {
      if (this.drumPromise[kit]) return this.drumPromise[kit];
      this.drumPromise[kit] = (async () => {
        const out = {};
        await Promise.all(Object.entries(BB.DRUMS).map(async ([n, d]) => {
          const f = kit === 'acoustic' && d.ac ? d.ac : d.f;
          try { out[n] = await this.ctx.decodeAudioData(await this.fetchBuf('drums/' + f)); } catch (e) { console.warn(e); }
        }));
        this.drums[kit] = out;
        return out;
      })();
      return this.drumPromise[kit];
    }

    async loadSong(song, onProgress) {
      const names = new Set();
      for (const tr of ['bass', 'piano', 'guitar', 'strings', 'solo']) names.add(song.tracks[tr].inst);
      const kit = song.tracks.drums.inst;
      const todo = [...names].filter((n) => !this.inst[n]);
      let k = 0;
      const total = todo.length + (this.drums[kit] ? 0 : 1);
      const step = () => { k++; if (onProgress) onProgress(total ? k / total : 1); };
      await Promise.all([
        ...[...names].map((n) => this.loadInstrument(n).then(() => { if (todo.includes(n)) step(); })),
        this.loadKit(kit).then(step),
      ]);
    }

    // ---- mixer ----
    trackGain(song, tr) {
      const t = song.tracks[tr];
      if (!t) return 0;
      const anySolo = BB.TRACKS.some((x) => song.tracks[x].solo);
      if (anySolo && !t.solo) return 0;
      if (!t.on) return 0;
      return t.vol;
    }
    applyMix(song, graph = this.graph, ctx = this.ctx, instant = false) {
      for (const tr of BB.TRACKS) {
        const g = graph.tracks[tr].gain;
        const v = this.trackGain(song, tr);
        if (instant) g.value = v; else g.setTargetAtTime(v, ctx.currentTime, 0.02);
      }
      graph.tracks.count.gain.value = 0.9;
      const mv = song.metronome ? 0.8 : 0;
      if (instant) graph.tracks.metro.gain.value = mv; else graph.tracks.metro.gain.setTargetAtTime(mv, ctx.currentTime, 0.02);
      graph.master.gain.value = song.masterVol == null ? 0.9 : song.masterVol;
    }

    // ---- note playback ----
    playEvent(ctx, graph, song, e, when, secPerBeat, track = true) {
      const dest = graph.tracks[e.tr];
      if (!dest) return;
      if (e.tr === 'drums' || e.tr === 'count' || e.tr === 'metro') {
        const kit = this.drums[song.tracks.drums.inst] || this.drums.lm2;
        if (!kit) return;
        const buf = kit[e.n];
        if (!buf) return;
        const src = ctx.createBufferSource();
        src.buffer = buf;
        const g = ctx.createGain();
        g.gain.value = Math.pow(e.v, 1.5) * (BB.DRUM_TRIM[e.n] || 0.6) * 0.9 * BASE[e.tr];
        src.connect(g); g.connect(dest);
        src.start(Math.max(when, ctx.currentTime));
        if (track) this.track(src);
        return;
      }
      const instName = song.tracks[e.tr].inst;
      const map = this.inst[instName];
      if (!map) return;
      const info = BB.INSTRUMENTS[instName] || {};
      let n = e.n, buf = map.get(n), rate = 1;
      if (!buf) {
        for (let d = 1; d < 13 && !buf; d++) {
          if (map.get(n - d)) { buf = map.get(n - d); rate = Math.pow(2, d / 12); }
          else if (map.get(n + d)) { buf = map.get(n + d); rate = Math.pow(2, -d / 12); }
        }
        if (!buf) return;
      }
      const src = ctx.createBufferSource();
      src.buffer = buf;
      src.playbackRate.value = rate;
      const g = ctx.createGain();
      const peak = Math.pow(e.v, 1.4) * (info.trim || 1) * 0.55 * (BASE[e.tr] || 1);
      const att = info.att || 0.004, rel = info.rel || 0.2;
      const t0 = Math.max(when, ctx.currentTime);
      const dur = Math.max(0.03, e.d * secPerBeat);
      const tEnd = Math.min(t0 + dur, t0 + buf.duration / rate);
      g.gain.setValueAtTime(0, t0);
      g.gain.linearRampToValueAtTime(peak, t0 + att);
      g.gain.setValueAtTime(peak, Math.max(t0 + att, tEnd));
      g.gain.setTargetAtTime(0, Math.max(t0 + att, tEnd), rel / 3);
      src.connect(g); g.connect(dest);
      src.start(t0);
      src.stop(Math.max(t0 + att, tEnd) + rel * 1.5 + 0.05);
      if (track) this.track(src);
    }

    track(src) {
      this.active.add(src);
      src.onended = () => this.active.delete(src);
    }

    // ---- live transport ----
    start(arr, song, { startBeat = 0, loop = false, onEnd } = {}) {
      this.stop();
      this.ctx.resume();
      this.arr = arr; this.song = song; this.loop = loop; this.onEnd = onEnd;
      this.applyMix(song);
      this.tempo = song.tempo;
      this.anchorTime = this.ctx.currentTime + 0.12;
      this.anchorBeat = startBeat;
      this.offset = 0;
      const ev = arr.events;
      this.idx = ev.findIndex((e) => e.t >= startBeat - 1e-6);
      if (this.idx < 0) this.idx = ev.length;
      this.bodyIdx = ev.findIndex((e) => e.t >= arr.bodyStartBeat - 1e-6);
      this.bodyLen = arr.totalBeats - arr.bodyStartBeat;
      this.playing = true;
      this.timer = setInterval(() => this.tick(), 25);
      this.tick();
    }

    timeOf(beat) { return this.anchorTime + (beat - this.anchorBeat) * 60 / this.tempo; }

    tick() {
      if (!this.playing) return;
      const ctx = this.ctx, ev = this.arr.events, spb = 60 / this.tempo;
      const ahead = ctx.currentTime + 0.3;
      let guard = 0;
      while (guard++ < 5000) {
        if (this.idx >= ev.length) {
          if (this.loop && this.bodyIdx >= 0 && this.bodyLen > 0) {
            this.idx = this.bodyIdx;
            this.offset += this.bodyLen;
            continue;
          }
          if (ctx.currentTime > this.timeOf(this.arr.totalBeats + this.offset) + 1.5) {
            this.stop();
            if (this.onEnd) this.onEnd();
          }
          break;
        }
        const e = ev[this.idx];
        if (this.loop && this.offset > 0 && e.tr === 'count') { this.idx++; continue; }
        const when = this.timeOf(e.t + this.offset) + e.dt;
        if (when > ahead) break;
        if (when >= ctx.currentTime - 0.03) this.playEvent(ctx, this.graph, this.song, e, when, spb);
        this.idx++;
      }
    }

    currentBeat() {
      if (!this.playing) return -1;
      let b = this.anchorBeat + (this.ctx.currentTime - this.anchorTime) * this.tempo / 60;
      if (b < this.anchorBeat && this.ctx.currentTime < this.anchorTime) return this.anchorBeat;
      if (this.loop && this.bodyLen > 0) {
        while (b >= this.arr.totalBeats) b -= this.bodyLen;
      }
      return b;
    }

    setTempo(t) {
      if (!this.playing) { this.tempo = t; return; }
      const b = this.anchorBeat + (this.ctx.currentTime - this.anchorTime) * this.tempo / 60;
      this.anchorBeat = b; this.anchorTime = this.ctx.currentTime; this.tempo = t;
    }

    stop() {
      if (this.timer) clearInterval(this.timer);
      this.timer = null;
      const wasPlaying = this.playing;
      this.playing = false;
      for (const s of this.active) { try { s.stop(); } catch (e) { /* already stopped */ } }
      this.active.clear();
      return wasPlaying;
    }

    // Quick preview of a single chord (when typing in the grid)
    previewChord(c, song) {
      if (!c || c.nc) return;
      this.ctx.resume();
      const inst = song.tracks.piano.inst;
      if (!this.inst[inst]) { this.loadInstrument(inst); return; }
      const v = BB.theory.voice(c, 'close', null, 55, 72);
      let r = 36; while (r % 12 !== c.bass) r++;
      const now = this.ctx.currentTime + 0.02;
      const g = this.graph.tracks.piano;
      const prev = g.gain.value; void prev;
      [r, ...v].forEach((n, i) => this.playEvent(this.ctx, this.graph, { tracks: { piano: { inst } } }, { tr: 'piano', n, v: 0.5, d: 1.2 }, now + i * 0.012, 1, true));
    }

    // ---- offline render ----
    async renderWav(arr, song, onProgress) {
      const sr = 44100;
      const spb = 60 / song.tempo;
      const startBeat = arr.bodyStartBeat;
      const secs = (arr.totalBeats - startBeat) * spb + 3.5;
      const off = new OfflineAudioContext(2, Math.ceil(secs * sr), sr);
      const g = buildGraph(off);
      this.applyMix({ ...song, metronome: false }, g, off, true);
      if (onProgress) onProgress(0.1);
      for (const e of arr.events) {
        if (e.tr === 'count' || e.tr === 'metro' || e.t < startBeat) continue;
        this.playEvent(off, g, song, e, (e.t - startBeat) * spb + e.dt + 0.05, spb, false);
      }
      if (onProgress) onProgress(0.3);
      const buf = await off.startRendering();
      if (onProgress) onProgress(0.9);
      return encodeWav(buf);
    }
  }

  function encodeWav(buf) {
    const ch = buf.numberOfChannels, len = buf.length, sr = buf.sampleRate;
    const data = [];
    let peak = 0;
    for (let c = 0; c < ch; c++) {
      const d = buf.getChannelData(c);
      data.push(d);
      for (let i = 0; i < len; i++) { const a = Math.abs(d[i]); if (a > peak) peak = a; }
    }
    const norm = peak > 0 ? Math.min(4, 0.89 / peak) : 1;
    const out = new DataView(new ArrayBuffer(44 + len * ch * 2));
    const ws = (o, s) => { for (let i = 0; i < s.length; i++) out.setUint8(o + i, s.charCodeAt(i)); };
    ws(0, 'RIFF'); out.setUint32(4, 36 + len * ch * 2, true); ws(8, 'WAVE'); ws(12, 'fmt ');
    out.setUint32(16, 16, true); out.setUint16(20, 1, true); out.setUint16(22, ch, true);
    out.setUint32(24, sr, true); out.setUint32(28, sr * ch * 2, true); out.setUint16(32, ch * 2, true);
    out.setUint16(34, 16, true); ws(36, 'data'); out.setUint32(40, len * ch * 2, true);
    let o = 44;
    for (let i = 0; i < len; i++) for (let c = 0; c < ch; c++) {
      const s = Math.max(-1, Math.min(1, data[c][i] * norm));
      out.setInt16(o, s < 0 ? s * 0x8000 : s * 0x7fff, true); o += 2;
    }
    return new Uint8Array(out.buffer);
  }

  // ---- MIDI export (Standard MIDI File, type 1) ----
  function exportMidi(arr, song) {
    const PPQ = 480;
    const startBeat = arr.bodyStartBeat;
    const vlq = (n) => { const b = [n & 0x7f]; while ((n >>= 7)) b.unshift((n & 0x7f) | 0x80); return b; };
    const str = (s) => [...s].map((c) => c.charCodeAt(0) & 0x7f);
    const trackChunk = (evs) => {
      evs.sort((a, b) => a.tick - b.tick || a.order - b.order);
      const bytes = [];
      let last = 0;
      for (const e of evs) { bytes.push(...vlq(Math.max(0, e.tick - last)), ...e.data); last = e.tick; }
      bytes.push(0, 0xff, 0x2f, 0);
      return [...str('MTrk'), (bytes.length >>> 24) & 255, (bytes.length >>> 16) & 255, (bytes.length >>> 8) & 255, bytes.length & 255, ...bytes];
    };
    const meta = (tick, type, data) => ({ tick, order: 0, data: [0xff, type, ...vlq(data.length), ...data] });
    const tempo = Math.round(60000000 / song.tempo);
    const tracks = [];
    const t0 = [
      meta(0, 0x03, str(song.title || 'BandBox Song')),
      meta(0, 0x51, [(tempo >> 16) & 255, (tempo >> 8) & 255, tempo & 255]),
      meta(0, 0x58, [arr.meter, 2, 24, 8]),
    ];
    tracks.push(trackChunk(t0));
    const CH = { piano: 0, bass: 1, guitar: 2, strings: 3, solo: 4, drums: 9 };
    const eng = { trackGain: Engine.prototype.trackGain };
    for (const tr of BB.TRACKS) {
      if (!eng.trackGain(song, tr)) continue;
      const ch = CH[tr];
      const evs = [meta(0, 0x03, str(BB.TRACK_LABELS[tr]))];
      if (tr !== 'drums') {
        const info = BB.INSTRUMENTS[song.tracks[tr].inst];
        evs.push({ tick: 0, order: 1, data: [0xc0 | ch, info ? info.gm : 0] });
      }
      evs.push({ tick: 0, order: 1, data: [0xb0 | ch, 7, Math.round(song.tracks[tr].vol * 110)] });
      for (const e of arr.events) {
        if (e.tr !== tr || e.t < startBeat) continue;
        const note = tr === 'drums' ? (BB.DRUMS[e.n] || {}).gm : e.n;
        if (!note) continue;
        const on = Math.round((e.t - startBeat + (e.dt * song.tempo) / 60) * PPQ);
        const offT = on + Math.max(10, Math.round(e.d * PPQ));
        const vel = Math.max(1, Math.min(127, Math.round(e.v * 120)));
        evs.push({ tick: Math.max(0, on), order: 3, data: [0x90 | ch, note, vel] });
        evs.push({ tick: offT, order: 2, data: [0x80 | ch, note, 0] });
      }
      tracks.push(trackChunk(evs));
    }
    const header = [...str('MThd'), 0, 0, 0, 6, 0, 1, 0, tracks.length, (PPQ >> 8) & 255, PPQ & 255];
    return new Uint8Array([...header, ...tracks.flat()]);
  }

  BB.Engine = Engine;
  BB.exportMidi = exportMidi;
  BB.encodeWav = encodeWav;
  if (typeof module !== 'undefined') module.exports = BB;
})(typeof window !== 'undefined' ? window : globalThis);
