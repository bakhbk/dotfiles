#!/usr/bin/env bash
# Contract test: nothing employer- or machine-specific may reach a public repo.
# Patterns use character classes so this file never matches itself.
#   ./scripts/tests/test_public_hygiene.sh [--history]
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO" || exit 1
PASS=0; FAIL=0

BRAND='k[r]\.digital|k[r][-_][a-z]|Naza[r]ov|w[o]rk/[A-Z]{2}'
LOCAL='192[.]168[.][0-9]+|10[.]0[.][0-9]+|/(Users|home)/[a-z]/'

check() { local name="$1" hits; hits="$("${2:?}")"; if [[ -z "$hits" ]]; then echo "✅ $name"; PASS=$((PASS+1)); else echo "❌ $name"; printf '%s\n' "$hits" | head -5; FAIL=$((FAIL+1)); fi; }
scan() { git grep -lE "$1" "${2:-}" 2>/dev/null | grep -v test_public_hygiene; }
tree_brand() { scan "$BRAND"; }
tree_local() { scan "$LOCAL"; }
bad_emails() { git grep -hoE '[A-Za-z0-9._-]+@[A-Za-z0-9._-]+' | sort -u | grep -vE 'example|noreply'; }
junk_files() { git ls-files | grep -E 'DS_Store|\.bak'; }
env_gap() { grep -L AIGENT_LOCAL_PROVIDER shell/zsh_tools shell/bash_tools; }
history_brand() {
  local r
  for r in $(git rev-list HEAD); do scan "$BRAND" "$r"; done | sort -u
}

check "no employer brand tokens in the tree" tree_brand
check "no LAN IPs or personal home paths" tree_local
check "every email is a placeholder" bad_emails
check "no tracked .DS_Store or backups" junk_files
check "ai shortcut reads provider from env" env_gap
if [[ "${1:-}" == "--history" ]]; then
  check "history is clean (else: scripts/scrub_history.sh)" history_brand
fi

echo "pass=$PASS fail=$FAIL"
[[ $FAIL -eq 0 ]]
