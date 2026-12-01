#!/usr/bin/env bash
# Self-test for the dotfiles installer: verifies that after the user consents once,
# nothing in the nested installers asks questions, and that configs land in place.
# Tool projects live outside this repository; dotfiles install only configuration.
#
#   ./scripts/tests/test_install.sh

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0
FAIL=0

check() {
  local name="$1" cond="$2"
  if eval "$cond"; then
    echo "✅ $name"
    PASS=$((PASS + 1))
  else
    echo "❌ $name"
    FAIL=$((FAIL + 1))
  fi
}

run_install() {
  HOME="$1" bash "$REPO/install.sh" "${@:2}" </dev/null >/tmp/install-test.log 2>&1
  local rc=$?
  echo "exit=$rc" >> /tmp/install-test.log
  return 0
}

# 1. first run with -y
H1=$(mktemp -d)
run_install "$H1" -y
check "install.sh -y exited 0" "grep -q 'exit=0' /tmp/install-test.log"

# 2. configs are copied regardless of arguments
check "zsh_aliases copied" "grep -q 'alias prep-fast' $H1/.dotfiles/zsh_aliases"
check "prep is a PATH adapter, not a repo path" "grep -q '.local/bin/prep' $H1/.dotfiles/zsh_aliases"
check "no repo-path coupling in shell" "! grep -q 'dotfiles/scripts' $H1/.dotfiles/zsh_aliases $H1/.dotfiles/zsh_tools $H1/.dotfiles/bash_tools"
check "ghostty config installed" "[ -f $H1/.config/ghostty/config ]"
check "tmux conf in home" "[ -f $H1/.tmux.conf ]"
check "dotfiles.env written" "grep -q '^export DOTFILES_DIR=' $H1/.dotfiles/dotfiles.env"
check "utils copied" "[ -f $H1/.dotfiles/clean.sh ] && [ -f $H1/.dotfiles/commit.sh ]"

# 3. no prompts anywhere in the run
check "no interactive prompt" "! grep -qiE 'Do you want to proceed|read -r -p .*\[y/n\]' /tmp/install-test.log"

# 4. the decision is logged, but re-asked on the next run
check "install.conf written" "grep -q '^bootstrap=y' $H1/.dotfiles/install.conf"
run_install "$H1"
check "second run asks again" "grep -q 'Запустить ./scripts/bootstrap.sh' /tmp/install-test.log"
check "previous choice shown as default" "grep -q 'в прошлый раз: y' /tmp/install-test.log"

# 5. --no-bootstrap remembers n and is asked with n as default
H2=$(mktemp -d)
run_install "$H2" --no-bootstrap
check "bootstrap=n stored" "grep -q '^bootstrap=n' $H2/.dotfiles/install.conf"
check "configs still copied with --no-bootstrap" "[ -f $H2/.dotfiles/zsh_aliases ]"
run_install "$H2"
check "default flips to n after a refusal" "grep -q 'в прошлый раз: n' /tmp/install-test.log"

# 6. dotfiles alone does not touch tool projects
H3=$(mktemp -d)
run_install "$H3" -y
check "no prep wrapper created by dotfiles alone" "[ ! -x $H3/.local/bin/prep ]"
check "no uv install attempted" "! grep -q 'Устанавливаем uv' /tmp/install-test.log"

# 7. dotfiles stay config-only: no coupling to external tool projects
check "install.sh has no external-project coupling" "! grep -qE '~/tools|ai-tooling|converters|sysutils' $REPO/install.sh"
check "--projects is not accepted" "grep -q 'Неизвестный аргумент' <(HOME=$(mktemp -d) bash $REPO/install.sh --projects </dev/null 2>&1)"

# 8. --configs-only: copies configs, runs no installers and no bootstrap
H4=$(mktemp -d)
run_install "$H4" --configs-only
check "configs-only exits 0" "grep -q 'exit=0' /tmp/install-test.log"
check "configs-only copies shell config" "[ -f $H4/.dotfiles/zsh_aliases ] && [ -f $H4/.tmux.conf ]"
check "configs-only skips oh-my-zsh clone" "[ ! -d $H4/.oh-my-zsh ]"
check "configs-only skips bootstrap" "! grep -q 'bootstrap.sh --install' /tmp/install-test.log"
check "configs-only writes no systemd unit" "[ ! -d $H4/.config/systemd/user ]"

echo
echo "Passed: $PASS, Failed: $FAIL"
[[ $FAIL -eq 0 ]]
