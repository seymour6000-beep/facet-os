#!/usr/bin/env bash
# Shared helpers for Facet's session scripts. Source this file; don't run it.

FACET_STATE="${XDG_STATE_HOME:-$HOME/.local/state}/facet"
mkdir -p "$FACET_STATE"

facet_log() { printf '[facet] %s\n' "$*" >&2; }

# Wait (up to $1 seconds, default 30) for plasmashell to appear on the session bus.
facet_wait_plasma() {
    local i limit="${1:-30}"
    # 3.0: in an Alloy-on-Niri session there is no Plasma: don't wait for it.
    [ "${VERTEX_COMPOSITOR:-}" = niri ] && return 1
    for ((i = 0; i < limit * 2; i++)); do
        if busctl --user status org.kde.plasmashell >/dev/null 2>&1; then return 0; fi
        sleep 0.5
    done
    return 1
}

# Run a Plasma desktop script (the same API as "Desktop Shell Scripting Console").
facet_plasma_script() {
    busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s "$1"
}

facet_notify() {
    command -v notify-send >/dev/null && notify-send -a "Aphelion" -i facet "$1" "${2:-}" || true
}
