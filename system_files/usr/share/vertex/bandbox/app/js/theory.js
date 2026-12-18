// BandBox — music theory: chord parsing, scales, voicings
(function (root) {
  const BB = (root.BB = root.BB || {});

  const SHARP = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  const FLAT = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
  const LETTER = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
  const FLAT_KEYS = new Set([5, 10, 3, 8, 1, 6]); // F Bb Eb Ab Db Gb

  function parseNote(s) {
    const m = /^([A-Ga-g])(#|b|♯|♭)?/.exec(s);
    if (!m) return null;
    let pc = LETTER[m[1].toUpperCase()];
    if (m[2] === '#' || m[2] === '♯') pc++;
    else if (m[2] === 'b' || m[2] === '♭') pc--;
    return { pc: (pc + 12) % 12, len: m[0].length, acc: m[2] || '' };
  }

  // type: drives scale choice and voicing
  const Q = {
    '': [[0, 4, 7], 'maj'],
    'maj7': [[0, 4, 7, 11], 'maj7'],
    'maj9': [[0, 4, 7, 11, 14], 'maj7'],
    'maj13': [[0, 4, 7, 11, 14, 21], 'maj7'],
    'maj7#11': [[0, 4, 7, 11, 18], 'lyd'],
    '6': [[0, 4, 7, 9], '6'],
    '69': [[0, 4, 7, 9, 14], '6'],
    'add9': [[0, 4, 7, 14], 'maj'],
    'm': [[0, 3, 7], 'min'],
    'm7': [[0, 3, 7, 10], 'm7'],
    'm9': [[0, 3, 7, 10, 14], 'm7'],
    'm11': [[0, 3, 7, 10, 14, 17], 'm7'],
    'm6': [[0, 3, 7, 9], 'm6'],
    'm69': [[0, 3, 7, 9, 14], 'm6'],
    'madd9': [[0, 3, 7, 14], 'min'],
    'mmaj7': [[0, 3, 7, 11], 'mmaj7'],
    'm7b5': [[0, 3, 6, 10], 'hd'],
    'dim': [[0, 3, 6], 'dim'],
    'dim7': [[0, 3, 6, 9], 'dim'],
    'aug': [[0, 4, 8], 'aug'],
    'aug7': [[0, 4, 8, 10], 'aug7'],
    '7': [[0, 4, 7, 10], 'dom'],
    '9': [[0, 4, 7, 10, 14], 'dom'],
    '11': [[0, 7, 10, 14, 17], 'sus'],
    '13': [[0, 4, 7, 10, 14, 21], 'dom'],
    '7b9': [[0, 4, 7, 10, 13], 'alt'],
    '7#9': [[0, 4, 7, 10, 15], 'alt'],
    '7b13': [[0, 4, 7, 10, 20], 'alt'],
    '7#5': [[0, 4, 8, 10], 'aug7'],
    '7b5': [[0, 4, 6, 10], 'alt'],
    '7alt': [[0, 4, 10, 13, 15, 20], 'alt'],
    '7#11': [[0, 4, 7, 10, 18], 'lyd7'],
    '9#11': [[0, 4, 7, 10, 14, 18], 'lyd7'],
    '13b9': [[0, 4, 7, 10, 13, 21], 'alt'],
    '7sus4': [[0, 5, 7, 10], 'sus'],
    '9sus4': [[0, 5, 7, 10, 14], 'sus'],
    '13sus4': [[0, 5, 7, 10, 14, 21], 'sus'],
    'sus4': [[0, 5, 7], 'sus'],
    'sus2': [[0, 2, 7], 'sus2'],
    '5': [[0, 7], 'power'],
  };

  function normQuality(q) {
    let s = q.replace(/[()\s]/g, '');
    const rules = [
      [/^(M|Δ|\^)$/, 'maj7'],
      [/^(maj|Maj|MAJ)$/, ''],
      [/^(Δ|\^)/, 'maj'],
      [/^Maj|^MA|^Ma/, 'maj'],
      [/^M(?=[0-9#b])/, 'maj'],
      [/^(min|mi|-)/, 'm'],
      [/^ø7?/, 'm7b5'],
      [/^(°|o)7/, 'dim7'],
      [/^(°|o)$/, 'dim'],
      [/^\+7/, 'aug7'],
      [/^\+$/, 'aug'],
      [/^\+/, 'aug'],
      [/^sus$/, 'sus4'],
      [/^7sus$/, '7sus4'],
      [/^9sus$/, '9sus4'],
      [/^add2$/, 'add9'],
      [/^6\/9$/, '69'],
      [/^m6\/9$/, 'm69'],
      [/^min7b5$/, 'm7b5'],
      [/^mM7$|^mmaj7$|^m\^7$|^mΔ7?$|^mmaj$|^m\+7$/, 'mmaj7'],
      [/^dom7?$/, '7'],
    ];
    for (const [re, rep] of rules) s = s.replace(re, rep);
    if (s === 'maj') return '';
    if (s === 'majmaj7') return 'maj7';
    s = s.replace(/^maj(?=[0-9])/, 'maj');
    if (s === 'maj6') return '6';
    if (s === 'mmaj9') return 'mmaj7';
    if (s === 'dim5') return 'dim';
    if (s === 'm7-5' || s === 'm7(b5)') return 'm7b5';
    if (s === 'alt') return '7alt';
    return s;
  }

  // Parse a chord symbol. Returns null if invalid.
  function parseChord(sym) {
    if (!sym) return null;
    const t = sym.trim();
    if (/^(n\.?c\.?)$/i.test(t)) return { nc: true, sym: 'N.C.' };
    const rn = parseNote(t);
    if (!rn) return null;
    let rest = t.slice(rn.len);
    let bass = null, bassAcc = '';
    const si = rest.lastIndexOf('/');
    if (si >= 0) {
      const tail = rest.slice(si + 1);
      const bn = parseNote(tail);
      if (bn && bn.len === tail.length) {
        bass = bn.pc; bassAcc = bn.acc;
        rest = rest.slice(0, si);
      }
    }
    const q = normQuality(rest);
    const def = Q[q];
    if (!def) return null;
    return {
      root: rn.pc, acc: rn.acc, bass: bass == null ? rn.pc : bass, slash: bass != null, bassAcc,
      iv: def[0], type: def[1], q, sym: t,
    };
  }

  function noteName(pc, flats) { return (flats ? FLAT : SHARP)[((pc % 12) + 12) % 12]; }

  function chordName(c, semis, flats) {
    if (!c) return '';
    if (c.nc) return 'N.C.';
    let s = noteName(c.root + semis, flats) + c.q;
    if (c.slash) s += '/' + noteName(c.bass + semis, flats);
    return s;
  }

  function keyUsesFlats(keyPc, keyIsMinor) {
    const majorPc = keyIsMinor ? (keyPc + 3) % 12 : keyPc;
    if (majorPc === 0) return true; // jazz-friendly default
    return FLAT_KEYS.has(majorPc);
  }

  const SCALES = {
    ionian: [0, 2, 4, 5, 7, 9, 11],
    dorian: [0, 2, 3, 5, 7, 9, 10],
    mixolydian: [0, 2, 4, 5, 7, 9, 10],
    locrian: [0, 1, 3, 5, 6, 8, 10],
    altered: [0, 1, 3, 4, 6, 8, 10],
    dimWH: [0, 2, 3, 5, 6, 8, 9, 11],
    wholeTone: [0, 2, 4, 6, 8, 10],
    lydianDom: [0, 2, 4, 6, 7, 9, 10],
    lydian: [0, 2, 4, 6, 7, 9, 11],
    melMinor: [0, 2, 3, 5, 7, 9, 11],
    aeolian: [0, 2, 3, 5, 7, 8, 10],
    majPent: [0, 2, 4, 7, 9],
    minPent: [0, 3, 5, 7, 10],
    blues: [0, 3, 5, 6, 7, 10],
    majBlues: [0, 2, 3, 4, 7, 9],
  };
  const SCALE_FOR = {
    maj: 'ionian', maj7: 'ionian', '6': 'ionian', lyd: 'lydian', min: 'dorian', m7: 'dorian',
    m6: 'melMinor', mmaj7: 'melMinor', hd: 'locrian', dim: 'dimWH', aug: 'wholeTone',
    aug7: 'wholeTone', dom: 'mixolydian', alt: 'altered', lyd7: 'lydianDom', sus: 'mixolydian',
    sus2: 'ionian', power: 'minPent',
  };

  function scaleFor(c, flavor) {
    if (!c || c.nc) return null;
    let name = SCALE_FOR[c.type] || 'ionian';
    if (flavor === 'blues') {
      if (c.type === 'dom' || c.type === 'maj' || c.type === 'power') name = 'blues';
      else if (c.type === 'min' || c.type === 'm7') name = 'blues';
    } else if (flavor === 'pop') {
      if (c.type === 'maj' || c.type === 'maj7' || c.type === '6' || c.type === 'sus2') name = 'majPent';
      else if (c.type === 'min' || c.type === 'm7') name = 'minPent';
    }
    return SCALES[name].map((i) => (i + c.root) % 12);
  }

  function chordPcs(c) { return [...new Set(c.iv.map((i) => (i + c.root) % 12))]; }

  function third(c) {
    if (c.iv.includes(4)) return 4;
    if (c.iv.includes(3)) return 3;
    if (c.iv.includes(5)) return 5;
    if (c.iv.includes(2)) return 2;
    return 7;
  }
  function fifth(c) {
    for (const i of [7, 6, 8]) if (c.iv.includes(i)) return i;
    return 7;
  }
  function seventh(c, dflt = 10) {
    for (const i of [10, 11]) if (c.iv.includes(i)) return i;
    if (c.type === 'dim' && c.iv.includes(9)) return 9;
    if (c.type === '6' || c.type === 'm6') return 9;
    return dflt;
  }

  // Pick pitch classes (as intervals) for a voicing kind
  function voicingIntervals(c, kind) {
    const has = (i) => c.iv.includes(i);
    const th = third(c), fi = fifth(c);
    const sv = c.iv.find((i) => [9, 10, 11].includes(i));
    const exts = c.iv.filter((i) => i > 12).map((i) => i % 12);
    switch (kind) {
      case 'power': return [0, 7];
      case 'triad': return [0, th, fi];
      case 'shell': return [0, th, sv != null ? sv : fi];
      case 'close': {
        const out = [0, th, fi];
        if (sv != null) out.push(sv);
        if (exts.length && out.length < 4) out.push(exts[0]);
        if (out.length > 4) out.splice(2, 1);
        return out;
      }
      case 'rich': { // 5 notes, for pads / R&B
        const out = [th, sv != null ? sv : fi];
        if (exts.length) out.push(...exts.slice(0, 2));
        else if (!['dim', 'aug', 'hd', 'power'].includes(c.type)) out.push(2);
        out.push(fi);
        return [...new Set(out)].slice(0, 5);
      }
      case 'rootless':
      default: {
        if (c.type === 'power') return [0, 7];
        const out = [th];
        if (sv != null) out.push(sv);
        else if (c.type === 'maj' || c.type === 'min') out.push(9); // treat as 6 chord
        const alt = exts.filter((e) => e !== 2);
        if (alt.length) out.push(...alt.slice(0, 2));
        else if (!['dim', 'hd', 'aug', 'aug7', 'sus2'].includes(c.type)) out.push(2);
        if (out.length < 4) out.push(c.type === 'dom' && !has(13) && !has(15) ? 9 : fi);
        if (c.type === 'hd' || c.type === 'dim') return [0, th, fi, sv != null ? sv : 9];
        return [...new Set(out.map((i) => i % 12))].slice(0, 4);
      }
    }
  }

  // Build a voicing (MIDI notes ascending) close to `target` (avg pitch) within [lo,hi]
  function voice(c, kind, prev, lo, hi) {
    const ivs = voicingIntervals(c, kind);
    const pcs = ivs.map((i) => (i + c.root) % 12);
    const n = pcs.length;
    const target = prev && prev.length ? prev.reduce((a, b) => a + b, 0) / prev.length : (lo + hi) / 2;
    let best = null, bestScore = Infinity;
    for (let r = 0; r < n; r++) {
      const order = pcs.slice(r).concat(pcs.slice(0, r));
      for (let base = lo - 12; base <= hi; base++) {
        if (((base % 12) + 12) % 12 !== order[0]) continue;
        const notes = [base];
        for (let k = 1; k < n; k++) {
          let x = notes[k - 1] + 1;
          while (((x % 12) + 12) % 12 !== order[k]) x++;
          notes.push(x);
        }
        if (notes[0] < lo || notes[n - 1] > hi) continue;
        const avg = notes.reduce((a, b) => a + b, 0) / n;
        let score = Math.abs(avg - target);
        if (prev && prev.length) score += Math.abs(notes[n - 1] - prev[prev.length - 1]) * 0.3;
        if (notes[1] - notes[0] <= 1 && notes[0] < 52) score += 3; // muddy low seconds
        if (score < bestScore) { bestScore = score; best = notes; }
      }
    }
    return best || pcs.map((p) => lo + ((p - lo % 12 + 12) % 12));
  }

  // Guitar-style voicing: root on the bottom, spread like real chord shapes
  function guitarVoice(c, lo = 40, power = false) {
    let r = c.root; let b = lo;
    while (((b % 12) + 12) % 12 !== c.root) b++;
    if (b > lo + 9) b -= 12; if (b < 40) b += 12;
    r = b;
    if (power) return [r, r + 7, r + 12];
    const th = third(c), fi = fifth(c);
    const sv = c.iv.find((i) => [9, 10, 11].includes(i));
    const ext = c.iv.find((i) => i > 12);
    const out = [r, r + fi, r + (sv != null ? sv : 12), r + th + 12];
    if (ext != null) out.push(r + ext);
    else out.push(r + fi + 12);
    if (c.slash) {
      let bn = r - 12; while (((bn % 12) + 12) % 12 !== c.bass) bn++;
      if (bn < 38) bn += 12;
      out.unshift(bn);
    }
    return [...new Set(out)].sort((a, b) => a - b);
  }

  function nearestPc(pc, around) {
    let best = around, bd = 99;
    for (let x = around - 6; x <= around + 6; x++) {
      if (((x % 12) + 12) % 12 === pc && Math.abs(x - around) < bd) { bd = Math.abs(x - around); best = x; }
    }
    return best;
  }

  function mulberry32(a) {
    return function () {
      a |= 0; a = (a + 0x6d2b79f5) | 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  BB.theory = {
    SHARP, FLAT, parseNote, parseChord, chordName, noteName, keyUsesFlats, SCALES, scaleFor,
    chordPcs, third, fifth, seventh, voicingIntervals, voice, guitarVoice, nearestPc, mulberry32,
  };
  if (typeof module !== 'undefined') module.exports = BB;
})(typeof window !== 'undefined' ? window : globalThis);
