# BandBox in Vertex OS (2.0.0)

Greg's backing-band app (type chords, pick a style, a band plays along), built into Vertex.
Started from the `facet-bandbox` launcher, which runs it on the Electron runtime in
`/usr/lib/vertex/electron`. Inside Vertex it uses the system colours and the 2.0 cut corners.

The instrument and drum sounds are not stored here. `build_files/fetch-bandbox-sounds.py`
downloads them at build time, from the pinned sources listed in `build_files/bandbox-sounds.txt`,
and checks each file's SHA-256 before it is used.
- FluidR3 GM soundfont (MIT licence), from gleitz/midi-js-soundfonts
- LinnDrum LM-2 samples (public domain), from smpldsnds/drum-machines; the acoustic kit is from Tonejs/audio
