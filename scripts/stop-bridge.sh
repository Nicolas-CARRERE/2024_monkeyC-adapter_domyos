#!/usr/bin/env bash
set -euo pipefail

PIDFILE="${DOMYOS_BRIDGE_PIDFILE:-$HOME/.domyos-bridge.pid}"

if [ ! -f "$PIDFILE" ]; then
    echo "No bridge PID file at $PIDFILE" >&2
    exit 1
fi

PID="$(cat "$PIDFILE")"
kill -INT "$PID" 2>/dev/null || true
rm -f "$PIDFILE"
echo "Stop requested for PID $PID"
