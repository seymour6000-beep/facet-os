#!/usr/bin/env bash
# 6.0: Alloy Core under the real systemd, run INSIDE the built image started with its own
# init (see build.yml). Crashes, getting stuck, falling back to the separate helpers, and
# the switch in Settings.
set -u
fail=0
bad() { echo "SMOKE FAIL: $*"; fail=1; }
for _ in $(seq 1 60); do systemctl is-system-running 2>/dev/null | grep -qE "running|degraded" && break; sleep 1; done
useradd -m coretest 2>/dev/null; id coretest || exit 1
loginctl enable-linger coretest
U="$(id -u coretest)"
for _ in $(seq 1 30); do [ -S "/run/user/$U/bus" ] && break; sleep 1; done
as() { runuser -u coretest -- env HOME=/home/coretest XDG_RUNTIME_DIR="/run/user/$U" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$U/bus" VERTEX_COMPOSITOR=niri "$@"; }
sc() { as systemctl --user "$@"; }
active() { [ "$(sc is-active "$1")" = active ]; }
soon() { local n="$1"; shift; for _ in $(seq 1 "$n"); do "$@" && return 0; sleep 1; done; return 1; }
ping() { as alloy-core ping; }
pid() { sc show -p MainPID --value alloy-core.service; }
timers() { active facet-mail-check.timer && active facet-report.timer && active facet-auto-restart.timer; }
no_timers() { ! active facet-mail-check.timer && ! active facet-report.timer && ! active facet-auto-restart.timer; }
sc set-environment VERTEX_COMPOSITOR=niri

echo "== before: the timers run on their own"; soon 10 timers || bad "the timers aren't on at sign-in: $(sc list-timers --all --no-pager)"
echo "== what Vertex Core kept moves over (2.6)"; H=/home/coretest
as mkdir -p $H/.local/share/vertex/saves/270880/202612290101 $H/.local/state/vertex-core/undo
as sh -c "echo save > $H/.local/share/vertex/saves/270880/202612290101/0.tar.gz; echo undo > $H/.local/state/vertex-core/undo/old"
echo "== starts"; sc start alloy-core.service || bad "Core didn't start"
ping || bad "Core doesn't answer"
[ "$(cat $H/.local/share/alloy/saves/270880/202612290101/0.tar.gz)" = save ] && [ "$(cat $H/.local/share/vertex/saves/270880/202612290101/0.tar.gz)" = save ] || bad "the save copies didn't move over"
[ "$(cat $H/.local/state/alloy-core/undo/old)" = undo ] && [ -L $H/.local/state/vertex-core ] || bad "the undo points didn't move over"
as rm -f $H/.local/state/alloy-core/undo/old
as vertex-core ping || bad "the phone's old button name doesn't work"
no_timers || bad "the old timers still run beside Core"
echo "== crashes once"; a="$(pid)"; kill -9 "$a"; soon 15 ping || bad "Core didn't come back after a crash"
[ "$(pid)" != "$a" ] || bad "same process?"; soon 5 no_timers || bad "timers left on after Core came back"
echo "== gets stuck"; a="$(pid)"; kill -STOP "$a"; stuck() { [ "$(pid)" != "$a" ] && ping; }
soon 60 stuck || bad "a stuck Core wasn't started again"
echo "== keeps crashing"
for _ in $(seq 1 12); do p="$(pid)"; [ "$p" != 0 ] && kill -9 "$p" 2>/dev/null; sleep 3; done
soon 20 active alloy-core-fallback.service || bad "nothing took over: $(sc status alloy-core.service --no-pager | head -20)"
soon 10 timers || bad "the timers didn't come back"
[ "$(as facet-core status)" = stopped ] || bad "status says $(as facet-core status)"
echo "== the switch"
as facet-core on || bad "couldn't switch it on again"; ping || bad "Core isn't back"
soon 5 no_timers || bad "timers still on"; active alloy-core-fallback.service && bad "the separate helpers still run"
as facet-core off; ping && bad "off, but it still answers"; soon 10 timers || bad "off, but no timers"
[ "$(as facet-core status)" = off ] || bad "status says $(as facet-core status)"
as facet-core on; [ "$(as facet-core status)" = on ] || bad "status says $(as facet-core status)"
echo "== signing out"; sc stop alloy-core.service; soon 5 timers || bad "stopped, and no timers"
echo "== the wallet opens with the sign-in password (6.0.1)"
echo 'coretest:Tr0ub4dor-vertex' | chpasswd
python3 /t/pam_signin.py greetd coretest 'wrong-one' > /tmp/bad.txt 2>&1 && bad "a wrong password was let in"
python3 /t/pam_signin.py greetd coretest 'Tr0ub4dor-vertex' > /tmp/pam.env 2> /tmp/pam.err &
soon 20 grep -q '^READY' /tmp/pam.env || bad "signing in didn't work: $(cat /tmp/pam.env /tmp/pam.err)"
cat /tmp/pam.err; sock="$(sed -n 's/^PAM_KWALLET5_LOGIN=//p' /tmp/pam.env)"; echo "wallet socket: $sock"
[ -n "$sock" ] || bad "the sign-in didn't start the wallet"
sc set-environment QT_QPA_PLATFORM=offscreen             # (there's no screen here for the wallet's programs)
as env QT_QPA_PLATFORM=offscreen PAM_KWALLET5_LOGIN="$sock" timeout 10 /usr/libexec/pam_kwallet_init
sleep 3; as busctl --user list --no-pager 2>/dev/null | grep -iE "wallet|secret|keyring"
for c in $(as busctl --user tree --list org.freedesktop.secrets 2>/dev/null | grep "/collection/[^/]*$"); do echo "$c locked: $(as busctl --user get-property org.freedesktop.secrets "$c" org.freedesktop.Secret.Collection Locked 2>&1)"; done
ls -la /home/coretest/.local/share/kwalletd 2>&1
# open it as Chrome does: a number of 0 or more means it opened without asking; a wallet
# that asks for its password waits for an answer nobody gives
opens() { as timeout 15 busctl --user --timeout=12 call org.kde.kwalletd6 /modules/kwalletd6 org.kde.KWallet open sxs kdewallet 0 "Alloy test" > /tmp/opens 2>&1; grep -qE "^i [0-9]+$" /tmp/opens; }
locked() { as busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/collection/kdewallet org.freedesktop.Secret.Collection Locked; }
[ "$(locked)" = "b false" ] || bad "the wallet is still locked: $(locked 2>&1)"
opens || { bad "the wallet asked, or didn't open: $(cat /tmp/opens)"; journalctl --no-pager -t python3 -t ksecretd -t kwalletd6 | tail -30; pgrep -au coretest; }
echo "opened: $(cat /tmp/opens)"
# the other way round: without the sign-in's help it does ask (so the check above means something)
pkill -u coretest ksecretd; pkill -u coretest kwalletd6; sleep 2
opens && bad "it opens without a password too, so this test proves nothing"
echo "without the sign-in: $(cat /tmp/opens)"
echo "== and when the desktop was loaded before the password (1.2)"
pkill -u coretest ksecretd; pkill -u coretest kwalletd6; sleep 2; rm -f "/run/user/$U/kwallet5.socket"
echo 'Tr0ub4dor-vertex' | as env QT_QPA_PLATFORM=offscreen timeout 20 /usr/libexec/facet/wallet-open.py || bad "wallet-open gave up"
sleep 3; [ "$(locked)" = "b false" ] && opens || { bad "wallet-open didn't open the wallet: $(locked 2>&1) $(cat /tmp/opens)"; journalctl --no-pager -t python3 -t ksecretd -t kwalletd6 -t pam_kwallet_init | tail -20; }
[ "$fail" = 0 ] && echo "WALLET-OK"
echo "== whose desktop loads while the PC starts (1.2)"
systemctl cat greetd.service | grep -q "greetd-setup" || bad "greetd doesn't run greetd-setup"
cp /etc/greetd/config.toml /tmp/greetd-before; mkdir -p /var/lib/vertex-greeter /var/lib/vertex/accent /home/coretest/.local/state/facet
echo coretest > /var/lib/vertex-greeter/last-user; echo vertex > /home/coretest/.local/state/facet/desktop
people="$(awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/' /etc/passwd | wc -l)"; echo "accounts here: $people"
/usr/libexec/facet/greetd-setup; tail -n 4 /etc/greetd/config.toml; ls -Z /etc/greetd/config.toml
[ "$people" != 1 ] || grep -qx 'user = "coretest"' /etc/greetd/config.toml || bad "greetd-setup didn't pick the only account"
rm -f /var/lib/vertex-greeter/last-user; /usr/libexec/facet/greetd-setup; cmp /etc/greetd/config.toml /tmp/greetd-before || bad "greetd's settings didn't go back"
echo "== the equalizer changes the sound (6.1)"
sc start pipewire.socket pipewire-pulse.socket pipewire.service wireplumber.service pipewire-pulse.service 2>&1; sleep 4
as pactl load-module module-null-sink sink_name=test_speakers; sleep 1; as pactl set-default-sink test_speakers; sleep 1
as sh -c '/usr/libexec/facet/eq.py run > /tmp/eqrun.log 2>&1' & sleep 2
as env PYTHONDONTWRITEBYTECODE=1 timeout 360 python3 /t/eq_sound.py || { bad "the equalizer doesn't sound right"; cat /tmp/eqrun.log; as wpctl status; }
[ "$fail" = 0 ] && echo "SMOKE OK: Alloy Core under systemd" || { echo "== log"; journalctl --no-pager _UID="$U" | tail -80; }
exit $fail
