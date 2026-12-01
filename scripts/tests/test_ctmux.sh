#!/usr/bin/env bash
# Regression test for ctmux: a project session must be built with plain tmux
# (no external session manager): one pane per folder, cwd = that folder, and the
# command runs in every pane.
#   ./scripts/tests/test_ctmux.sh
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0; FAIL=0
check() { local name="$1" cond="$2"; if eval "$cond"; then echo "✅ $name"; PASS=$((PASS+1)); else echo "❌ $name"; FAIL=$((FAIL+1)); fi; }
wait_for() { local n=0; while [[ $n -lt 5 ]]; do eval "$1" && return 0; sleep 1; n=$((n + 1)); done; return 1; }

if ! command -v tmux >/dev/null 2>&1; then echo "❌ tmux не установлен"; exit 1; fi
SERVER="ctmux-test"
export TMUX_SERVER="$SERVER"
tx() { tmux -L "$SERVER" "$@"; }
source "$REPO/tmux/create_tmux_session.sh"

T=$(mktemp -d); PROJ="$T/proj"; mkdir -p "$PROJ/api" "$PROJ/web"
pane_count() { tx list-panes -t proj | wc -l | tr -d ' '; }
run_ctmux() {
  cd "$PROJ" || return 1
  ctmux "$@"
  cd "$T" || return 1
}
markers_exist() { [[ -f "$PROJ/api/marker" && -f "$PROJ/web/marker" ]]; }

tx kill-server >/dev/null 2>&1
check "ctmux creates a session named after the project" "run_ctmux touch marker && tx list-sessions | grep -q '^proj:'"
check "one pane per folder"                            "run_ctmux && [[ \$(pane_count) -eq 2 ]]"
check "panes cd into the folders"                      "tx list-panes -t proj -F '#{pane_current_path}' | grep -q \"$PROJ/api\" && tx list-panes -t proj -F '#{pane_current_path}' | grep -q \"$PROJ/web\""
check "command runs in every pane"                     "wait_for markers_exist"
check "re-run does not duplicate panes"                "run_ctmux && [[ \$(pane_count) -eq 2 ]]"

tx kill-server >/dev/null 2>&1
check "explicit folders override the scan"             "run_ctmux api && [[ \$(pane_count) -eq 1 ]]"

tx kill-server >/dev/null 2>&1
mkdir -p "$PROJ/my app"
check "folders with spaces work"                       "run_ctmux 'my app' && tx list-panes -t proj -F '#{pane_current_path}' | grep -q \"$PROJ/my app\""
check "no tmuxp dependency"                            "! grep -q 'tmuxp' \"$REPO/tmux/create_tmux_session.sh\""

tx kill-server >/dev/null 2>&1
rm -rf "$T"
echo "pass=$PASS fail=$FAIL"
[[ $FAIL -eq 0 ]]
