#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/bridge/.build/release/DomyosBridge"

if [ ! -x "$BIN" ]; then
    echo "Building the release bridge..."
    (cd "$ROOT/bridge" && swift build -c release)
fi

PIDFILE="${DOMYOS_BRIDGE_PIDFILE:-$HOME/.domyos-bridge.pid}"
LOGFILE="${DOMYOS_BRIDGE_LOG:-$HOME/Library/Logs/DomyosBridge.log}"
mkdir -p "$(dirname "$LOGFILE")"

if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    echo "Bridge already running (PID $(cat "$PIDFILE")). Use scripts/stop-bridge.sh." >&2
    exit 1
fi

nohup "$BIN" "$@" >>"$LOGFILE" 2>&1 &
echo $! >"$PIDFILE"
echo "Bridge started (PID $(cat "$PIDFILE")). Log: $LOGFILE"
