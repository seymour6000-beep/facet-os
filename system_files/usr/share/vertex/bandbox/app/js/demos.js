// BandBox — built-in example songs (standard practice progressions)
(function (root) {
  const BB = (root.BB = root.BB || {});
  const s = (str) => str.split('|').map((x) => x.trim());
  BB.DEMOS = [
    { title: 'Jazz Blues in F', style: 'jazzSwing', tempo: 140, key: 'F', bars: s('F7|Bb7|F7|Cm7 F7|Bb7|Bdim7|F7|Am7 D7|Gm7|C7|F7 D7|Gm7 C7') },
    { title: 'ii-V-I Workout', style: 'jazzSwing', tempo: 160, key: 'C', bars: s('Dm7|G7|Cmaj7|Cmaj7|Cm7|F7|Bbmaj7|Bbmaj7|Bbm7|Eb7|Abmaj7|Abmaj7|Abm7|Db7|Gbmaj7|Gbmaj7|F#m7|B7|Emaj7|Emaj7|Em7|A7|Dmaj7|Dmaj7|Dm7|G7|Cmaj7|Cmaj7') },
    { title: 'Rhythm Changes in Bb', style: 'bebop', tempo: 220, key: 'Bb', bars: s('Bb6 G7|Cm7 F7|Dm7 G7|Cm7 F7|Fm7 Bb7|Ebmaj7 Ab7|Dm7 G7|Cm7 F7|Bb6 G7|Cm7 F7|Dm7 G7|Cm7 F7|Fm7 Bb7|Ebmaj7 Ab7|Cm7 F7|Bb6|D7|D7|G7|G7|C7|C7|F7|F7|Bb6 G7|Cm7 F7|Dm7 G7|Cm7 F7|Fm7 Bb7|Ebmaj7 Ab7|Cm7 F7|Bb6') },
    { title: 'Minor Bossa', style: 'bossa', tempo: 132, key: 'Cm', bars: s('Cm7|Cm7|Fm7|Fm7|Dm7b5|G7b9|Cm7|G7b9|Cm7|Cm7|Fm7|Fm7|Dm7b5|G7b9|Cm6|Cm6') },
    { title: 'Ballad in C', style: 'jazzBallad', tempo: 64, key: 'C', bars: s('Cmaj7 A7|Dm7 G7|Em7 A7|Dm7 G7|Cmaj7 C7|Fmaj7 Fm6|Em7 A7|Dm7 G7') },
    { title: 'Jazz Waltz in F', style: 'jazzWaltz', tempo: 150, key: 'F', bars: s('Fmaj7|Fmaj7|Gm7|C7|Am7|D7|Gm7|C7|Fmaj7|F7|Bbmaj7|Bbm6|Am7|D7|Gm7 C7|Fmaj7') },
    { title: 'Salsa Montuno', style: 'salsa', tempo: 180, key: 'C', bars: s('C|G7|G7|C|C|G7|G7|C') },
    { title: 'Pop Ballad in C', style: 'popBallad', tempo: 72, key: 'C', bars: s('C|G/B|Am|F|C|G|F|G|Am|F|C|G|Am|F|G|G') },
    { title: 'Pop Rock in G', style: 'popRock', tempo: 122, key: 'G', bars: s('G|D|Em|C|G|D|C|C|Em|C|G|D|Em|C|D|D') },
    { title: 'Hard Rock in E', style: 'hardRock', tempo: 132, key: 'E', bars: s('E5|E5|G5 A5|E5|E5|E5|D5 C5|D5') },
    { title: 'Blues Shuffle in A', style: 'bluesShuffle', tempo: 112, key: 'A', bars: s('A7|D7|A7|A7|D7|D7|A7|A7|E7|D7|A7|E7') },
    { title: 'Slow Blues in G', style: 'slowBlues', tempo: 58, key: 'G', bars: s('G7|C7|G7|G7|C7|C7|G7|E7|Am7|D7|G7 E7|Am7 D7') },
    { title: 'Funk Vamp in E', style: 'funk', tempo: 100, key: 'Em', bars: s('Em7|Em7|A7|A7|Em7|Em7|A7|A7|Cmaj7|B7|Em7|Em7') },
    { title: 'Disco Nights', style: 'disco', tempo: 118, key: 'Am', bars: s('Am7|D9|Am7|D9|Fmaj7|E7|Am7|E7') },
    { title: 'Neo Soul Groove', style: 'rnb', tempo: 82, key: 'Eb', bars: s('Ebmaj9|Dm7|Cm9|F13|Ebmaj9|Dm7|Cm9|Bb6') },
    { title: 'Country Road in G', style: 'country', tempo: 120, key: 'G', bars: s('G|G|C|G|G|G|D|D|G|G|C|C|G|D|G|G') },
    { title: 'Folk Waltz in D', style: 'folkWaltz', tempo: 108, key: 'D', bars: s('D|D|G|D|D|Bm|E7|A7|D|D|G|D|Bm|A7|D|D') },
    { title: 'Reggae Groove', style: 'reggae', tempo: 76, key: 'Am', bars: s('Am|G|F|G|Am|G|F|E7') },
  ];
  if (typeof module !== 'undefined') module.exports = BB;
})(typeof window !== 'undefined' ? window : globalThis);
