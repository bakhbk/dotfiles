#!/usr/bin/env bash
# Diagnostics for the dotfiles themselves: shell config, terminal, tmux, git.
#   ./installers/doctor.sh

set -uo pipefail

# Make sure the standard tool locations are searchable even when this script is
# run from a minimal (non-login) shell. ~/.fzf/bin is normally added by ~/.fzf.zsh.
export PATH="$HOME/.local/bin:$HOME/.fzf/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROBLEMS=0

report_ok()  { echo "✅ $1"; }
report_bad() { echo "❌ $1"; echo "   → $2"; PROBLEMS=$((PROBLEMS + 1)); }

[[ -d "$REPO_DIR" ]] && report_ok "репозиторий dotfiles: $REPO_DIR" || report_bad "репозиторий не найден" "cd $REPO_DIR && git pull && ./install.sh -y"

for f in .zshrc .bashrc .tmux.conf; do
  [[ -f "$HOME/$f" ]] && report_ok "$HOME/$f" || report_bad "нет $HOME/$f" "./install.sh -y"
done

if [[ -f "$HOME/.dotfiles/zsh_aliases" ]]; then
  report_ok "конфиги в ~/.dotfiles ($(ls "$HOME/.dotfiles" | wc -l | tr -d ' ') файлов)"
else
  report_bad "пусто ~/.dotfiles" "./install.sh -y"
fi

# Stale detection: ~/.dotfiles is a copy, so compare each installed file with its source.
stale=0
for f in "$HOME/.dotfiles/"*; do
  name="$(basename "$f")"
  [[ "$name" == "dotfiles.env" || "$name" == "install.conf" || "$name" == ".zsh_history" ]] && continue
  [[ -d "$f" ]] && continue
  src=""
  for d in shell tmux ghostty git utils installers scripts; do
    [[ -f "$REPO_DIR/$d/$name" ]] && src="$REPO_DIR/$d/$name" && break
  done
  if [[ -n "$src" ]] && ! cmp -s "$f" "$src"; then
    echo "⚠️  $name устарел (отличается от $src) — запусти ./install.sh -y"
    stale=$((stale + 1))
  elif [[ -z "$src" ]]; then
    echo "⚠️  $name в ~/.dotfiles не имеет источника в репозиториях"
    stale=$((stale + 1))
  fi
done
[[ $stale -eq 0 ]] && report_ok "все копии актуальны" || report_bad "$stale устаревших/ orphan-файлов" "./install.sh -y (перезаписывает копии из репозитория)"

[[ -f "$HOME/.dotfiles/dotfiles.env" ]] && report_ok "DOTFILES_DIR записан" || report_bad "нет ~/.dotfiles/dotfiles.env" "./install.sh -y"

if [[ -f "$HOME/.config/ghostty/config" ]]; then
  report_ok "ghostty config: ~/.config/ghostty/config"
else
  report_bad "нет ghostty config" "./install.sh -y"
fi

if command -v tmux >/dev/null 2>&1; then
  report_ok "tmux $(tmux -V 2>/dev/null | sed 's/tmux //')"
else
  report_bad "tmux не установлен" "brew install tmux (macOS) / apt install tmux (Linux)"
fi

if [[ -f "$HOME/.dotfiles/tmux_persist.sh" ]]; then
  report_ok "tmux persist: ~/.dotfiles/tmux_persist.sh"
  if uname -s | grep -q Darwin; then
    if [[ -f "$HOME/Library/LaunchAgents/com.bakhbk.tmux-persist.plist" ]]; then
      report_ok "tmux autostart: launchd (restore при логине, snapshot каждые 15 мин)"
    else
      report_bad "tmux autostart не настроен" "./installers/install_tmux_persist.sh"
    fi
  else
    if systemctl --user is-active tmux-persist.service >/dev/null 2>&1; then
      report_ok "tmux autostart: systemd tmux-persist.service"
    else
      report_bad "tmux autostart не настроен" "./installers/install_tmux_persist.sh + loginctl enable-linger $USER"
    fi
  fi
fi

if infocmp -x xterm-ghostty 2>/dev/null | grep -q 'Ms=' ||
   TERMINFO="$HOME/.terminfo" infocmp -x xterm-ghostty 2>/dev/null | grep -q 'Ms='; then
  report_ok "terminfo xterm-ghostty с OSC 52 (Ms)"
else
  report_bad "нет terminfo xterm-ghostty" "./installers/install_ghostty.sh"
fi

if [[ -f "$HOME/.gitconfig" ]]; then
  report_ok "git config: ~/.gitconfig"
  # Layered profiles: default personal + includeIf rules. No global [user] allowed.
  if grep -q '^\[include\]' "$HOME/.gitconfig" && [[ -f "$HOME/.gitconfig.d/personal.gitconfig" ]]; then
    report_ok "профили: $(ls "$HOME/.gitconfig.d"/*.gitconfig 2>/dev/null | wc -l | tr -d ' ') в ~/.gitconfig.d"
    if grep -q 'YOUR_' "$HOME/.gitconfig.d/personal.gitconfig"; then
      report_bad "personal.gitconfig содержит placeholder" \
        "заполни name/email в $HOME/.gitconfig.d/personal.gitconfig"
    fi
    if grep -qE '^\[user\]' "$HOME/.gitconfig"; then
      report_bad "в ~/.gitconfig задан глобальный [user]" "удали — он перекрывает профили"
    fi
  else
    report_bad "git-профили не настроены" "./install.sh -y или ~/dotfiles/git/git_profile.sh add <dir> <name> <email>"
  fi
else
  report_bad "нет ~/.gitconfig" "cp ~/dotfiles/.gitconfig ~/.gitconfig"
fi

for tool in fzf bat tmux; do
  command -v "$tool" >/dev/null 2>&1 && report_ok "$tool установлен" || report_bad "нет $tool" "./scripts/bootstrap.sh --install"
done

# Broken wrappers in ~/.local/bin (target was removed — e.g. uv tool uninstalled).
dangling=0
for f in "$HOME/.local/bin/"*; do
  if [[ -L "$f" && ! -e "$f" ]]; then
    echo "⚠️  $f -> $(readlink "$f") (цель отсутствует)"
    dangling=$((dangling + 1))
  fi
done
if [[ $dangling -gt 0 ]]; then
  report_bad "$dangling битых симлинк(ов) в ~/.local/bin" "rm их или переустановить инструмент: uv tool install <name>"
else
  report_ok "$HOME/.local/bin без битых симлинков"
fi

# Managed installs keep their own node_modules; `clean --node` must not delete them.
# Shell adapters installed by tool projects must match their sources.
for snippet in agent-runner.sh pi_session.sh project_clean.sh; do
  [[ -f "$HOME/.dotfiles/$snippet" ]] && report_ok "$snippet установлен в ~/.dotfiles" || report_bad "нет ~/.dotfiles/$snippet" "установи соответствующий инструмент"
done

pi_version="$(cat "$HOME/.pi/agent/install/current-version" 2>/dev/null || true)"
if [[ -n "$pi_version" ]]; then
  pi_bin="$HOME/.pi/agent/install/releases/$pi_version/node_modules/.bin/pi"
  if [[ -x "$pi_bin" ]]; then
    report_ok "pi managed install: $pi_version"
  else
    report_bad "pi v$pi_version: нет node_modules (launcher не найдёт бинарь)" \
      "cd $HOME/.pi/agent/install/releases/$pi_version && npm install"
  fi
fi

echo
if [[ $PROBLEMS -eq 0 ]]; then
  echo "✅ Всё в порядке."
else
  echo "⚠️  Проблем: $PROBLEMS"
  exit 1
fi
