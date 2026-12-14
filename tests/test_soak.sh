#!/usr/bin/env bash
# Stress tests: two logins at once, random crash/restart cycles, first-boot retries.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; SF="$ROOT/system_files"
T="$(mktemp -d)"; FAKE="$T/bin"; mkdir -p "$FAKE"; LOG="$T/log"; : > "$LOG"
pass=0; fail=0
check() { if eval "$2"; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1"; fi; }
[ -e /usr/libexec/facet ] || { ln -s "$SF/usr/libexec/facet" /usr/libexec/facet; LINKED=1; }
for c in busctl notify-send kwriteconfig6 plasma-apply-colorscheme plasma-apply-wallpaperimage xdg-settings flatpak kscreen-doctor; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$FAKE/$c"; chmod +x "$FAKE/$c"; done
printf '#!/usr/bin/env bash\necho "{\\"outputs\\":[]}"\n' > "$FAKE/kscreen-doctor"
# qs: records how many copies run at once; lives a random short time; random exit code
cat > "$FAKE/qs" <<EOF2
#!/usr/bin/env bash
echo start >> "$T/runs"
n=\$(ls "$T"/alive.* 2>/dev/null | wc -l); [ "\$n" -ge 1 ] && echo overlap >> "$T/overlap"
touch "$T/alive.\$\$"; sleep 0.\$((RANDOM % 4 + 1)); rm -f "$T/alive.\$\$"
r=\$((RANDOM % 5)); [ -f "$T/stop" ] && exit 0; [ \$r = 0 ] && exit 0; exit 1
EOF2
chmod +x "$FAKE/qs"
export PATH="$FAKE:$SF/usr/bin:$PATH" HOME="$T/home" XDG_STATE_HOME="$T/home/.local/state"; mkdir -p "$HOME"

echo "two logins at the same moment"
facet-session & a=$!; facet-session & b=$!; wait $a $b
check "never two desktops at once" '[ ! -f "$T/overlap" ]'

echo "40 random crash/restart sessions"
for i in $(seq 40); do timeout 30 facet-session >/dev/null 2>&1; done
check "never overlapped across 40 sessions" '[ ! -f "$T/overlap" ]'
check "always ended (clean exit or gave up after 3 crashes)" '[ "$(wc -l < "$T/runs")" -ge 40 ]'
sleep 5
check "no leftover background helpers" '! pgrep -f "facet-session" >/dev/null'

echo "first boot with flaky internet (30 tries)"
mkdir -p /usr/share/facet; had=0; [ -f /usr/share/facet/image-ref ] && had=1
echo "ghcr.io/me/facet-os:stable" > /usr/share/facet/image-ref
cat > "$FAKE/bootc" <<'EOF2'
#!/usr/bin/env bash
[ "$1" = status ] && echo '{"status":{"booted":{"image":{"image":{"image":"ghcr.io/me/facet-os:stable","transport":"containers-storage"}}}}}'
[ "$1" = switch ] && [ $((RANDOM % 3)) = 0 ] && exit 1; exit 0
EOF2
cat > "$FAKE/flatpak" <<EOF2
#!/usr/bin/env bash
case "\$1" in info) app="\${@: -1}"; [ -f "$T/inst-\$app" ];; remote-add) exit 0;;
install) [ \$((RANDOM % 2)) = 0 ] && exit 1; for a in "\$@"; do case "\$a" in *.*.*) touch "$T/inst-\$a";; esac; done;; esac
EOF2
chmod +x "$FAKE/bootc" "$FAKE/flatpak"
rm -rf /var/lib/facet; tries=0
while [ ! -f /var/lib/facet/firstboot-done ] && [ $tries -lt 30 ]; do /usr/libexec/facet/firstboot >/dev/null 2>&1; tries=$((tries+1)); done
check "eventually finishes ($tries tries)" '[ -f /var/lib/facet/firstboot-done ]'
check "Chrome and all extras installed" '[ "$(ls $T/inst-* | wc -l)" = 18 ]'
check "switched to online image" '[ -f /var/lib/facet/tracking ]'
rm -rf /var/lib/facet; [ $had = 0 ] && rm -f /usr/share/facet/image-ref
[ "${LINKED:-0}" = 1 ] && rm -f /usr/libexec/facet
rm -rf "$T"
echo "soak: $pass passed, $fail failed"; [ $fail = 0 ]
