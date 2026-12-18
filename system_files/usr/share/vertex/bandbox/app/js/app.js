// BandBox — UI controller
(function () {
  const T = BB.theory;
  const $ = (id) => document.getElementById(id);
  const STORE = 'bandbox.song.v1';
  const KEYS = ['auto', 'C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B', 'Cm', 'C#m', 'Dm', 'Ebm', 'Em', 'Fm', 'F#m', 'Gm', 'G#m', 'Am', 'Bbm', 'Bm'];

  let engine = null;
  let song = null;
  let arr = null;
  let filePath = null;
  let sel = null; // {a,b} selected bar range (loop)
  let raf = 0;
  let lastHighlight = -1;

  // ---------- song model ----------
  function tracksFor(styleKey, prev) {
    const st = BB.STYLES[styleKey];
    const out = {};
    for (const tr of BB.TRACKS) {
      const p = prev && prev[tr];
      out[tr] = { inst: st.inst[tr], on: !!st.on[tr], vol: p ? p.vol : (tr === 'drums' ? 0.8 : tr === 'solo' ? 0.75 : 0.8), solo: false };
    }
    return out;
  }

  function newSong(over = {}) {
    const style = over.style || 'jazzSwing';
    const s = {
      title: 'Untitled Song', style, tempo: BB.STYLES[style].tempo, key: 'auto', transpose: 0,
      choruses: 3, countIn: true, intro: false, ending: true, metronome: false, seed: 1,
      bars: Array(16).fill(''), solo: { mode: 'head-solo', intensity: 0.5 }, masterVol: 0.9,
      tracks: tracksFor(style),
    };
    return Object.assign(s, over, { tracks: over.tracks || tracksFor(style) });
  }

  function sanitize(s) {
    const base = newSong({ style: BB.STYLES[s.style] ? s.style : 'jazzSwing' });
    const out = Object.assign(base, s);
    if (!Array.isArray(out.bars) || !out.bars.length) out.bars = Array(16).fill('');
    out.bars = out.bars.map((b) => String(b || ''));
    out.solo = Object.assign({ mode: 'head-solo', intensity: 0.5 }, s.solo || {});
    const t = tracksFor(out.style);
    for (const tr of BB.TRACKS) out.tracks[tr] = Object.assign(t[tr], (s.tracks || {})[tr] || {});
    out.tempo = clamp(+out.tempo || 120, 30, 320);
    out.choruses = clamp(+out.choruses || 1, 1, 20);
    return out;
  }

  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

  // ---------- helpers ----------
  function toast(msg, ms = 2200) {
    const t = $('toast');
    t.textContent = msg;
    t.classList.add('on');
    clearTimeout(t._h);
    t._h = setTimeout(() => t.classList.remove('on'), ms);
  }
  function status(msg) { $('status').textContent = msg; }
  function progress(p) {
    const el = $('progress');
    if (p == null || p >= 1) { el.classList.remove('on'); return; }
    el.classList.add('on');
    el.firstElementChild.style.width = Math.round(p * 100) + '%';
  }
  function save() { try { localStorage.setItem(STORE, JSON.stringify(song)); } catch (e) { /* storage full or blocked */ } }
  const debounce = (fn, ms) => { let h; return (...a) => { clearTimeout(h); h = setTimeout(() => fn(...a), ms); }; };

  function keyInfo() {
    const chart = BB.gen.parseChart(song.bars, BB.STYLES[song.style].meter);
    let k;
    if (song.key && song.key !== 'auto') { const n = T.parseNote(song.key); k = { pc: n.pc, minor: /m$/.test(song.key) }; }
    else k = BB.gen.guessKey(chart);
    return k;
  }
  function useFlatsAfterTranspose() {
    const k = keyInfo();
    return T.keyUsesFlats((k.pc + song.transpose + 120) % 12, k.minor);
  }

  // ---------- rendering ----------
  function buildStatic() {
    const ss = $('styleSel');
    const groups = {};
    for (const [k, st] of Object.entries(BB.STYLES)) (groups[st.group] = groups[st.group] || []).push([k, st]);
    for (const [g, list] of Object.entries(groups)) {
      const og = document.createElement('optgroup');
      og.label = g;
      for (const [k, st] of list) {
        const o = document.createElement('option');
        o.value = k; o.textContent = `${st.name}${st.meter === 3 ? '  (3/4)' : ''}`;
        og.appendChild(o);
      }
      ss.appendChild(og);
    }
    const ks = $('keySel');
    for (const k of KEYS) {
      const o = document.createElement('option');
      o.value = k; o.textContent = k === 'auto' ? 'Auto' : k.replace(/m$/, ' minor');
      ks.appendChild(o);
    }
    const ds = $('demoSel');
    BB.DEMOS.forEach((d, i) => {
      const o = document.createElement('option');
      o.value = i; o.textContent = `${d.title} — ${BB.STYLES[d.style].name}`;
      ds.appendChild(o);
    });
  }

  function renderAll() {
    $('title').value = song.title;
    $('tempo').value = song.tempo;
    $('tempoSlider').value = song.tempo;
    $('styleSel').value = song.style;
    $('keySel').value = KEYS.includes(song.key) ? song.key : 'auto';
    $('choruses').value = song.choruses;
    $('chkIntro').checked = !!song.intro;
    $('chkEnding').checked = !!song.ending;
    $('btnCount').classList.toggle('on', !!song.countIn);
    $('btnMetro').classList.toggle('on', !!song.metronome);
    $('soloMode').value = song.solo.mode;
    $('soloInt').value = song.solo.intensity;
    $('masterVol').value = song.masterVol;
    renderTranspose();
    renderGrid();
    renderStrips();
  }

  function renderTranspose() {
    const t = song.transpose;
    const k = keyInfo();
    const flats = useFlatsAfterTranspose();
    const name = T.noteName(k.pc + t, flats) + (k.minor ? 'm' : '');
    $('trLbl').textContent = t === 0 ? `0 · ${name}` : `${t > 0 ? '+' : ''}${t} · ${name}`;
    $('trApply').style.visibility = t === 0 ? 'hidden' : 'visible';
  }

  function renderGrid() {
    const g = $('grid');
    g.innerHTML = '';
    const meter = BB.STYLES[song.style].meter;
    song.bars.forEach((txt, i) => {
      const bar = document.createElement('div');
      bar.className = 'bar';
      bar.dataset.i = i;
      const num = document.createElement('div');
      num.className = 'num';
      num.textContent = i + 1;
      num.title = 'Click to select for looping, shift-click to extend, double-click to play from here';
      num.addEventListener('click', (e) => selectBar(i, e.shiftKey));
      num.addEventListener('dblclick', () => playFrom(i));
      const inp = document.createElement('input');
      inp.value = txt;
      inp.spellcheck = false;
      inp.dataset.i = i;
      inp.addEventListener('input', () => { song.bars[i] = inp.value; validateBar(bar, inp.value, meter); onChartChanged(); });
      inp.addEventListener('keydown', (e) => gridKey(e, i, inp));
      inp.addEventListener('change', () => previewBar(i));
      bar.appendChild(num);
      bar.appendChild(inp);
      const trl = document.createElement('span');
      trl.className = 'tr';
      bar.appendChild(trl);
      validateBar(bar, txt, meter);
      g.appendChild(bar);
    });
    renderSel();
    renderTransposedLabels();
  }

  function validateBar(bar, txt, meter) {
    const toks = txt.trim().split(/\s+/).filter(Boolean);
    const bad = toks.length > meter || toks.some((t) => !['/', '%', '.', '-'].includes(t) && !T.parseChord(t));
    bar.classList.toggle('bad', bad);
    bar.title = bad ? (toks.length > meter ? `At most ${meter} chords per bar` : 'Chord not recognised') : '';
  }

  function renderTransposedLabels() {
    const flats = useFlatsAfterTranspose();
    document.querySelectorAll('.bar').forEach((bar) => {
      const i = +bar.dataset.i;
      const lbl = bar.querySelector('.tr');
      if (!song.transpose) { lbl.textContent = ''; return; }
      lbl.textContent = song.bars[i].trim().split(/\s+/).filter(Boolean).map((t) => {
        const c = T.parseChord(t);
        return c ? T.chordName(c, song.transpose, flats) : t;
      }).join(' ');
    });
  }

  function gridKey(e, i, inp) {
    const inputs = [...document.querySelectorAll('.bar input')];
    const go = (j) => { if (inputs[j]) { inputs[j].focus(); inputs[j].select(); } };
    if (e.key === 'Enter') {
      e.preventDefault();
      if (i === song.bars.length - 1) { addBars(4); setTimeout(() => go(i + 1), 0); } else go(i + 1);
    } else if (e.key === 'ArrowRight' && inp.selectionStart === inp.value.length && inp.selectionEnd === inp.value.length) { e.preventDefault(); go(i + 1); }
    else if (e.key === 'ArrowLeft' && inp.selectionStart === 0 && inp.selectionEnd === 0) { e.preventDefault(); go(i - 1); }
    else if (e.key === 'ArrowDown') { e.preventDefault(); go(i + 4); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); go(i - 4); }
    else if (e.key === 'Escape') inp.blur();
  }

  function previewBar(i) {
    if (engine && engine.playing) return;
    const tok = song.bars[i].trim().split(/\s+/)[0];
    const c = T.parseChord(tok || '');
    if (c && engine) {
      const tc = song.transpose ? { ...c, root: (c.root + song.transpose + 120) % 12, bass: (c.bass + song.transpose + 120) % 12 } : c;
      engine.previewChord(tc, song);
    }
  }

  function selectBar(i, extend) {
    if (extend && sel) sel = { a: Math.min(sel.a, i), b: Math.max(sel.b, i) };
    else if (sel && sel.a === i && sel.b === i) sel = null;
    else sel = { a: i, b: i };
    renderSel();
    if (engine && engine.playing && engine.loop) restartAtSamePlace();
  }
  function renderSel() {
    document.querySelectorAll('.bar').forEach((b) => {
      const i = +b.dataset.i;
      b.classList.toggle('sel', !!sel && i >= sel.a && i <= sel.b);
    });
    const lb = $('btnLoop');
    lb.title = sel ? `Loop bars ${sel.a + 1}–${sel.b + 1}` : 'Loop the whole chart (or click bar numbers to pick bars)';
  }

  function renderStrips() {
    const box = $('strips');
    box.innerHTML = '';
    for (const tr of BB.TRACKS) {
      const t = song.tracks[tr];
      const el = document.createElement('div');
      el.className = 'strip' + (t.on ? '' : ' off');
      el.dataset.tr = tr;
      const opts = tr === 'drums'
        ? Object.entries(BB.KITS).map(([k, n]) => `<option value="${k}">${n}</option>`).join('')
        : BB.TRACK_INSTS[tr].map((k) => `<option value="${k}">${BB.INSTRUMENTS[k].name}</option>`).join('');
      el.innerHTML = `
        <div class="top"><span class="name">${BB.TRACK_LABELS[tr]}</span>
          <button class="m ${t.on ? 'on' : ''}" title="Turn this part on or off">${t.on ? 'ON' : 'OFF'}</button>
          <button class="s ${t.solo ? 'on' : ''}" title="Solo: hear only this part">S</button></div>
        <div class="bottom"><select>${opts}</select><input type="range" min="0" max="1.2" step="0.01" title="Volume"></div>
        <div class="meter"><span></span></div>`;
      const sel2 = el.querySelector('select');
      if (![...sel2.options].some((o) => o.value === t.inst)) {
        const o = document.createElement('option'); o.value = t.inst; o.textContent = (BB.INSTRUMENTS[t.inst] || {}).name || t.inst; sel2.appendChild(o);
      }
      sel2.value = t.inst;
      const vol = el.querySelector('input');
      vol.value = t.vol;
      el.querySelector('.m').addEventListener('click', () => { t.on = !t.on; renderStrips(); mixChanged(); });
      el.querySelector('.s').addEventListener('click', () => { t.solo = !t.solo; renderStrips(); mixChanged(); });
      vol.addEventListener('input', () => { t.vol = +vol.value; mixChanged(); });
      sel2.addEventListener('change', async () => {
        t.inst = sel2.value;
        save();
        status('Loading ' + ((BB.INSTRUMENTS[t.inst] || {}).name || BB.KITS[t.inst]) + '…');
        progress(0.2);
        if (tr === 'drums') await engine.loadKit(t.inst); else await engine.loadInstrument(t.inst, (p) => progress(p));
        progress(null);
        status('Ready');
        if (tr === 'solo') onArrangementChanged();
      });
      box.appendChild(el);
    }
  }

  function mixChanged() {
    save();
    if (engine) engine.applyMix(song);
  }

  // ---------- arrangement / playback ----------
  const onChartChanged = debounce(() => { save(); renderTranspose(); renderTransposedLabels(); onArrangementChanged(); }, 350);

  function buildArr() {
    const loop = engine && engine.playing ? engine.loop : $('btnLoop').classList.contains('on');
    const range = loop ? (sel ? [sel.a, sel.b] : [0, song.bars.length - 1]) : null;
    return BB.gen.arrange(song, { loop: range });
  }

  function onArrangementChanged() {
    if (engine && engine.playing) restartAtSamePlace();
  }

  function restartAtSamePlace() {
    const b = engine.currentBeat();
    const meter = arr ? arr.meter : 4;
    const barIdx = Math.max(0, Math.floor(b / meter));
    const old = arr && arr.bars[barIdx];
    const loop = $('btnLoop').classList.contains('on');
    const range = loop ? (sel ? [sel.a, sel.b] : [0, song.bars.length - 1]) : null;
    const next = BB.gen.arrange({ ...song, countIn: false }, { loop: range });
    let start = 0;
    if (old) {
      const k = next.bars.findIndex((x) => x.kind === old.kind && x.songBar === old.songBar && x.chorus === old.chorus);
      if (k >= 0) start = next.bars[k].start + Math.max(0, b - old.start);
      else if (loop) {
        const k2 = next.bars.findIndex((x) => x.songBar === old.songBar);
        if (k2 >= 0) start = next.bars[k2].start + Math.max(0, b - old.start);
      }
    }
    arr = next;
    engine.start(arr, song, { startBeat: start, loop, onEnd: stopped });
  }

  async function ensureLoaded() {
    status('Loading instruments…');
    progress(0.05);
    await engine.loadSong(song, (p) => progress(p));
    progress(null);
    status('Ready');
  }

  async function play(fromBar = null) {
    if (engine.playing) { stop(); return; }
    const chart = BB.gen.parseChart(song.bars, BB.STYLES[song.style].meter);
    if (!chart.bars.some((b) => b.chords.length)) { toast('Type some chords into the grid first'); return; }
    await ensureLoaded();
    const loop = $('btnLoop').classList.contains('on');
    arr = buildArr();
    let start = 0;
    if (fromBar != null && !loop) {
      const k = arr.bars.findIndex((x) => x.kind === 'song' && x.songBar === fromBar);
      if (k >= 0) {
        start = arr.bars[k].start;
        if (song.countIn) start -= 0; // count-in is skipped when starting mid-song
      }
    }
    engine.start(arr, song, { startBeat: start, loop, onEnd: stopped });
    $('btnPlay').classList.add('on');
    $('btnPlay').querySelector('.ico').textContent = '■';
    $('btnPlay').querySelector('.lbl').textContent = 'Stop';
    loopUI();
  }

  function playFrom(i) {
    if (engine.playing) stop();
    play(i);
  }

  function stop() {
    engine.stop();
    stopped();
  }

  function stopped() {
    $('btnPlay').classList.remove('on');
    $('btnPlay').querySelector('.ico').textContent = '▶';
    $('btnPlay').querySelector('.lbl').textContent = 'Play';
    cancelAnimationFrame(raf);
    highlight(-1);
    $('posText').textContent = 'Stopped';
    $('beatDots').innerHTML = '';
    document.querySelectorAll('.meter span').forEach((s) => (s.style.width = '0'));
  }

  function highlight(i) {
    if (i === lastHighlight) return;
    const bars = document.querySelectorAll('.bar');
    if (lastHighlight >= 0 && bars[lastHighlight]) bars[lastHighlight].classList.remove('now');
    if (i >= 0 && bars[i]) {
      bars[i].classList.add('now');
      const pane = document.querySelector('.chartpane');
      const r = bars[i].getBoundingClientRect(), pr = pane.getBoundingClientRect();
      if (r.bottom > pr.bottom - 20 || r.top < pr.top + 60) bars[i].scrollIntoView({ block: 'center', behavior: 'smooth' });
    }
    lastHighlight = i;
  }

  const meterLevels = {};
  function loopUI() {
    if (!engine.playing) return;
    const b = engine.currentBeat();
    if (b >= 0 && arr) {
      const meter = arr.meter;
      const bi = Math.min(arr.bars.length - 1, Math.floor(b / meter));
      const bar = arr.bars[bi];
      const beatIn = Math.floor(b - bar.start);
      let txt = '';
      if (bar.kind === 'count') txt = 'Count-in';
      else if (bar.kind === 'intro') txt = 'Intro';
      else if (bar.kind === 'end') txt = 'Ending';
      else if (engine.loop) txt = `Looping bars ${(sel ? sel.a : 0) + 1}–${(sel ? sel.b : song.bars.length - 1) + 1} · Bar ${bar.songBar + 1}`;
      else txt = `Chorus ${bar.chorus + 1} of ${song.choruses} · Bar ${bar.songBar + 1}`;
      const sb = bar.kind === 'song' || bar.kind === 'intro' ? bar.songBar : -1;
      highlight(sb);
      $('posText').textContent = txt;
      const dots = $('beatDots');
      if (dots.children.length !== meter) dots.innerHTML = '<i></i>'.repeat(meter);
      [...dots.children].forEach((d, k) => d.classList.toggle('on', k === beatIn));
      // activity meters: notes sounding now
      const ev = arr.events;
      const now = b;
      const lvl = {};
      for (let k = engine.idx - 1, n = 0; k >= 0 && n < 400; k--, n++) {
        const e = ev[k];
        if (!e) continue;
        const tt = e.t + (engine.offset || 0);
        if (tt > now) continue;
        if (now - tt > 2) break;
        if (now < tt + Math.max(0.25, e.d)) lvl[e.tr] = Math.max(lvl[e.tr] || 0, e.v);
      }
      for (const tr of BB.TRACKS) {
        const target = engine.trackGain(song, tr) ? (lvl[tr] || 0) : 0;
        meterLevels[tr] = Math.max(target, (meterLevels[tr] || 0) * 0.85);
        const el = document.querySelector(`.strip[data-tr="${tr}"] .meter span`);
        if (el) el.style.width = Math.round(meterLevels[tr] * 100) + '%';
      }
    }
    raf = requestAnimationFrame(loopUI);
  }

  // ---------- file ops ----------
  const FILTER = [{ name: 'BandBox Song', extensions: ['bbox'] }];
  function safeName(s) { return (s || 'Untitled Song').replace(/[^\p{L}\p{N} ._-]/gu, '').trim() || 'Untitled Song'; }

  async function saveSong(as = false) {
    const text = JSON.stringify({ format: 'bandbox', version: 1, song }, null, 2);
    if (window.bbox) {
      const p = await window.bbox.saveText({ text, defaultPath: safeName(song.title) + '.bbox', filters: FILTER, path: as ? null : filePath });
      if (p) { filePath = p; toast('Saved'); }
    } else download(new Blob([text], { type: 'application/json' }), safeName(song.title) + '.bbox');
  }

  function loadText(text, path) {
    try {
      const d = JSON.parse(text);
      const s = d.song || d;
      if (!Array.isArray(s.bars)) throw new Error('No chord chart found');
      if (engine.playing) stop();
      song = sanitize(s);
      filePath = path || null;
      sel = null;
      renderAll();
      save();
      ensureLoaded();
      toast('Opened ' + song.title);
    } catch (e) {
      toast("Couldn't open that file: " + e.message, 3500);
    }
  }

  async function openSong() {
    if (window.bbox) {
      const r = await window.bbox.openText({ filters: FILTER });
      if (r) loadText(r.text, r.path);
    } else {
      const inp = document.createElement('input');
      inp.type = 'file'; inp.accept = '.bbox,.json';
      inp.onchange = async () => { const f = inp.files[0]; if (f) loadText(await f.text(), null); };
      inp.click();
    }
  }

  function download(blob, name) {
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = name;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 4000);
  }

  async function saveBinary(data, name, filters) {
    if (window.bbox) {
      const p = await window.bbox.saveBinary({ data, defaultPath: name, filters });
      if (p) { toast('Exported ' + p.split(/[\\/]/).pop()); window.bbox.showInFolder(p); }
    } else download(new Blob([data]), name);
  }

  function exportArr() {
    return BB.gen.arrange({ ...song, countIn: false }, {});
  }

  async function exportMidi() {
    const chart = BB.gen.parseChart(song.bars, BB.STYLES[song.style].meter);
    if (!chart.bars.some((b) => b.chords.length)) { toast('Nothing to export yet'); return; }
    const data = BB.exportMidi(exportArr(), song);
    await saveBinary(data, safeName(song.title) + '.mid', [{ name: 'MIDI file', extensions: ['mid'] }]);
  }

  async function exportWav() {
    const chart = BB.gen.parseChart(song.bars, BB.STYLES[song.style].meter);
    if (!chart.bars.some((b) => b.chords.length)) { toast('Nothing to export yet'); return; }
    await ensureLoaded();
    status('Rendering audio…');
    progress(0.05);
    try {
      const data = await engine.renderWav(exportArr(), song, (p) => progress(p));
      progress(null);
      status('Ready');
      await saveBinary(data, safeName(song.title) + '.wav', [{ name: 'WAV audio', extensions: ['wav'] }]);
    } catch (e) {
      progress(null);
      status('Ready');
      toast('Audio export failed: ' + e.message, 4000);
    }
  }

  // ---------- controls ----------
  function setTempo(v) {
    song.tempo = clamp(Math.round(v) || 120, 30, 320);
    $('tempo').value = song.tempo;
    $('tempoSlider').value = song.tempo;
    if (engine) engine.setTempo(song.tempo);
    save();
  }

  function setStyle(k) {
    const prevStyle = BB.STYLES[song.style];
    const keepTempo = song.tempo !== prevStyle.tempo;
    const meterChange = prevStyle.meter !== BB.STYLES[k].meter;
    song.style = k;
    song.tracks = tracksFor(k, song.tracks);
    if (!keepTempo) song.tempo = BB.STYLES[k].tempo;
    renderAll();
    save();
    ensureLoaded().then(() => onArrangementChanged());
    if (meterChange) toast(BB.STYLES[k].meter === 3 ? 'Waltz time: up to 3 chords per bar' : '4/4 time: up to 4 chords per bar');
  }

  function addBars(n) {
    for (let k = 0; k < n; k++) song.bars.push('');
    renderGrid(); save();
  }
  function delBars(n) {
    if (song.bars.length <= 4) return;
    song.bars.splice(Math.max(4, song.bars.length - n));
    if (sel && sel.b >= song.bars.length) sel = null;
    renderGrid(); save(); onArrangementChanged();
  }

  function applyTranspose() {
    const flats = useFlatsAfterTranspose();
    song.bars = song.bars.map((b) => b.trim().split(/\s+/).filter(Boolean).map((t) => {
      const c = T.parseChord(t);
      return c ? T.chordName(c, song.transpose, flats) : t;
    }).join(' '));
    if (song.key && song.key !== 'auto') {
      const n = T.parseNote(song.key);
      const minor = /m$/.test(song.key);
      song.key = T.noteName(n.pc + song.transpose, flats) + (minor ? 'm' : '');
      if (!KEYS.includes(song.key)) song.key = 'auto';
    }
    song.transpose = 0;
    renderAll(); save();
    toast('Chart rewritten in the new key');
  }

  function wire() {
    $('btnPlay').addEventListener('click', () => play());
    $('btnLoop').addEventListener('click', () => {
      $('btnLoop').classList.toggle('on');
      if (engine.playing) restartAtSamePlace();
    });
    $('btnCount').addEventListener('click', () => { song.countIn = !song.countIn; $('btnCount').classList.toggle('on', song.countIn); save(); });
    $('btnMetro').addEventListener('click', () => { song.metronome = !song.metronome; $('btnMetro').classList.toggle('on', song.metronome); mixChanged(); });
    $('tempo').addEventListener('change', () => setTempo(+$('tempo').value));
    $('tempoSlider').addEventListener('input', () => setTempo(+$('tempoSlider').value));
    $('tempoDown').addEventListener('click', () => setTempo(song.tempo - 5));
    $('tempoUp').addEventListener('click', () => setTempo(song.tempo + 5));
    $('styleSel').addEventListener('change', () => setStyle($('styleSel').value));
    $('trDown').addEventListener('click', () => { song.transpose = song.transpose <= -11 ? -11 : song.transpose - 1; renderTranspose(); renderTransposedLabels(); save(); onArrangementChanged(); });
    $('trUp').addEventListener('click', () => { song.transpose = song.transpose >= 11 ? 11 : song.transpose + 1; renderTranspose(); renderTransposedLabels(); save(); onArrangementChanged(); });
    $('trApply').addEventListener('click', applyTranspose);
    $('choruses').addEventListener('change', () => { song.choruses = clamp(+$('choruses').value || 1, 1, 20); $('choruses').value = song.choruses; save(); onArrangementChanged(); });
    $('chkIntro').addEventListener('change', () => { song.intro = $('chkIntro').checked; save(); });
    $('chkEnding').addEventListener('change', () => { song.ending = $('chkEnding').checked; save(); onArrangementChanged(); });
    $('btnTake').addEventListener('click', () => { song.seed = 1 + Math.floor(Math.random() * 1e6); save(); onArrangementChanged(); toast('New take generated'); });
    $('title').addEventListener('input', () => { song.title = $('title').value; save(); });
    $('keySel').addEventListener('change', () => { song.key = $('keySel').value; renderTranspose(); renderTransposedLabels(); save(); onArrangementChanged(); });
    $('addBars').addEventListener('click', () => addBars(4));
    $('delBars').addEventListener('click', () => delBars(4));
    $('clearSel').addEventListener('click', () => { sel = null; renderSel(); if (engine.playing && engine.loop) restartAtSamePlace(); });
    $('soloMode').addEventListener('change', () => { song.solo.mode = $('soloMode').value; save(); onArrangementChanged(); });
    $('soloInt').addEventListener('change', () => { song.solo.intensity = +$('soloInt').value; save(); onArrangementChanged(); });
    $('masterVol').addEventListener('input', () => { song.masterVol = +$('masterVol').value; mixChanged(); });
    $('btnNew').addEventListener('click', () => {
      if (engine.playing) stop();
      song = newSong({ style: song.style });
      filePath = null; sel = null;
      renderAll(); save();
      setTimeout(() => { const f = document.querySelector('.bar input'); if (f) f.focus(); }, 0);
    });
    $('btnOpen').addEventListener('click', openSong);
    $('btnSave').addEventListener('click', () => saveSong(false));
    $('btnMidi').addEventListener('click', exportMidi);
    $('btnWav').addEventListener('click', exportWav);
    $('demoSel').addEventListener('change', () => {
      const d = BB.DEMOS[+$('demoSel').value];
      $('demoSel').value = '';
      if (!d) return;
      if (engine.playing) stop();
      song = newSong({ ...d, bars: d.bars.slice() });
      filePath = null; sel = null;
      renderAll(); save();
      ensureLoaded();
      toast('Loaded “' + d.title + '” — press Play');
    });

    document.addEventListener('keydown', (e) => {
      const inField = /INPUT|SELECT|TEXTAREA/.test(document.activeElement.tagName) && document.activeElement.type !== 'range' && document.activeElement.type !== 'checkbox';
      if (e.code === 'Space' && !inField) { e.preventDefault(); play(); }
      else if (e.ctrlKey && e.key.toLowerCase() === 's') { e.preventDefault(); saveSong(e.shiftKey); }
      else if (e.ctrlKey && e.key.toLowerCase() === 'o') { e.preventDefault(); openSong(); }
      else if (e.ctrlKey && e.key.toLowerCase() === 'n') { e.preventDefault(); $('btnNew').click(); }
      else if (e.key === 'F5') { e.preventDefault(); play(); }
    });
    // Space while typing in a chord cell should still type; Ctrl+Space plays
    document.addEventListener('keydown', (e) => { if (e.ctrlKey && e.code === 'Space') { e.preventDefault(); play(); } });

    if (window.bbox) window.bbox.onOpenFile((d) => loadText(d.text, d.path));
  }

  // ---------- boot ----------
  function boot() {
    const q = new URLSearchParams(location.search);
    if (q.get('os') === 'vertex') document.body.classList.add('vertex', q.get('round') === '1' ? 'round' : 'cut');
    buildStatic();
    let saved = null;
    try { saved = JSON.parse(localStorage.getItem(STORE) || 'null'); } catch (e) { saved = null; }
    song = saved ? sanitize(saved) : newSong({ ...BB.DEMOS[0], bars: BB.DEMOS[0].bars.slice() });
    engine = new BB.Engine();
    window.__bandbox = { get song() { return song; }, engine, BB };
    renderAll();
    wire();
    ensureLoaded().catch((e) => { status('Could not load sounds: ' + e.message); });
  }

  boot();
})();
