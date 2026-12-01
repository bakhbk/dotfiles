#!/usr/bin/env bash
# Regression test for the layered git identity setup.
#   ./scripts/tests/test_git_identity.sh
#
# Uses an isolated GIT_CONFIG (a temp file) and fixture identities, so it never
# touches the real ~/.gitconfig and contains no personal data.

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PROFILE_SCRIPT="$REPO/git/git_profile.sh"
PASS=0; FAIL=0

check() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    echo "✅ $name ($actual)"
    PASS=$((PASS + 1))
  else
    echo "❌ $name — expected '$expected', got '$actual'"
    FAIL=$((FAIL + 1))
  fi
}

T=$(mktemp -d)
GC="$T/gitconfig"
PD="$T/gitconfig.d"
mkdir -p "$PD"

cat > "$GC" <<EOF
[include]
	path = $PD/personal.gitconfig
[includeIf "gitdir:$T/work/**"]
	path = $PD/work.gitconfig
EOF
# Fixture identities only — no real names or emails live in this public repo.
printf '[user]\n\tname = Personal Tester\n\temail = personal@example.test\n' > "$PD/personal.gitconfig"
printf '[user]\n\tname = Work Tester\n\temail = work@example.test\n'          > "$PD/work.gitconfig"

identity_in() {
  # $1 = repo dir
  ( cd "$1" && GIT_CONFIG_GLOBAL="$GC" git config user.name 2>/dev/null )
}
email_in() {
  ( cd "$1" && GIT_CONFIG_GLOBAL="$GC" git config user.email 2>/dev/null )
}

init_repo() { mkdir -p "$1"; ( cd "$1" && git init -q ); }

work_repo="$T/work/acme"
special_repo="$T/work/acme/special"
personal_repo="$T/projects/base-x"
other_repo="$T/random-dir"

init_repo "$work_repo"
init_repo "$special_repo"
init_repo "$personal_repo"
init_repo "$other_repo"

check "~/work/** resolves to work profile"      "Work Tester"      "$(identity_in "$work_repo")"
check "~/work/** email"                         "work@example.test" "$(email_in "$work_repo")"
check "~/projects/** resolves to personal"      "Personal Tester"  "$(identity_in "$personal_repo")"
check "unmatched dir falls back to personal"    "Personal Tester"  "$(identity_in "$other_repo")"

# Per-directory override must beat the broader ~/work/** rule.
HOME="$T" GIT_CONFIG_GLOBAL="$GC" bash "$PROFILE_SCRIPT" add "$special_repo" "Special Tester" "special@example.test" >/dev/null 2>&1
check "specific rule wins over ~/work/**"       "Special Tester"   "$(identity_in "$special_repo")"
check "broader rule still applies elsewhere"    "Work Tester"      "$(identity_in "$work_repo")"

HOME="$T" GIT_CONFIG_GLOBAL="$GC" bash "$PROFILE_SCRIPT" remove "$special_repo" >/dev/null 2>&1
check "remove restores the broader rule"        "Work Tester"      "$(identity_in "$special_repo")"

# No global [user] is allowed: it would defeat per-directory profiles.
if grep -q '^\[user\]' "$REPO/.gitconfig"; then
  echo "❌ template .gitconfig contains a global [user]"; FAIL=$((FAIL + 1))
else
  echo "✅ template .gitconfig has no global [user]"; PASS=$((PASS + 1))
fi
if grep -q 'gitconfig.d/personal.gitconfig' "$REPO/.gitconfig"; then
  echo "✅ template includes the personal default"; PASS=$((PASS + 1))
else
  echo "❌ template missing the personal default include"; FAIL=$((FAIL + 1))
fi
if grep -q 'gitdir:~/work/\*\*' "$REPO/.gitconfig"; then
  echo "✅ template has the ~/work rule"; PASS=$((PASS + 1))
else
  echo "❌ template has no ~/work rule"; FAIL=$((FAIL + 1))
fi

rm -rf "$T"
echo
echo "Passed: $PASS, Failed: $FAIL"
[[ $FAIL -eq 0 ]]
