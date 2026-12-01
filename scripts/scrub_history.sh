#!/usr/bin/env bash
# Rewrite history so nothing employer- or machine-specific survives a public push.
# Rules live outside the repo: ~/.config/dotfiles/scrub-rules.txt, lines "old==>new".
#   ./scripts/scrub_history.sh --list    # show offending files in history
#   ./scripts/scrub_history.sh           # git-filter-repo (destructive; run on a clone)
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RULES="${SCRUB_RULES:-$HOME/.config/dotfiles/scrub-rules.txt}"

tokens() { cut -d'=' -f1 "$RULES" | sed '/^$/d'; }

history_hits() {
  local t r
  while IFS= read -r t; do
    for r in $(git -C "$REPO" rev-list HEAD); do
      git -C "$REPO" grep -lF "$t" "$r" 2>/dev/null
    done
  done <<< "$(tokens)" | sort -u
}

if [[ "${1:-}" == "--list" ]]; then
  hits="$(history_hits)"
  [[ -z "$hits" ]] && { echo "✅ история чиста"; exit 0; }
  echo "⚠️  чувствительные строки в истории:"; echo "$hits"
  exit 1
fi

if ! command -v git-filter-repo >/dev/null 2>&1; then
  echo "❌ нужен git-filter-repo: pip install git-filter-repo" >&2; exit 1
fi
if [[ ! -s "$RULES" ]]; then
  echo "❌ нет правил в $RULES (строки 'old==>new')" >&2; exit 1
fi

git -C "$REPO" filter-repo --replace-text "$RULES" --force
echo "✅ история переписана. Проверка: ./scripts/tests/test_public_hygiene.sh --history"
