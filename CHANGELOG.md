# Facet OS changelog

Version numbers: MAJOR.MINOR.PATCH — new features raise MINOR, fixes raise PATCH.
Your PC shows its version in the control deck (under your name).

## 1.0.3 — December 14, 2026
- No more name/PIN setup screen when you first sign in. The lock screen still asks for your password/PIN.
- The "Bazzite Portal" window no longer pops up every time you sign in (it's still in the app launcher if you want it).

## 1.0.2 — December 14, 2026
- Clock no longer jumps after switching between Windows and Facet (when Windows is on the PC, the hardware clock is kept in local time, like Windows does).
- New network installer USB: it downloads Facet OS over your internet while installing, so it barely reads the USB stick (fixes "input/output error" during install on sticks with a worn spot).
- Everyday apps (photo viewer, PDF reader, calculator, video player and tools) are downloaded on first start; each app installs on its own so one problem can't block the rest.

## 1.0.1 — December 13, 2026
Priority update.
- The screen never dims or turns off by itself, and the PC never goes to sleep on its own.
- No more automatic lock after 10 minutes idle. Your PIN is still asked at sign-in and after sleep.
- You can still change this in Advanced settings → Power Management.

## 1.0.0 — December 13, 2026
First release.
- Facet glass desktop: rail, top bar, launcher (Meta+Space), control deck.
- Name + 4-digit PIN setup; lock screen unlocks on the 4th digit; automatic sign-in.
- Every screen size: native resolution, fastest refresh, correct scaling, HDR switch.
- Gaming: Steam/Proton (DirectX 9-12), Heroic, Lutris, Bottles, ProtonUp-Qt, `facet-game`.
- Security: firewall, ClamAV virus scanner with weekly scans, hardening, auto-lock.
- Everyday apps: Chrome, Discord, VLC, LibreOffice, OBS.
- Facet OS installer USB (built with Titanoboa).
