#!/usr/bin/env bash
# Regression test: flutter's CocoaPods check is literally `which pod`.
# Every fresh (non-login) zsh/bash session must have /opt/homebrew/bin on PATH,
# otherwise `flutter run` dies with "CocoaPods not installed or not in valid state."
#   ./scripts/tests/test_pod_path.sh
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0; FAIL=0
check() { local name="$1" cond="$2"; if eval "$cond"; then echo "✅ $name"; PASS=$((PASS+1)); else echo "❌ $name"; FAIL=$((FAIL+1)); fi; }

[[ "$(uname)" != "Darwin" ]] && { echo "macOS-only test — skipping"; exit 0; }

T=$(mktemp -d)
cp "$REPO/shell/zshenv" "$T/.zshenv"
cp "$REPO/shell/.bashrc" "$T/.bashrc"

check "install.sh puts zshenv at ~/.zshenv" "grep -q 'zshenv.*~/.zshenv\|shell/zshenv' $REPO/install.sh"
check "fresh zsh finds pod"   "env -i HOME=$T zsh -c 'command -v pod' >/dev/null"
check "fresh bash finds pod"  "env -i HOME=$T bash -c 'source ~/.bashrc; command -v pod' >/dev/null"
check "zsh pod version is parseable by flutter" "env -i HOME=$T zsh -c 'pod --version' 2>/dev/null | grep -qE '^[0-9]+(\.[0-9]+)*$'"
check "PATH has no empty homebrew entry" "env -i HOME=$T zsh -c 'echo \$PATH' | grep -q '/opt/homebrew/bin'"

rm -rf "$T"
echo; echo "Passed: $PASS, Failed: $FAIL"
[[ $FAIL -eq 0 ]]
