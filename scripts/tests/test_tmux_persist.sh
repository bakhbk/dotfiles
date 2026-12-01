#!/usr/bin/env bash
# Regression test: tmux sessions must survive a server restart (reboot == kill-server).
#   ./scripts/tests/test_tmux_persist.sh
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0; FAIL=0
check() { local name="$1" cond="$2"; if eval "$cond"; then echo "✅ $name"; PASS=$((PASS+1)); else echo "❌ $name"; FAIL=$((FAIL+1)); fi; }

if ! command -v tmux >/dev/null 2>&1; then echo "❌ tmux не установлен"; exit 1; fi

T=$(mktemp -d); SNAP="$T/snapshot.tsv"; SCRIPT="$REPO/tmux/tmux_persist.sh"
tx() { tmux -L persist-test "$@"; }
export TMUX_PERSIST_SERVER=persist-test TMUX_PERSIST_SNAPSHOT="$SNAP"
mkdir -p "$T/w1" "$T/w2"

tx kill-server >/dev/null 2>&1
tx new-session -d -s dev -c "$T/w1"
tx new-window -t dev -n docs -c "$T/w2"
tx split-window -t dev:docs -c "$T/w1"

check "save writes a snapshot"                 "bash '$SCRIPT' save && [[ -s '$SNAP' ]]"
check "snapshot keeps session and window names" "grep -q '^dev' '$SNAP' && grep -q 'docs' '$SNAP'"
check "snapshot keeps pane cwd"                "grep -q \"$T/w1\" '$SNAP' && grep -q \"$T/w2\" '$SNAP'"
check "snapshot keeps layout"                  "grep -qE '[0-9a-f]{4},[0-9]+x[0-9]+' '$SNAP'"

tx kill-server >/dev/null 2>&1
check "restore recreates the session"          "bash '$SCRIPT' restore && tx list-sessions | grep -q '^dev:'"
check "restore recreates the window"           "tx list-windows -t dev -F '#{window_name}' | grep -q '^docs$'"
check "restore recreates the pane count"       "[[ $(tx list-panes -t dev:docs | wc -l) -eq 2 ]]"
check "restore keeps pane cwd"                 "tx list-panes -t dev:docs -F '#{pane_current_path}' | grep -q \"$T/w1\""
check "restore is idempotent (no duplicates)"  "bash '$SCRIPT' restore; [[ $(tx list-windows -t dev | wc -l) -eq 2 ]]"
check "save keeps the snapshot when no server runs" "tx kill-server; bash '$SCRIPT' save; [[ -s '$SNAP' ]]"
check "serve restores sessions (autostart path)"   "tx kill-server; timeout 3 bash '$SCRIPT' serve >/dev/null 2>&1; tx list-sessions | grep -q '^dev:'"
TMUX_PERSIST_INTERVAL=2 bash "$SCRIPT" serve >/dev/null 2>&1 &
SERVE_PID=$!
sleep 4
SNAP_LINES=$(wc -l < "$SNAP")
check "serve snapshots every interval"             "[[ $SNAP_LINES -ge 3 ]]"
kill "$SERVE_PID" 2>/dev/null
check "autostart unit runs serve"                  "bash '$REPO/installers/install_tmux_persist.sh' --print | grep -q 'serve'"

tx kill-server >/dev/null 2>&1
rm -rf "$T"
echo "pass=$PASS fail=$FAIL"
[[ $FAIL -eq 0 ]]
