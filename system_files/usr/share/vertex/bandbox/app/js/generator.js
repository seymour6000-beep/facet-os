// BandBox — arrangement + part generators
(function (root) {
  const BB = (root.BB = root.BB || {});
  const T = BB.theory;

  const VEL = { X: 1, x: 0.8, o: 0.5, g: 0.28 };

  function steps(str) {
    const out = [];
    for (let i = 0; i < str.length; i++) {
      const ch = str[i];
      if (ch === '-') {
        const l = out[out.length - 1];
        if (l && l.s + l.len === i) l.len++;
        continue;
      }
      if (ch === '.') continue;
      out.push({ s: i, len: 1, ch });
    }
    return out;
  }

  function slotBeats(n, meter) {
    if (n <= 1) return [meter];
    if (meter === 3) return n === 2 ? [2, 1] : [1, 1, 1];
    if (n === 2) return [2, 2];
    if (n === 3) return [2, 1, 1];
    return [1, 1, 1, 1];
  }

  function parseChart(barsText, meter) {
    const bars = [];
    let last = null, errors = 0;
    for (const raw of barsText) {
      const toks = (raw || '').trim().split(/\s+/).filter(Boolean).slice(0, meter);
      const bar = { raw, chords: [], bad: [] };
      if (!toks.length) {
        if (last) bar.chords.push({ beat: 0, dur: meter, c: last });
        bars.push(bar);
        continue;
      }
      const sb = slotBeats(toks.length, meter);
      let beat = 0;
      toks.forEach((tk, i) => {
        let c;
        if (['/', '%', '.', '-'].includes(tk)) c = last;
        else {
          c = T.parseChord(tk);
          if (!c) { bar.bad.push(i); errors++; c = last; }
        }
        if (c) {
          const prev = bar.chords[bar.chords.length - 1];
          if (prev && prev.c === c) prev.dur += sb[i];
          else bar.chords.push({ beat, dur: sb[i], c });
          last = c;
        }
        beat += sb[i];
      });
      if (bar.chords.length && bar.chords[0].beat > 0) {
        bar.chords[0].dur += bar.chords[0].beat;
        bar.chords[0].beat = 0;
      }
      bars.push(bar);
    }
    return { bars, errors };
  }

  function guessKey(chart) {
    for (let i = chart.bars.length - 1; i >= 0; i--) {
      const ch = chart.bars[i].chords;
      if (ch.length) {
        const c = ch[ch.length - 1].c;
        if (c && !c.nc) return { pc: c.root, minor: ['min', 'm7', 'm6', 'mmaj7'].includes(c.type) };
      }
    }
    return { pc: 0, minor: false };
  }

  function parseKey(k) {
    if (!k || k === 'auto') return null;
    const n = T.parseNote(k);
    if (!n) return null;
    return { pc: n.pc, minor: /m$/.test(k) };
  }

  function swingMap(t, s) {
    if (s === 0.5) return t;
    const b = Math.floor(t + 1e-9);
    const f = t - b;
    return b + (f <= 0.5 ? f * (s / 0.5) : s + (f - 0.5) * ((1 - s) / 0.5));
  }

  function chordAtBeat(bar, beat) {
    for (let k = bar.chords.length - 1; k >= 0; k--) if (beat >= bar.chords[k].beat - 1e-9) return bar.chords[k];
    return bar.chords[0];
  }
  function nextChordAfter(bar, seg) {
    const k = bar.chords.indexOf(seg);
    return k < bar.chords.length - 1 ? bar.chords[k + 1].c : bar.next;
  }
  function same(a, b) { return a && b && !a.nc && !b.nc && a.root === b.root && a.q === b.q && a.bass === b.bass; }
  const lerp = (r, rng) => r[0] + (r[1] - r[0]) * rng();
  const clampOct = (n, lo, hi) => { while (n < lo) n += 12; while (n > hi) n -= 12; return n; };

  // ---------------- DRUMS ----------------
  function genDrums(bar, X, rng, st, push) {
    const { style, meter } = X;
    const D = style.drums, grid = style.grid, spb = grid * meter;
    if (bar.kind === 'count') return;
    if (bar.kind === 'end') {
      push(bar.start, 0.5, 'crash', 0.85);
      push(bar.start, 0.5, 'kick', 0.85);
      if (!D.soft && D.fill !== 'soft') push(bar.start, 0.5, 'snare', 0.5);
      return;
    }
    const pat = D.alt && bar.idx % 2 === 1 ? D.alt : D.main;
    let evs = [];
    for (const [name, str] of Object.entries(pat)) {
      for (let i = 0; i < str.length && i < spb; i++) {
        const v = VEL[str[i]];
        if (v) evs.push({ n: name, s: i, v });
      }
    }
    if (D.comp) {
      for (let b = 0; b < meter; b++) {
        const off = b * grid + grid / 2;
        if (rng() < 0.14) evs.push({ n: 'snare', s: off, v: rng() < 0.5 ? 0.22 : 0.38 });
        if (rng() < 0.05) evs.push({ n: 'snare', s: b * grid, v: 0.3 });
      }
      if (rng() < 0.06) evs.push({ n: 'kick', s: (meter - 1) * grid + grid / 2, v: 0.5 });
    }
    const big = bar.isChorusEnd || bar.isIntroEnd;
    const small = !big && bar.kind === 'song' && (bar.songBar % 8 === 7 || (bar.songBar % 4 === 3 && rng() < 0.3));
    if (big || small) {
      let beats = big && rng() < 0.5 ? 2 : 1;
      if (D.fill === 'soft') beats = 1;
      evs = fill(evs, D.fill, beats, grid, meter, rng, !!pat.rim);
    }
    const crashP = D.crash || 0;
    if ((bar.isChorusStart && rng() < crashP) || (bar.afterIntro && crashP > 0) ||
        (D.crashEvery && bar.kind === 'song' && bar.songBar % D.crashEvery === 0 && !bar.isChorusStart)) {
      evs.push({ n: 'crash', s: 0, v: 0.8 });
      if (!evs.some((e) => e.n === 'kick' && e.s === 0)) evs.push({ n: 'kick', s: 0, v: 0.8 });
    }
    const softMul = D.soft ? 0.85 : 1;
    for (const e of evs) {
      const v = Math.max(0.05, Math.min(1, e.v * softMul * (0.92 + rng() * 0.16)));
      push(bar.start + e.s / grid, 0.25, e.n, v, { trip: !!e.trip });
    }
  }

  function fill(evs, kind, beats, grid, meter, rng, hasRim) {
    const spb = grid * meter, start = spb - beats * grid;
    const out = evs.filter((e) => e.s < start || e.n === 'kick' || e.n === 'hhp');
    if (kind === 'soft') {
      const n = hasRim ? 'rim' : 'snare';
      const spots = [start + grid / 2, start + grid * 0.75, start + grid - 1].filter((s) => s < spb);
      spots.forEach((s, i) => { if (rng() < 0.75) out.push({ n, s, v: 0.3 + i * 0.07 }); });
      return out;
    }
    if (kind === 'jazz') {
      const per = 3, step = grid / per, count = beats * per;
      for (let k = 0; k < count; k++) {
        if (rng() < 0.22) continue;
        const p = k / count;
        const n = k === count - 1 && rng() < 0.6 ? 'tomL' : (p > 0.6 && rng() < 0.3 ? 'tomH' : 'snare');
        out.push({ n, s: start + k * step, v: (k % 3 === 2 ? 0.7 : 0.42) + p * 0.2, trip: grid !== 3 });
      }
      out.push({ n: 'kick', s: spb - step, v: 0.55, trip: grid !== 3 });
      return out;
    }
    if (kind === 'latin') {
      const per = grid === 3 ? 3 : 4, count = beats * per;
      for (let k = 0; k < count; k++) {
        const n = ['tomH', 'tomH', 'tomM', 'tomM'][k % 4];
        out.push({ n, s: start + k * (grid / per), v: 0.55 + (k / count) * 0.4 });
      }
      return out;
    }
    // rock
    const per = grid === 3 ? 3 : (rng() < 0.5 ? 4 : 2), count = beats * per;
    const simple = beats === 1 && rng() < 0.4;
    for (let k = 0; k < count; k++) {
      const p = k / count;
      const n = simple ? 'snare' : p < 0.25 ? 'snare' : p < 0.5 ? 'tomH' : p < 0.75 ? 'tomM' : 'tomL';
      out.push({ n, s: start + k * (grid / per), v: 0.6 + p * 0.38 });
    }
    return out;
  }

  // ---------------- BASS ----------------
  function nearRange(pc, around) {
    let x = T.nearestPc(pc, around);
    if (x < 31) x += 12;
    if (x > 50) x -= 12;
    return x;
  }

  function genBass(bar, X, rng, st, push) {
    const def = X.style.bass, meter = X.meter, grid = X.style.grid;
    if (bar.kind === 'count' || !bar.chords.length) return;
    if (st.last == null) st.last = 38;
    if (bar.kind === 'end') {
      const c = bar.chords[0].c;
      const n = nearRange(c.bass, st.last);
      push(bar.start, meter * 0.9, n, 0.8);
      return;
    }
    if (def.gen === 'walk') return walk(bar, X, rng, st, push);
    if (def.gen === 'two') return twoFeel(bar, X, rng, st, push);

    // pattern bass
    let pat;
    if (def.run) {
      const f = bar.chords[0].c;
      st.run = same(st.prevFirst, f) && bar.chords.length === 1 ? (st.run || 0) + 1 : 0;
      st.prevFirst = f;
      pat = st.run % 2 ? def.alt : def.main;
    } else pat = bar.idx % 2 ? def.alt : def.main;
    const spb = grid * meter;
    const hits = steps(pat.slice(0, spb));
    for (const seg of bar.chords.slice(1)) {
      const ss = seg.beat * grid;
      if (!hits.some((h) => h.s === ss)) {
        for (const h of hits) if (h.s < ss && h.s + h.len > ss) h.len = ss - h.s;
        const nxt = hits.filter((h) => h.s > ss).map((h) => h.s)[0];
        hits.push({ s: ss, len: Math.max(1, Math.min((nxt == null ? spb : nxt) - ss, seg.dur * grid)), ch: 'R' });
      }
    }
    hits.sort((a, b) => a.s - b.s);
    for (const h of hits) {
      const seg = chordAtBeat(bar, h.s / grid);
      const c = seg.c;
      if (!c || c.nc) continue;
      let sym = h.ch;
      if (h.s === seg.beat * grid && seg.beat > 0 && !'RN8r'.includes(sym)) sym = 'R';
      const nx = nextChordAfter(bar, seg) || c;
      const r = nearRange(c.bass, st.last);
      let n, v = 0.74 + rng() * 0.1, dur = (h.len / grid) * 0.92;
      switch (sym) {
        case 'R': n = r; break;
        case 'r': n = r; v = 0.35; dur = 0.12; break;
        case '3': n = r + T.third(c); break;
        case '5': n = r + T.fifth(c); break;
        case '6': n = r + 9; break;
        case '7': n = r + T.seventh(c, 10); break;
        case 'b': n = r + 10; break;
        case '8': n = r + 12; break;
        case '2': n = r + 2; break;
        case 'N': n = nearRange(nx.bass, st.last); break;
        case 'A': { const tg = nearRange(nx.bass, r); n = tg + (rng() < 0.6 ? -1 : 1); break; }
        default: n = r;
      }
      n = clampOct(n, 28, 57);
      push(bar.start + h.s / grid, dur, n, v);
      if (sym === 'R' || sym === 'N') st.last = n;
    }
  }

  function walk(bar, X, rng, st, push) {
    for (const seg of bar.chords) {
      const c = seg.c;
      if (!c || c.nc) continue;
      const nx = nextChordAfter(bar, seg) || c;
      const sc = T.scaleFor(c, 'jazz');
      const ct = T.chordPcs(c);
      let cur = st.last;
      for (let k = 0; k < seg.dur; k++) {
        const t = bar.start + seg.beat + k;
        const last = k === seg.dur - 1;
        let n;
        if (k === 0) {
          if (same(st.lastChord, c) && rng() < 0.45) {
            const opts = [T.third(c), T.fifth(c)].map((i) => (c.root + i) % 12);
            n = nearRange(opts[rng() < 0.5 ? 0 : 1], cur);
          } else n = nearRange(c.bass, cur);
        } else if (last && seg.dur >= 2) {
          const tg = nearRange(nx.bass, cur);
          const r = rng();
          if (r < 0.45) n = tg - 1;
          else if (r < 0.68) n = tg + 1;
          else if (r < 0.88) n = T.nearestPc((nx.root + 7) % 12, tg);
          else n = tg + (cur < tg ? -2 : 2);
          if (n === cur) n = tg + (rng() < 0.5 ? -1 : 1);
        } else {
          let dir = st.dir || 1;
          if (cur > 49) dir = -1;
          else if (cur < 34) dir = 1;
          else if (rng() < 0.3) dir = -dir;
          st.dir = dir;
          const pool = k === 2 ? ct : sc;
          let best = cur + dir * 2, bs = 1e9;
          for (let x = cur - 5; x <= cur + 5; x++) {
            if (x === cur || !pool.includes(((x % 12) + 12) % 12)) continue;
            const s = Math.abs(x - (cur + dir * 2)) + rng() * 1.5;
            if (s < bs) { bs = s; best = x; }
          }
          n = best;
        }
        n = clampOct(n, 28, 55);
        if (k > 0 && rng() < 0.06) push(t - 1 / 3, 0.15, n, 0.3, { trip: true });
        push(t, 0.9, n, (k === 0 ? 0.78 : 0.7) + rng() * 0.08);
        cur = n;
      }
      st.last = cur;
      st.lastChord = c;
    }
  }

  function twoFeel(bar, X, rng, st, push) {
    for (const seg of bar.chords) {
      const c = seg.c;
      if (!c || c.nc) continue;
      const nx = nextChordAfter(bar, seg) || c;
      const r = nearRange(c.bass, st.last);
      if (seg.dur >= 3) {
        const half = 2;
        push(bar.start + seg.beat, half * 0.92, r, 0.74);
        let n2;
        if (!same(nx, c) && rng() < 0.6) { const tg = nearRange(nx.bass, r); n2 = tg + (rng() < 0.6 ? -1 : 1); }
        else n2 = r + T.fifth(c);
        push(bar.start + seg.beat + half, (seg.dur - half) * 0.92, clampOct(n2, 28, 55), 0.68);
      } else push(bar.start + seg.beat, seg.dur * 0.92, r, 0.74);
      st.last = r;
    }
  }

  // ---------------- COMPING (piano / guitar) ----------------
  function emitChord(push, t, dur, notes, vel, strumMs, rng, up = true) {
    const order = up ? notes : notes.slice().reverse();
    order.forEach((n, i) => push(t, dur, n, vel * (0.92 + rng() * 0.12), { dt: (i * strumMs) / 1000 }));
  }

  function lhNotes(c, mode) {
    let r = 36; while (r % 12 !== c.bass) r++;
    if (r > 45) r -= 12;
    if (mode === 'octave') return [r, r + 12];
    return [r];
  }

  function genComp(bar, X, rng, st, push, def) {
    const grid = X.style.grid, spb = grid * X.meter;
    if (bar.kind === 'count' || !bar.chords.length) return;
    if (bar.kind === 'end') {
      const c = bar.chords[0].c;
      const v = T.voice(c, def.voicing === 'shell' ? 'close' : def.voicing, st.prev, def.lo, def.hi);
      emitChord(push, bar.start, X.meter * 0.95, v, 0.5, def.strum || 12, rng);
      if (def.lh) lhNotes(c, def.lh).forEach((n) => push(bar.start, X.meter * 0.95, n, 0.45));
      return;
    }
    const pool = def.pool;
    const pat = def.pick === 'alternate' ? pool[bar.idx % pool.length] : pool[Math.floor(rng() * pool.length)];
    const hits = steps(pat.slice(0, spb));
    for (const seg of bar.chords) {
      const s0 = seg.beat * grid, s1 = (seg.beat + seg.dur) * grid;
      const covered = hits.some((h) => (h.s >= s0 && h.s < s1) || (def.antic && h.s >= s0 - grid / 2 && h.s < s0));
      if (!covered) hits.push({ s: s0, len: Math.min(s1 - s0, grid * 2), ch: 'x' });
    }
    hits.sort((a, b) => a.s - b.s);
    let lastS = -1;
    for (const h of hits) {
      if (h.s === lastS) continue;
      lastS = h.s;
      const seg = chordAtBeat(bar, h.s / grid);
      let c = seg.c, len = h.len;
      const segEnd = (seg.beat + seg.dur) * grid;
      let antic = false;
      if (def.antic && h.s % grid !== 0 && segEnd - h.s <= grid / 2 && segEnd > h.s) {
        const nc = nextChordAfter(bar, seg);
        if (nc) { c = nc; antic = true; }
      }
      if (!antic && h.s + len > segEnd) len = segEnd - h.s;
      if (!c || c.nc) continue;
      const v = T.voice(c, def.voicing, st.prev, def.lo, def.hi);
      st.prev = v;
      const dur = Math.max(0.12, (len / grid) * (def.legato || 0.8));
      const vel = lerp(def.vel, rng);
      emitChord(push, bar.start + h.s / grid, dur, v, vel, def.strum || 0, rng);
      if (def.lh && h.s === seg.beat * grid) lhNotes(c, def.lh).forEach((n) => push(bar.start + h.s / grid, seg.dur * 0.95, n, vel * 0.9));
    }
  }

  function genArp(bar, X, rng, st, push, def) {
    if (bar.kind === 'count' || !bar.chords.length) return;
    const grid = X.style.grid;
    if (bar.kind === 'end') return genComp(bar, X, rng, st, push, { ...def, pool: ['x'], voicing: def.voicing, strum: 30 });
    const seq = [0, 1, 2, 3, 2, 1];
    for (const seg of bar.chords) {
      const c = seg.c;
      if (!c || c.nc) continue;
      const v = T.voice(c, def.voicing, st.prev, def.lo, def.hi);
      st.prev = v;
      const vel = lerp(def.vel, rng);
      if (def.lh) lhNotes(c, def.lh).forEach((n) => push(bar.start + seg.beat, seg.dur * 0.97, n, vel));
      const stepB = 0.5, count = Math.round(seg.dur / stepB);
      for (let k = 0; k < count; k++) {
        const n = v[seq[k % seq.length] % v.length];
        const t = seg.beat + k * stepB;
        const d = Math.min(1.5, seg.beat + seg.dur - t + 0.25);
        push(bar.start + t, d, n, vel * (k % 2 ? 0.82 : 1) * (0.92 + rng() * 0.12));
      }
    }
    void grid;
  }

  function genStrum(bar, X, rng, st, push, def) {
    const grid = X.style.grid, spb = grid * X.meter;
    if (bar.kind === 'count' || !bar.chords.length) return;
    const voiceFor = (c) => {
      if (def.voicing === 'top') {
        const v = T.voice(c, 'rootless', st.prev, def.lo, def.lo + 17);
        st.prev = v;
        return v.slice(-3);
      }
      return T.guitarVoice(c, def.lo, def.power);
    };
    if (bar.kind === 'end') {
      const c = bar.chords[0].c;
      emitChord(push, bar.start, X.meter * 0.95, voiceFor(c), 0.5, 14, rng);
      return;
    }
    const hits = steps(def.pattern.slice(0, spb));
    for (const h of hits) {
      const seg = chordAtBeat(bar, h.s / grid);
      const c = seg.c;
      if (!c || c.nc) continue;
      const v = voiceFor(c);
      const segEnd = (seg.beat + seg.dur) * grid;
      let len = Math.min(h.len, segEnd - h.s);
      let dur = Math.max(0.1, (len / grid) * 0.95);
      if (def.mute && h.s % (grid * 2) !== 0) dur = Math.min(dur, 0.3);
      const vel = lerp(def.vel, rng) * (h.s % grid === 0 ? 1 : 0.88);
      const t = bar.start + h.s / grid;
      switch (h.ch) {
        case 'D': emitChord(push, t, dur, v, vel, 11, rng, true); break;
        case 'U': emitChord(push, t, dur, v.slice(-4), vel * 0.8, 9, rng, false); break;
        case 'B': push(t, dur, v[0], vel); break;
        case 'b': push(t, dur, v[0] + 7 > 52 ? v[0] - 5 : v[0] + 7, vel); break;
        case 'm': emitChord(push, t, 0.07, v.slice(-3), vel * 0.38, 3, rng); break;
        case 'x': emitChord(push, t, 0.2, v, vel * 1.05, 4, rng); break;
        default: emitChord(push, t, dur, v, vel, 10, rng);
      }
    }
  }

  function genBoogie(bar, X, rng, st, push, def) {
    if (bar.kind === 'count' || !bar.chords.length) return;
    const grid = X.style.grid;
    const f = bar.chords[0].c;
    st.run = same(st.prevFirst, f) && bar.chords.length === 1 ? (st.run || 0) + 1 : 0;
    st.prevFirst = f;
    if (bar.kind === 'end') {
      let r = def.lo; while (r % 12 !== f.root) r++;
      emitChord(push, bar.start, X.meter * 0.9, [r, r + 7, r + 10, r + 16], 0.5, 15, rng);
      return;
    }
    for (let b = 0; b < X.meter; b++) {
      const c = chordAtBeat(bar, b).c;
      if (!c || c.nc) continue;
      let r = def.lo; while (r % 12 !== c.root) r++;
      let iv = b % 2 === 0 ? 7 : 9;
      if (st.run % 2 === 1 && b === 2 && ['dom', 'maj', 'power'].includes(c.type)) iv = 10;
      const swingOff = grid === 3 ? 2 / 3 : 0.5;
      emitChord(push, bar.start + b, 0.55, [r, r + iv], 0.46 + rng() * 0.06, 4, rng);
      emitChord(push, bar.start + b + swingOff, 0.28, [r, r + iv], 0.34 + rng() * 0.05, 4, rng);
    }
  }

  function genMontuno(bar, X, rng, st, push, def) {
    if (bar.kind === 'count' || !bar.chords.length) return;
    if (bar.kind === 'end') return genComp(bar, X, rng, st, push, { pool: ['x'], voicing: 'close', lo: def.lo, hi: def.hi, vel: def.vel });
    const grid = X.style.grid;
    const pat = bar.idx % 2 ? 'x.x.xx.x.x.xx.x.' : '.x.xx.x.x.xx.x.x';
    const hits = steps(pat.slice(0, grid * X.meter));
    let k = st.k || 0;
    for (const h of hits) {
      const seg = chordAtBeat(bar, h.s / grid);
      const c = seg.c;
      if (!c || c.nc) continue;
      const tones = [0, T.third(c), T.fifth(c), T.third(c)];
      const pc = (c.root + tones[k % tones.length]) % 12;
      let n = def.lo; while (n % 12 !== pc) n++;
      const notes = [n, n + 12];
      if (h.s % grid === 0) notes.splice(1, 0, n + (T.fifth(c) - tones[k % tones.length] + 12) % 12);
      emitChord(push, bar.start + h.s / grid, 0.22, [...new Set(notes)].sort((a, b) => a - b), lerp(def.vel, rng), 0, rng);
      k++;
    }
    st.k = k;
  }

  function genPad(bar, X, rng, st, push, def) {
    if (bar.kind === 'count' || !bar.chords.length) return;
    for (const seg of bar.chords) {
      const c = seg.c;
      if (!c || c.nc) continue;
      const v = T.voice(c, def.voicing, st.prev, def.lo, def.hi);
      st.prev = v;
      const vel = lerp(def.vel, rng);
      v.forEach((n) => push(bar.start + seg.beat, seg.dur * 0.98, n, vel));
    }
  }

  // ---------------- SOLOIST ----------------
  const CELLS = {
    Q: { b: 1, n: [[0, 1]] },
    H: { b: 2, n: [[0, 2]] },
    E: { b: 1, n: [[0, 0.5], [0.5, 0.5]] },
    OE: { b: 1, n: [[0.5, 0.5]] },
    DE: { b: 1, n: [[0, 0.75], [0.75, 0.25]] },
    T: { b: 1, n: [[0, 1 / 3], [1 / 3, 1 / 3], [2 / 3, 1 / 3]], trip: true },
    TL: { b: 1, n: [[0, 2 / 3], [2 / 3, 1 / 3]], trip: true },
    OT: { b: 1, n: [[2 / 3, 1 / 3]], trip: true },
    S: { b: 1, n: [[0, 0.25], [0.25, 0.25], [0.5, 0.25], [0.75, 0.25]] },
    ES: { b: 1, n: [[0, 0.5], [0.5, 0.25], [0.75, 0.25]] },
    DH: { b: 2, n: [[0, 1.5], [1.5, 0.5]] },
  };

  function pickCell(rng, i, flavor, shuffle, tempo, melody) {
    let w;
    if (melody) w = { Q: 4, H: 3, E: 2 + i * 2, DE: 1.5, DH: 1.5, OE: 1 };
    else if (flavor === 'jazz') w = { E: 5 + 5 * i, Q: 3 - 2 * i, OE: 2, T: tempo > 190 ? 0.3 : 1 + 2 * i, H: 1 - i };
    else if (flavor === 'blues') w = { E: 3, T: 1 + 2 * i, Q: 3, OE: 2, H: 1.2 - i, S: tempo < 100 ? i * 2 : 0 };
    else w = { Q: 4, E: 4 + 2 * i, DE: 2, H: 2 - i, OE: 2, S: tempo < 115 ? i * 3 : 0, ES: 1 + i };
    if (shuffle) {
      if (w.E) { w.TL = (w.TL || 0) + w.E; delete w.E; }
      if (w.OE) { w.OT = w.OE; delete w.OE; }
      delete w.S; delete w.ES; delete w.DE;
    }
    let sum = 0;
    for (const k in w) sum += Math.max(0, w[k]);
    let r = rng() * sum;
    for (const k in w) { r -= Math.max(0, w[k]); if (r <= 0) return CELLS[k]; }
    return CELLS.Q;
  }

  function scaleMove(p, sc, steps) {
    let n = p;
    const dir = Math.sign(steps);
    let left = Math.abs(steps);
    let guard = 0;
    while (left > 0 && guard++ < 24) {
      n += dir;
      if (sc.includes(((n % 12) + 12) % 12)) left--;
    }
    return n;
  }

  function nearestTone(p, pcs, dir, rng) {
    let best = p, bs = 1e9;
    for (let x = p - 6; x <= p + 6; x++) {
      if (!pcs.includes(((x % 12) + 12) % 12)) continue;
      const s = Math.abs(x - (p + dir * 2)) + (x === p ? 1.5 : 0) + rng() * 1.2;
      if (s < bs) { bs = s; best = x; }
    }
    return best;
  }

  function soloRole(chorus, X) {
    const mode = X.song.solo.mode || 'head-solo';
    const n = X.song.choruses;
    if (X.loop) return mode === 'melody' ? 'melody' : 'solo';
    if (mode === 'melody') return 'melody';
    if (mode === 'solo') return 'solo';
    if (n === 1) return 'melody';
    if (n === 2) return chorus === 0 ? 'melody' : 'solo';
    return chorus === 0 || chorus === n - 1 ? 'melody' : 'solo';
  }

  function genSolo(bar, X, rng, st, push) {
    if (bar.kind === 'count' || bar.kind === 'intro' || !bar.chords.length) return;
    const inst = BB.INSTRUMENTS[X.song.tracks.solo.inst] || BB.INSTRUMENTS.tenor_sax;
    const [lo, hi] = inst.range;
    const center = Math.round((lo + hi) / 2);
    if (st.pitch == null) st.pitch = center;
    const fold = (n) => clampOct(n, lo, hi);
    if (bar.kind === 'end') {
      const c = bar.chords[0].c;
      const opts = [0, T.third(c), 7, 2].map((i) => (c.root + i) % 12);
      const n = fold(T.nearestPc(opts[Math.floor(rng() * 3)], st.pitch));
      push(bar.start, X.meter * 0.95, n, 0.6);
      return;
    }
    const role = soloRole(bar.chorus, X);
    if (role === 'melody') return melody(bar, X, rng, st, push, lo, hi, center, fold);
    return improvise(bar, X, rng, st, push, lo, hi, fold);
  }

  function improvise(bar, X, rng, st, push, lo, hi, fold) {
    const flavor = X.style.flavor;
    const shuffle = X.style.grid === 3;
    const base = X.song.solo.intensity == null ? 0.5 : X.song.solo.intensity;
    const inten = Math.min(1, base + 0.06 * Math.max(0, bar.chorus - 1));
    const meter = X.meter;
    const notes = [];
    let b = 0;
    while (b < meter) {
      if (st.rest > 0) {
        const r = Math.min(st.rest, meter - b);
        st.rest -= r; b += r;
        continue;
      }
      if (!(st.phrase > 0)) st.phrase = 3 + Math.floor(rng() * (3 + inten * 9));
      let cell = pickCell(rng, inten, flavor, shuffle, X.song.tempo, false);
      if (b + cell.b > meter) cell = CELLS.Q;
      for (const [off, d] of cell.n) {
        const tb = b + off;
        const seg = chordAtBeat(bar, tb);
        const c = seg.c;
        if (!c || c.nc) continue;
        const sc = T.scaleFor(c, flavor === 'pop' ? 'pop' : flavor);
        const ct = T.chordPcs(c);
        let dir = st.dir || 1;
        if (st.pitch > hi - 4) dir = -1;
        else if (st.pitch < lo + 4) dir = 1;
        else if (rng() < 0.18) dir = -dir;
        st.dir = dir;
        const strong = Math.abs(off) < 1e-6 && (Math.floor(tb) % 2 === 0);
        let n;
        if (rng() < 0.06) { n = st.pitch + dir * (5 + Math.floor(rng() * 4)); st.dir = -dir; }
        else if (strong || st.fresh) n = nearestTone(st.pitch, ct, dir, rng);
        else if (flavor === 'jazz' && rng() < 0.12) n = st.pitch + dir;
        else n = scaleMove(st.pitch, sc, dir * (rng() < 0.75 ? 1 : 2));
        n = fold(n);
        st.fresh = false;
        st.pitch = n;
        const accent = flavor === 'jazz' && off > 0 ? 0.06 : 0;
        notes.push({ t: bar.start + tb, d: d * 0.92, n, v: 0.62 + accent + rng() * 0.1, trip: !!cell.trip, c });
      }
      st.phrase -= cell.b;
      b += cell.b;
      if (st.phrase <= 0 && notes.length) {
        const last = notes[notes.length - 1];
        const ct = T.chordPcs(last.c);
        last.n = fold(nearestTone(last.n, ct, 0, rng));
        st.pitch = last.n;
        const room = bar.start + meter - last.t;
        last.d = Math.max(last.d, Math.min(1.5, room + 0.5));
        st.rest = 1 + Math.floor(rng() * (4 - inten * 2.5));
        st.fresh = true;
      }
    }
    for (const x of notes) push(x.t, x.d, x.n, x.v, { trip: x.trip });
  }

  function makeMotif(rng, meter, shuffle) {
    const total = meter * 2, out = [];
    let b = 0;
    const end = total - (rng() < 0.5 ? 1 : 2);
    while (b < end) {
      let cell = pickCell(rng, 0.3, 'pop', shuffle, 100, true);
      if (b + cell.b > end) cell = CELLS.Q;
      for (const [off, d] of cell.n) out.push({ o: b + off, d, step: out.length ? Math.round((rng() - 0.45) * 4) : 0, trip: !!cell.trip });
      b += cell.b;
    }
    if (out.length) out[out.length - 1].d = Math.max(out[out.length - 1].d, total - out[out.length - 1].o - 0.25);
    return out;
  }

  function melody(bar, X, rng, st, push, lo, hi, center, fold) {
    const meter = X.meter;
    const flavor = X.style.flavor === 'jazz' ? 'jazz' : X.style.flavor;
    const sb = bar.songBar;
    const half = sb % 2;
    if (half === 0 || !st.motif) {
      const ph = Math.floor(sb / 2);
      if (!st.motif || ph % 4 === 0) st.motif = makeMotif(rng, meter, X.style.grid === 3);
      else if (ph % 2 === 0) { // vary the second half
        const keep = st.motif.filter((m) => m.o < meter);
        const nm = makeMotif(rng, meter, X.style.grid === 3).filter((m) => m.o >= meter);
        st.motif = keep.concat(nm);
      }
      st.mStart = fold(center + (ph % 2 ? 3 : -2));
      st.mPitch = null;
    }
    for (const m of st.motif) {
      if (m.o < half * meter || m.o >= (half + 1) * meter) continue;
      const tb = m.o - half * meter;
      const c = chordAtBeat(bar, tb).c;
      if (!c || c.nc) continue;
      const sc = T.scaleFor(c, flavor === 'pop' ? 'pop' : flavor);
      const ct = T.chordPcs(c);
      let n;
      if (st.mPitch == null) n = nearestTone(st.mStart, ct, 0, rng);
      else n = scaleMove(st.mPitch, sc, m.step || (rng() < 0.5 ? 1 : -1));
      const strong = Math.abs(tb - Math.round(tb)) < 1e-6 && Math.round(tb) % 2 === 0;
      if (strong) n = nearestTone(n, ct, 0, rng);
      n = fold(n);
      st.mPitch = n;
      push(bar.start + tb, m.d * 0.95, n, 0.6 + rng() * 0.08, { trip: m.trip });
    }
    st.pitch = st.mPitch || st.pitch;
  }

  // ---------------- ARRANGE ----------------
  function hashStr(s) { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; }

  function endChordFor(song, chart, style) {
    const k = parseKey(song.key) || guessKey(chart);
    const fl = style.flavor;
    const q = k.minor ? (fl === 'jazz' ? 'm6' : fl === 'blues' ? 'm7' : 'm') : (fl === 'jazz' ? '69' : fl === 'blues' ? '9' : '');
    return T.parseChord(T.noteName(k.pc, true) + q);
  }

  function arrange(song, opt = {}) {
    const style = BB.STYLES[song.style] || BB.STYLES.jazzSwing;
    const meter = style.meter;
    const chart = parseChart(song.bars, meter);
    const semis = song.transpose || 0;
    const cache = new Map();
    const tr = (c) => {
      if (!c || c.nc || !semis) return c;
      if (cache.has(c)) return cache.get(c);
      const n = { ...c, root: (c.root + semis + 120) % 12, bass: (c.bass + semis + 120) % 12 };
      cache.set(c, n);
      return n;
    };
    const N = chart.bars.length;
    const seq = [];
    const loop = opt.loop && N ? [Math.max(0, opt.loop[0]), Math.min(N - 1, opt.loop[1])] : null;
    if (song.countIn) seq.push({ kind: 'count', songBar: -1, chorus: -1 });
    const bodyStartIdx = seq.length;
    if (loop) {
      for (let i = loop[0]; i <= loop[1]; i++) seq.push({ kind: 'song', songBar: i, chorus: 0 });
    } else {
      if (song.intro && N >= 4) for (let i = N - 4; i < N; i++) seq.push({ kind: 'intro', songBar: i, chorus: -1, introPos: i - (N - 4) });
      for (let ch = 0; ch < song.choruses; ch++) for (let i = 0; i < N; i++) seq.push({ kind: 'song', songBar: i, chorus: ch });
      if (song.ending && N) seq.push({ kind: 'end', songBar: -1, chorus: song.choruses });
    }
    const endC = tr(endChordFor(song, chart, style));
    const bars = seq.map((s, i) => {
      let chords = [];
      if (s.kind === 'song' || s.kind === 'intro') chords = chart.bars[s.songBar].chords.map((x) => ({ beat: x.beat, dur: x.dur, c: tr(x.c) })).filter((x) => x.c);
      if (s.kind === 'end') chords = [{ beat: 0, dur: meter, c: endC }];
      return {
        ...s, i, idx: i - bodyStartIdx, start: i * meter, chords,
        isChorusStart: s.kind === 'song' && (loop ? s.songBar === loop[0] && i === bodyStartIdx : s.songBar === 0),
        isChorusEnd: s.kind === 'song' && (loop ? s.songBar === loop[1] : s.songBar === N - 1),
        isIntroEnd: s.kind === 'intro' && s.introPos === 3,
      };
    });
    bars.forEach((b, i) => {
      const nb = bars[i + 1] || (loop ? bars[bodyStartIdx] : null);
      b.next = nb && nb.chords.length ? nb.chords[0].c : (b.chords.length ? b.chords[b.chords.length - 1].c : null);
      const pb = bars[i - 1];
      b.afterIntro = !!(pb && (pb.kind === 'intro' || pb.kind === 'count') && b.kind === 'song');
    });

    const X = { style, meter, song, loop: !!loop };
    const events = [];
    const seed = song.seed || 1;
    const gens = {
      drums: genDrums, bass: genBass,
      piano: (b, X2, r, s, p) => partGen(style.piano)(b, X2, r, s, p, style.piano),
      guitar: (b, X2, r, s, p) => partGen(style.guitar)(b, X2, r, s, p, style.guitar),
      strings: (b, X2, r, s, p) => partGen(style.strings)(b, X2, r, s, p, style.strings),
      solo: genSolo,
    };
    for (const trk of BB.TRACKS) {
      const rng = T.mulberry32(seed * 7919 + hashStr(trk));
      const st = {};
      const fn = gens[trk];
      const push = (t, d, n, v, o = {}) => events.push({ tr: trk, t, d, n, v, dt: (o.dt || 0) + (trk === 'drums' ? (rng() - 0.5) * 0.006 : (rng() - 0.5) * 0.014), trip: !!o.trip });
      for (const bar of bars) fn(bar, X, rng, st, push);
    }
    // count-in and metronome
    for (const bar of bars) {
      for (let b = 0; b < meter; b++) {
        if (bar.kind === 'count') events.push({ tr: 'count', t: bar.start + b, d: 0.2, n: 'click', v: b === 0 ? 1 : 0.75, dt: 0 });
        else if (bar.kind !== 'end') events.push({ tr: 'metro', t: bar.start + b, d: 0.2, n: 'click', v: b === 0 ? 0.9 : 0.6, dt: 0 });
      }
    }
    // swing
    const s = style.swing || 0.5;
    for (const e of events) {
      if (e.trip || s === 0.5) continue;
      const t2 = swingMap(e.t, s);
      const e2 = swingMap(e.t + e.d, s);
      e.t = t2; e.d = Math.max(0.05, e2 - t2);
    }
    events.sort((a, b) => a.t - b.t);
    return {
      style, meter, bars, events, chart, totalBeats: bars.length * meter,
      bodyStartBeat: bodyStartIdx * meter, endChord: endC,
    };
  }

  function partGen(def) {
    switch (def.gen) {
      case 'arp': return genArp;
      case 'strum': return genStrum;
      case 'boogie': return genBoogie;
      case 'montuno': return genMontuno;
      case 'pad': return genPad;
      default: return genComp;
    }
  }

  BB.gen = { parseChart, arrange, steps, guessKey, swingMap };
  if (typeof module !== 'undefined') module.exports = BB;
})(typeof window !== 'undefined' ? window : globalThis);
