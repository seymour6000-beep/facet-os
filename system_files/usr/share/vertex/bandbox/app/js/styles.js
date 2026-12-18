// BandBox — style definitions.
// Step strings: one character per grid step. '.' rest, '-' hold previous.
// Drum velocities: X loud, x normal, o soft, g ghost.
// Bass symbols: R root, 3 third, 5 fifth, 6 sixth, 7 seventh, b flat-7, 8 octave, 2 ninth,
//               N next chord's root (anticipation), A approach note, r ghost root.
(function (root) {
  const BB = (root.BB = root.BB || {});

  const JAZZ_COMP = [
    'x--.....x-......', '......x-......x-', '....x-......x-..', '..x-......x---..',
    'x-----..........', '......x---x-....', '..............x-', 'x-....x-........',
    '...x-.....x-....', '....x-.....x-...',
  ];

  const STYLES = {
    jazzSwing: {
      name: 'Jazz Swing', group: 'Jazz', meter: 4, grid: 4, swing: 0.64, tempo: 140, flavor: 'jazz',
      drums: { main: { ride: 'X...x.x.X...x.x.', hhp: '....x.......x...', kick: 'g...g...g...g...' }, comp: true, fill: 'jazz', crash: 0.7 },
      bass: { gen: 'walk' },
      piano: { gen: 'comp', pool: JAZZ_COMP, voicing: 'rootless', lo: 50, hi: 74, vel: [0.42, 0.6], antic: true, legato: 0.8 },
      guitar: { gen: 'comp', pool: ['x-..x-..x-..x-..'], voicing: 'shell', lo: 43, hi: 62, vel: [0.34, 0.44], legato: 0.55, strum: 6, pick: 'alternate' },
      strings: { gen: 'pad', voicing: 'rich', lo: 55, hi: 79, vel: [0.3, 0.38] },
      inst: { drums: 'lm2', bass: 'acoustic_bass', piano: 'acoustic_grand_piano', guitar: 'electric_guitar_jazz', strings: 'string_ensemble_1', solo: 'tenor_sax' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 0, solo: 1 },
    },
    jazzBallad: {
      name: 'Jazz Ballad', group: 'Jazz', meter: 4, grid: 4, swing: 0.6, tempo: 66, flavor: 'jazz',
      drums: { main: { cabasa: 'x.o.x.o.x.o.x.o.', hhp: '....x.......x...', kick: 'g.......g.......', snare: '....g.......g...' }, fill: 'soft', crash: 0 },
      bass: { gen: 'two' },
      piano: { gen: 'comp', pool: ['x---------------', 'x-------x-------', 'x-----x---------', '......x---------', 'x---------x-----'], voicing: 'rich', lo: 50, hi: 77, vel: [0.32, 0.45], antic: true, legato: 1, strum: 14 },
      guitar: { gen: 'comp', pool: ['x-------x-------'], voicing: 'shell', lo: 45, hi: 64, vel: [0.25, 0.32], legato: 0.95, strum: 25 },
      strings: { gen: 'pad', voicing: 'rich', lo: 55, hi: 79, vel: [0.3, 0.38] },
      inst: { drums: 'lm2', bass: 'acoustic_bass', piano: 'acoustic_grand_piano', guitar: 'electric_guitar_jazz', strings: 'string_ensemble_1', solo: 'alto_sax' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 0, strings: 1, solo: 1 },
    },
    bebop: {
      name: 'Up-Tempo Bebop', group: 'Jazz', meter: 4, grid: 4, swing: 0.58, tempo: 220, flavor: 'jazz',
      drums: { main: { ride: 'X...x.x.X...x.x.', hhp: '....x.......x...', kick: 'g...............' }, comp: true, fill: 'jazz', crash: 0.5 },
      bass: { gen: 'walk' },
      piano: { gen: 'comp', pool: JAZZ_COMP.concat(['................', '......x-........', '..............x-']), voicing: 'rootless', lo: 50, hi: 74, vel: [0.4, 0.55], antic: true, legato: 0.6 },
      guitar: { gen: 'comp', pool: ['x-..x-..x-..x-..'], voicing: 'shell', lo: 43, hi: 62, vel: [0.3, 0.4], legato: 0.5, strum: 5, pick: 'alternate' },
      strings: { gen: 'pad', voicing: 'rich', lo: 55, hi: 79, vel: [0.3, 0.38] },
      inst: { drums: 'lm2', bass: 'acoustic_bass', piano: 'acoustic_grand_piano', guitar: 'electric_guitar_jazz', strings: 'string_ensemble_1', solo: 'trumpet' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 0, strings: 0, solo: 1 },
    },
    jazzWaltz: {
      name: 'Jazz Waltz', group: 'Jazz', meter: 3, grid: 4, swing: 0.62, tempo: 150, flavor: 'jazz',
      drums: { main: { ride: 'X...x.x.x...', hhp: '....x...x...', kick: 'g...........' }, comp: true, fill: 'jazz', crash: 0.6 },
      bass: { gen: 'walk' },
      piano: { gen: 'comp', pool: ['....x-..x-..', 'x-....x-....', '......x---..', 'x---.....x..', '..x-....x-..', '....x-....x-'], voicing: 'rootless', lo: 50, hi: 74, vel: [0.4, 0.56], antic: true, legato: 0.8 },
      guitar: { gen: 'comp', pool: ['x-..x-..x-..'], voicing: 'shell', lo: 43, hi: 62, vel: [0.3, 0.4], legato: 0.55, strum: 6 },
      strings: { gen: 'pad', voicing: 'rich', lo: 55, hi: 79, vel: [0.3, 0.38] },
      inst: { drums: 'lm2', bass: 'acoustic_bass', piano: 'acoustic_grand_piano', guitar: 'electric_guitar_jazz', strings: 'string_ensemble_1', solo: 'vibraphone' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 0, strings: 0, solo: 1 },
    },
    bossa: {
      name: 'Bossa Nova', group: 'Latin', meter: 4, grid: 4, swing: 0.5, tempo: 130, flavor: 'jazz',
      drums: { main: { rim: 'x..x..x...x..x..', kick: 'o..oo..oo..oo..o', hhc: 'o.g.o.g.o.g.o.g.', cabasa: 'gggggggggggggggg' }, fill: 'soft', crash: 0 },
      bass: { gen: 'pattern', main: 'R-----5-R-----5-', alt: 'R-----5-5-----A-' },
      piano: { gen: 'comp', pool: ['x-------......x-', '......x-------..', 'x-----..x-----..'], voicing: 'rootless', lo: 52, hi: 74, vel: [0.3, 0.4], antic: true, legato: 0.95 },
      guitar: { gen: 'comp', pool: ['x-.x-.x-..x-.x-.', '..x-.x-..x-.x-..'], pick: 'alternate', voicing: 'rootless', lo: 52, hi: 72, vel: [0.4, 0.5], antic: true, legato: 0.85, strum: 9 },
      strings: { gen: 'pad', voicing: 'rich', lo: 55, hi: 79, vel: [0.26, 0.33] },
      inst: { drums: 'lm2', bass: 'acoustic_bass', piano: 'acoustic_grand_piano', guitar: 'acoustic_guitar_nylon', strings: 'string_ensemble_1', solo: 'flute' },
      on: { drums: 1, bass: 1, piano: 0, guitar: 1, strings: 1, solo: 1 },
    },
    salsa: {
      name: 'Latin Salsa', group: 'Latin', meter: 4, grid: 4, swing: 0.5, tempo: 180, flavor: 'jazz',
      drums: {
        main: { cowbell: 'X.x.X.x.X.x.X.x.', congaH: '....X...........', congaL: '............x.x.', kick: '......x.....x...', rim: '....x...x.......', cabasa: 'g.ggg.ggg.ggg.gg' },
        alt: { cowbell: 'X.x.X.x.X.x.X.x.', congaH: '....X...........', congaL: '............x.x.', kick: '......x.....x...', rim: 'x.....x.....x...', cabasa: 'g.ggg.ggg.ggg.gg' },
        fill: 'latin', crash: 0.5,
      },
      bass: { gen: 'pattern', main: '......5-----N---', alt: '......5-----N---' },
      piano: { gen: 'montuno', lo: 60, hi: 84, vel: [0.45, 0.6] },
      guitar: { gen: 'comp', pool: ['x-.x-.x-'], voicing: 'triad', lo: 55, hi: 72, vel: [0.3, 0.4], legato: 0.5 },
      strings: { gen: 'pad', voicing: 'rich', lo: 55, hi: 79, vel: [0.28, 0.35] },
      inst: { drums: 'lm2', bass: 'acoustic_bass', piano: 'acoustic_grand_piano', guitar: 'acoustic_guitar_nylon', strings: 'string_ensemble_1', solo: 'trumpet' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 0, strings: 0, solo: 1 },
    },
    popBallad: {
      name: 'Pop Ballad', group: 'Pop', meter: 4, grid: 4, swing: 0.5, tempo: 72, flavor: 'pop',
      drums: { main: { kick: 'x.......x.x.....', rim: '....x.......x...', hhc: 'x.o.x.o.x.o.x.o.' }, fill: 'rock', crash: 0.8, soft: true },
      bass: { gen: 'pattern', main: 'R-------------5-', alt: 'R-------R-------' },
      piano: { gen: 'arp', voicing: 'close', lo: 55, hi: 76, lh: 'octave', vel: [0.34, 0.46] },
      guitar: { gen: 'strum', pattern: 'D...D.U...U.D.U.', lo: 40, vel: [0.26, 0.34] },
      strings: { gen: 'pad', voicing: 'close', lo: 55, hi: 79, vel: [0.28, 0.36] },
      inst: { drums: 'lm2', bass: 'electric_bass_finger', piano: 'acoustic_grand_piano', guitar: 'acoustic_guitar_steel', strings: 'string_ensemble_1', solo: 'alto_sax' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 1, solo: 1 },
    },
    popRock: {
      name: 'Pop Rock', group: 'Rock & Pop', meter: 4, grid: 4, swing: 0.5, tempo: 120, flavor: 'pop',
      drums: {
        main: { kick: 'x.......x.x.....', snare: '....X.......X...', hhc: 'X.x.X.x.X.x.X.x.' },
        alt: { kick: 'x..x....x.x.....', snare: '....X.......X...', hhc: 'X.x.X.x.X.x.X.x.' }, fill: 'rock', crash: 1,
      },
      bass: { gen: 'pattern', main: 'R-R-R-R-R-R-R-R-', alt: 'R-R-R-R-R-R-5-A-' },
      piano: { gen: 'comp', pool: ['x-..x-..x-..x-..', 'x-.x-.x-x-..x-..'], voicing: 'triad', lo: 58, hi: 76, vel: [0.38, 0.48], legato: 0.8, lh: 'root' },
      guitar: { gen: 'strum', pattern: 'D...D.U.D.U.D.U.', lo: 40, vel: [0.35, 0.45] },
      strings: { gen: 'pad', voicing: 'close', lo: 55, hi: 79, vel: [0.28, 0.35] },
      inst: { drums: 'acoustic', bass: 'electric_bass_finger', piano: 'acoustic_grand_piano', guitar: 'electric_guitar_clean', strings: 'string_ensemble_1', solo: 'overdriven_guitar' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 0, solo: 1 },
    },
    hardRock: {
      name: 'Hard Rock', group: 'Rock & Pop', meter: 4, grid: 4, swing: 0.5, tempo: 132, flavor: 'blues',
      drums: { main: { kick: 'x.x.....x.x.x...', snare: '....X.......X...', ride: 'X.x.X.x.X.x.X.x.' }, fill: 'rock', crash: 1, crashEvery: 4 },
      bass: { gen: 'pattern', main: 'R-R-R-R-R-R-R-R-', alt: 'R-R-R-R-R-R-R-8-' },
      piano: { gen: 'comp', pool: ['x---------------', 'x-------x-------'], voicing: 'close', lo: 55, hi: 72, vel: [0.35, 0.42], legato: 1 },
      guitar: { gen: 'strum', pattern: 'D.D.D.D.D.D.D.D.', power: true, mute: true, lo: 40, vel: [0.42, 0.52] },
      strings: { gen: 'pad', voicing: 'close', lo: 55, hi: 79, vel: [0.28, 0.35] },
      inst: { drums: 'acoustic', bass: 'electric_bass_finger', piano: 'rock_organ', guitar: 'overdriven_guitar', strings: 'string_ensemble_1', solo: 'overdriven_guitar' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 0, solo: 1 },
    },
    bluesShuffle: {
      name: 'Blues Shuffle', group: 'Blues', meter: 4, grid: 3, swing: 0.5, tempo: 110, flavor: 'blues',
      drums: { main: { ride: 'x.xx.xx.xx.x', snare: '...X.....X..', kick: 'x.....x.....', hhp: '...x.....x..' }, fill: 'jazz', crash: 0.6 },
      bass: { gen: 'pattern', main: 'R--3--5--6--', alt: '7--6--5--3--', run: true },
      piano: { gen: 'comp', pool: ['..x..x..x..x', '..x-.....x-.', 'x-.....x-...', '.....x.....x'], voicing: 'close', lo: 58, hi: 79, vel: [0.38, 0.52], legato: 0.7 },
      guitar: { gen: 'boogie', lo: 40 },
      strings: { gen: 'pad', voicing: 'close', lo: 55, hi: 76, vel: [0.3, 0.36] },
      inst: { drums: 'lm2', bass: 'electric_bass_finger', piano: 'acoustic_grand_piano', guitar: 'electric_guitar_clean', strings: 'drawbar_organ', solo: 'harmonica' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 0, solo: 1 },
    },
    slowBlues: {
      name: 'Slow Blues 12/8', group: 'Blues', meter: 4, grid: 3, swing: 0.5, tempo: 58, flavor: 'blues',
      drums: { main: { hhc: 'XooxooXooxoo', snare: '...X.....X..', kick: 'x.....x..x..' }, fill: 'jazz', crash: 0.6 },
      bass: { gen: 'pattern', main: 'R--3--5--6--', alt: '7--6--5--3--', run: true },
      piano: { gen: 'comp', pool: ['.xx.xx.xx.xx', '.xx.xx.xx...'], voicing: 'close', lo: 58, hi: 79, vel: [0.26, 0.34], legato: 0.7 },
      guitar: { gen: 'boogie', lo: 40 },
      strings: { gen: 'pad', voicing: 'close', lo: 55, hi: 76, vel: [0.3, 0.36] },
      inst: { drums: 'lm2', bass: 'electric_bass_finger', piano: 'acoustic_grand_piano', guitar: 'electric_guitar_clean', strings: 'drawbar_organ', solo: 'electric_guitar_clean' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 0, strings: 1, solo: 1 },
    },
    funk: {
      name: 'Funk', group: 'Soul & Funk', meter: 4, grid: 4, swing: 0.5, tempo: 100, flavor: 'blues',
      drums: { main: { kick: 'x..x..x...x..x..', snare: '....X..o.o..X..o', hhc: 'xoxoxoxoxoxox.xo', hho: '.............x..' }, fill: 'rock', crash: 0.5 },
      bass: { gen: 'pattern', main: 'R..R..8..RR.8.7.', alt: 'R..r..8.R..R.5.A' },
      piano: { gen: 'comp', pool: ['..x..x....x.x...', 'x..x...x..x..x..', '...x..x.x....x..'], voicing: 'rootless', lo: 55, hi: 76, vel: [0.42, 0.52], legato: 0.4 },
      guitar: { gen: 'strum', pattern: 'xmmxmmxmmxmxmmxm', voicing: 'top', lo: 60, vel: [0.45, 0.55] },
      strings: { gen: 'pad', voicing: 'rich', lo: 55, hi: 79, vel: [0.26, 0.32] },
      inst: { drums: 'acoustic', bass: 'electric_bass_finger', piano: 'electric_piano_1', guitar: 'electric_guitar_clean', strings: 'pad_2_warm', solo: 'tenor_sax' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 0, solo: 1 },
    },
    disco: {
      name: 'Disco', group: 'Soul & Funk', meter: 4, grid: 4, swing: 0.5, tempo: 118, flavor: 'pop',
      drums: { main: { kick: 'x...x...x...x...', snare: '....x.......x...', clap: '....x.......x...', hhc: 'x...x...x...x...', hho: '..x...x...x...x.' }, fill: 'rock', crash: 1 },
      bass: { gen: 'pattern', main: 'R-8-R-8-R-8-R-8-', alt: 'R-8-R-8-R-8-5-8-' },
      piano: { gen: 'comp', pool: ['..x...x...x...x.'], voicing: 'rootless', lo: 58, hi: 77, vel: [0.38, 0.46], legato: 0.5 },
      guitar: { gen: 'strum', pattern: 'mxmxmxmxmxmxmxmx', voicing: 'top', lo: 62, vel: [0.4, 0.5] },
      strings: { gen: 'pad', voicing: 'close', lo: 60, hi: 84, vel: [0.3, 0.38] },
      inst: { drums: 'lm2', bass: 'electric_bass_finger', piano: 'electric_piano_1', guitar: 'electric_guitar_clean', strings: 'string_ensemble_1', solo: 'alto_sax' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 1, solo: 1 },
    },
    rnb: {
      name: 'R&B / Neo Soul', group: 'Soul & Funk', meter: 4, grid: 4, swing: 0.58, tempo: 84, flavor: 'pop',
      drums: { main: { kick: 'x......x..x.....', snare: '....X..o....X...', hhc: 'x.x.x.x.x.x.x.x.' }, fill: 'rock', crash: 0.5, soft: true },
      bass: { gen: 'pattern', main: 'R------.R.5---A-', alt: 'R------.R-----5-' },
      piano: { gen: 'comp', pool: ['x-----x---------', 'x---------x-----', '......x---------', 'x-------------x-'], voicing: 'rich', lo: 52, hi: 77, vel: [0.38, 0.48], antic: true, legato: 1, strum: 10 },
      guitar: { gen: 'comp', pool: ['....x-......x-..'], voicing: 'rootless', lo: 60, hi: 76, vel: [0.26, 0.32], legato: 0.6 },
      strings: { gen: 'pad', voicing: 'rich', lo: 55, hi: 79, vel: [0.26, 0.32] },
      inst: { drums: 'lm2', bass: 'electric_bass_finger', piano: 'electric_piano_1', guitar: 'electric_guitar_clean', strings: 'pad_2_warm', solo: 'alto_sax' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 1, solo: 1 },
    },
    country: {
      name: 'Country Two-Beat', group: 'Country & Folk', meter: 4, grid: 4, swing: 0.5, tempo: 120, flavor: 'pop',
      drums: { main: { kick: 'x.......x.......', rim: '....x.......x...', hhc: 'x.x.x.x.x.x.x.x.' }, fill: 'rock', crash: 0.6, soft: true },
      bass: { gen: 'pattern', main: 'R-----..5-----..', alt: 'R-----..5---A-..' },
      piano: { gen: 'comp', pool: ['....x-......x-..'], voicing: 'triad', lo: 60, hi: 79, vel: [0.34, 0.42], legato: 0.6 },
      guitar: { gen: 'strum', pattern: 'B...D.U.b...D.U.', lo: 40, vel: [0.34, 0.44] },
      strings: { gen: 'pad', voicing: 'close', lo: 55, hi: 79, vel: [0.26, 0.32] },
      inst: { drums: 'lm2', bass: 'electric_bass_finger', piano: 'acoustic_grand_piano', guitar: 'acoustic_guitar_steel', strings: 'string_ensemble_1', solo: 'electric_guitar_clean' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 0, solo: 1 },
    },
    folkWaltz: {
      name: 'Folk Waltz', group: 'Country & Folk', meter: 3, grid: 4, swing: 0.5, tempo: 108, flavor: 'pop',
      drums: { main: { kick: 'x...........', snare: '....o...o...', hhc: 'x.x.x.x.x.x.' }, fill: 'soft', crash: 0.4, soft: true },
      bass: { gen: 'pattern', main: 'R-------5---', alt: 'R-------3---' },
      piano: { gen: 'comp', pool: ['....x-..x-..'], voicing: 'triad', lo: 55, hi: 74, vel: [0.3, 0.38], legato: 0.8 },
      guitar: { gen: 'strum', pattern: 'B...D.U.D.U.', lo: 40, vel: [0.32, 0.42] },
      strings: { gen: 'pad', voicing: 'close', lo: 55, hi: 79, vel: [0.26, 0.32] },
      inst: { drums: 'lm2', bass: 'acoustic_bass', piano: 'acoustic_grand_piano', guitar: 'acoustic_guitar_steel', strings: 'string_ensemble_1', solo: 'flute' },
      on: { drums: 1, bass: 1, piano: 0, guitar: 1, strings: 0, solo: 1 },
    },
    reggae: {
      name: 'Reggae One-Drop', group: 'World', meter: 4, grid: 4, swing: 0.56, tempo: 76, flavor: 'pop',
      drums: { main: { kick: '........X.......', rim: '........x.......', hhc: 'x.o.x.o.x.o.x.o.' }, fill: 'soft', crash: 0.3 },
      bass: { gen: 'pattern', main: 'R---..R-5-..3-R-', alt: 'R---..R-5---..5-' },
      piano: { gen: 'comp', pool: ['..x...x...x...x.'], voicing: 'triad', lo: 55, hi: 70, vel: [0.5, 0.6], legato: 0.35 },
      guitar: { gen: 'comp', pool: ['....x.......x...'], voicing: 'triad', lo: 60, hi: 74, vel: [0.55, 0.65], legato: 0.3, strum: 8 },
      strings: { gen: 'pad', voicing: 'close', lo: 55, hi: 79, vel: [0.26, 0.32] },
      inst: { drums: 'lm2', bass: 'electric_bass_finger', piano: 'drawbar_organ', guitar: 'electric_guitar_clean', strings: 'string_ensemble_1', solo: 'trumpet' },
      on: { drums: 1, bass: 1, piano: 1, guitar: 1, strings: 0, solo: 1 },
    },
  };

  // Instruments: soundfont file, General MIDI program, envelope, soloist range, level trim
  const INSTRUMENTS = {
    acoustic_grand_piano: { name: 'Grand Piano', gm: 0, rel: 0.35, range: [60, 86], trim: 1 },
    electric_piano_1: { name: 'Electric Piano', gm: 4, rel: 0.4, range: [60, 84], trim: 1.1 },
    drawbar_organ: { name: 'Drawbar Organ', gm: 16, rel: 0.08, range: [58, 84], trim: 0.7 },
    rock_organ: { name: 'Rock Organ', gm: 18, rel: 0.08, range: [58, 84], trim: 0.65 },
    vibraphone: { name: 'Vibraphone', gm: 11, rel: 0.9, range: [55, 84], trim: 1 },
    acoustic_bass: { name: 'Upright Bass', gm: 32, rel: 0.12, range: [28, 55], trim: 1.25 },
    electric_bass_finger: { name: 'Electric Bass', gm: 33, rel: 0.1, range: [28, 55], trim: 1.1 },
    synth_bass_1: { name: 'Synth Bass', gm: 38, rel: 0.08, range: [28, 55], trim: 0.8 },
    acoustic_guitar_nylon: { name: 'Nylon Guitar', gm: 24, rel: 0.3, range: [52, 81], trim: 1.15 },
    acoustic_guitar_steel: { name: 'Steel Guitar', gm: 25, rel: 0.3, range: [52, 81], trim: 1 },
    electric_guitar_jazz: { name: 'Jazz Guitar', gm: 26, rel: 0.2, range: [52, 81], trim: 1.15 },
    electric_guitar_clean: { name: 'Clean Electric', gm: 27, rel: 0.2, range: [52, 84], trim: 1 },
    overdriven_guitar: { name: 'Overdrive Guitar', gm: 29, rel: 0.15, range: [52, 84], trim: 0.85 },
    string_ensemble_1: { name: 'Strings', gm: 48, rel: 0.6, att: 0.25, range: [60, 88], trim: 0.85 },
    pad_2_warm: { name: 'Warm Pad', gm: 89, rel: 0.8, att: 0.3, range: [55, 84], trim: 0.7 },
    tenor_sax: { name: 'Tenor Sax', gm: 66, rel: 0.1, range: [50, 77], trim: 0.9 },
    alto_sax: { name: 'Alto Sax', gm: 65, rel: 0.1, range: [55, 81], trim: 0.9 },
    trumpet: { name: 'Trumpet', gm: 56, rel: 0.1, range: [57, 82], trim: 0.8 },
    trombone: { name: 'Trombone', gm: 57, rel: 0.1, range: [43, 70], trim: 0.9 },
    flute: { name: 'Flute', gm: 73, rel: 0.12, range: [62, 91], trim: 0.85 },
    clarinet: { name: 'Clarinet', gm: 71, rel: 0.1, range: [52, 86], trim: 0.9 },
    harmonica: { name: 'Harmonica', gm: 22, rel: 0.1, range: [60, 84], trim: 1 },
    lead_1_square: { name: 'Square Lead', gm: 80, rel: 0.08, range: [60, 88], trim: 0.45 },
  };

  const TRACK_INSTS = {
    bass: ['acoustic_bass', 'electric_bass_finger', 'synth_bass_1'],
    piano: ['acoustic_grand_piano', 'electric_piano_1', 'drawbar_organ', 'rock_organ', 'vibraphone', 'acoustic_guitar_nylon'],
    guitar: ['electric_guitar_jazz', 'electric_guitar_clean', 'acoustic_guitar_nylon', 'acoustic_guitar_steel', 'overdriven_guitar'],
    strings: ['string_ensemble_1', 'pad_2_warm', 'drawbar_organ', 'rock_organ'],
    solo: ['tenor_sax', 'alto_sax', 'trumpet', 'trombone', 'flute', 'clarinet', 'vibraphone', 'acoustic_grand_piano',
      'electric_piano_1', 'electric_guitar_jazz', 'electric_guitar_clean', 'overdriven_guitar', 'acoustic_guitar_nylon',
      'harmonica', 'drawbar_organ', 'lead_1_square'],
  };

  const KITS = { lm2: 'Studio Kit', acoustic: 'Acoustic Kit' };

  // Drum sounds: sample file per kit, General MIDI note for export
  const DRUMS = {
    kick: { f: 'lm2/kick.ogg', ac: 'acoustic/kick.mp3', gm: 36 },
    snare: { f: 'lm2/snare-m.ogg', ac: 'acoustic/snare.mp3', gm: 38 },
    rim: { f: 'lm2/stick-m.ogg', gm: 37 },
    clap: { f: 'lm2/clap.ogg', gm: 39 },
    hhc: { f: 'lm2/hhclosed.ogg', ac: 'acoustic/hihat.mp3', gm: 42 },
    hhp: { f: 'lm2/hhclosed-short.ogg', ac: 'acoustic/hihat.mp3', gm: 44 },
    hho: { f: 'lm2/hhopen.ogg', gm: 46 },
    ride: { f: 'lm2/ride.ogg', gm: 51 },
    crash: { f: 'lm2/crash.ogg', gm: 49 },
    tomH: { f: 'lm2/tom-h.ogg', ac: 'acoustic/tom1.mp3', gm: 50 },
    tomM: { f: 'lm2/tom-m.ogg', ac: 'acoustic/tom2.mp3', gm: 47 },
    tomL: { f: 'lm2/tom-l.ogg', ac: 'acoustic/tom3.mp3', gm: 45 },
    congaH: { f: 'lm2/conga-h.ogg', gm: 63 },
    congaL: { f: 'lm2/conga-l.ogg', gm: 64 },
    cowbell: { f: 'lm2/cowbell.ogg', gm: 56 },
    tamb: { f: 'lm2/tambourine.ogg', gm: 54 },
    cabasa: { f: 'lm2/cabasa.ogg', gm: 69 },
    click: { f: 'lm2/stick-h.ogg', gm: 37 },
  };
  const DRUM_TRIM = { kick: 1, snare: 0.8, rim: 0.7, clap: 0.6, hhc: 0.45, hhp: 0.4, hho: 0.4, ride: 0.42, crash: 0.5, tomH: 0.75, tomM: 0.75, tomL: 0.8, congaH: 0.45, congaL: 0.45, cowbell: 0.18, tamb: 0.35, cabasa: 0.3, click: 0.7 };

  BB.STYLES = STYLES;
  BB.INSTRUMENTS = INSTRUMENTS;
  BB.TRACK_INSTS = TRACK_INSTS;
  BB.KITS = KITS;
  BB.DRUMS = DRUMS;
  BB.DRUM_TRIM = DRUM_TRIM;
  BB.TRACKS = ['drums', 'bass', 'piano', 'guitar', 'strings', 'solo'];
  BB.TRACK_LABELS = { drums: 'Drums', bass: 'Bass', piano: 'Piano', guitar: 'Guitar', strings: 'Strings', solo: 'Soloist' };
  if (typeof module !== 'undefined') module.exports = BB;
})(typeof window !== 'undefined' ? window : globalThis);
