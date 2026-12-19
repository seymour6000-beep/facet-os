# Vertex Browser — draft release notes (NOT released)

Greg asked (Dec 19, 2026) for a web browser in the current Vertex 2 look that can get
everything from Chrome, and said **not to release it until he says**. Nothing from this
branch goes to `main`, and no version number is set, until then. At release, these notes
move into CHANGELOG.md under the next MINOR version.

## (next version) — Vertex Browser
- **Vertex Browser**, a web browser in the Vertex 2 look: tabs in a cut-corner title bar, an address bar that searches too, a bookmarks bar, and Vertex's own new tab page on the Ridgeline background with your most visited sites. It runs on Chromium (Qt WebEngine), so websites work like they do in Chrome. Find it in the start menu by typing "browser", "web" or "Vertex Browser".
- **Bring everything from Chrome** in one go: bookmarks and the bookmarks bar, saved passwords, sign-ins (so you stay signed in to websites), history and most visited sites, the tabs you had open, your search engine and search shortcuts, "never save a password here" sites, and your extensions. Chrome keeps its own copy. Do it again any time to top up; nothing is doubled. It's on the new tab page, in the menu and in Settings.
- **Passwords** live in your PC's keyring, never in a file. Vertex Browser offers to save new ones when you sign in, and to fill saved ones in ("Sign in with a saved password?" or the key in the address bar). See, copy or delete them on the Passwords page.
- **Extensions from Chrome** come across and run here too (a preview in the web engine; the odd extension may only partly work). The puzzle button in the toolbar lists them.
- Everything you'd expect: private windows, downloads with a pop-out list, find on page, zoom, full screen video, save page as PDF, history, a bookmark manager, a right-click menu in the Vertex style, permissions asked with a Vertex pop-in, and your tabs come back next time (they only load when you click them).
- Keyboard: the same shortcuts as Chrome (Ctrl+T, Ctrl+W, Ctrl+Shift+T, Ctrl+L, Ctrl+Tab, Ctrl+1–9, Ctrl+D, Ctrl+H, Ctrl+J, Ctrl+F, Ctrl+Shift+N, Ctrl+ +/−/0, F11…). Middle-click scrolling works like in Vertex's Chrome.
- Settings > Default browser makes it open the links you click in other apps. Chrome stays installed and pinned as before.
- Stays in Chrome: Google sync, payment cards, and protected video (Netflix, Disney+, Prime Video, Spotify's web player need Chrome's Widevine).
- This update needs one restart (it adds the web engine).
