#!/usr/bin/env bash

# Install common configuration files to the local or remote machine.
# This repo is DOTFILES ONLY: shell, terminal, git, tmux config + their installers.
#
#   ./install.sh                # asks every time (remembers the previous choice)
#   ./install.sh -y             # configs + bootstrap, non-interactive
#   ./install.sh --configs-only # copy configs only, no installers, no bootstrap
#   ./install.sh --bootstrap    # bootstrap without asking

set -euo pipefail

# Запуск из любой директории: переходим в корень dotfiles
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(pwd)"

DOTFILES_ASSUME_YES=0
BOOTSTRAP_CHOICE=""
CONFIGS_ONLY=0
for arg in "$@"; do
  case "$arg" in
    -y | --yes | --bootstrap)
      BOOTSTRAP_CHOICE=y
      DOTFILES_ASSUME_YES=1
      ;;
    --no-bootstrap)
      BOOTSTRAP_CHOICE=n
      DOTFILES_ASSUME_YES=1
      ;;
    --configs-only)
      BOOTSTRAP_CHOICE=n
      DOTFILES_ASSUME_YES=1
      CONFIGS_ONLY=1
      ;;
    *) echo "ℹ️ Неизвестный аргумент: $arg" ;;
  esac
done

STATE_FILE="$HOME/.dotfiles/install.conf"

# Only used as a hint: we still ask on every run
LAST_CHOICE=""
if [[ -f "$STATE_FILE" ]]; then
  LAST_CHOICE=$(sed -n 's/^bootstrap=\([yn]\)/\1/p' "$STATE_FILE" | head -1)
fi

# Ask every time unless -y / --no-bootstrap was given
if [[ -z "$BOOTSTRAP_CHOICE" ]]; then
  source installers/noninteractive.sh
  DOTFILES_ASSUME_YES=0
  PROMPT="Запустить ./scripts/bootstrap.sh --install (zsh, bat, tmux, neovim, fzf)?"
  if [[ -n "$LAST_CHOICE" ]]; then
    PROMPT+=" (в прошлый раз: ${LAST_CHOICE})"
  fi
  if ask_yes "$PROMPT" "${LAST_CHOICE:-y}"; then
    BOOTSTRAP_CHOICE=y
  else
    BOOTSTRAP_CHOICE=n
  fi
fi

# Consent given -> every nested installer runs non-interactively
export DOTFILES_ASSUME_YES=1
export HOMEBREW_NO_ASK=1
export HOMEBREW_NO_INSTALL_CLEANUP=1
export DEBIAN_FRONTEND=noninteractive

mkdir -p "$HOME/.dotfiles"
{
  echo "# Последнее решение пользователя (используется только как подсказка при следующем запуске)"
  echo "bootstrap=$BOOTSTRAP_CHOICE"
  echo "ran_at=$(date -Iseconds)"
} > "$STATE_FILE"

# Extracted clipboard helper installer
if [[ "$CONFIGS_ONLY" != 1 ]]; then
  ./installers/install_clipboard_helpers.sh || true
  # Ghostty + terminfo (OSC 52 clipboard через SSH)
  ./installers/install_ghostty.sh || true
fi

CONFIGS=(
  shell/zsh_compat
  shell/macos_impl
  shell/linux_impl
  shell/bash_tools
  shell/zsh_aliases
  shell/zsh_adb
  shell/zsh_tools
  shell/gw
  shell/zshenv
  shell/.zshrc
  shell/charset_fix.sh
  shell/shell_prompt
  shell/minimal.zshrc
  shell/nvmv.sh
  shell/themes
  installers/install-oh-my-zsh.sh
  installers/noninteractive.sh
  installers/doctor.sh
  git/git_checkout_branch.sh
  git/git_delete_branch.sh
  git/git_profile.sh
  installers/install_ghostty.sh
  tmux/tmux_session_selector.sh
  tmux/create_tmux_session.sh
  tmux/tmux_persist.sh
  utils/commit.sh
  utils/clean.sh
  utils/fvm_tools.sh
)

# Configs that should be copied to the home directory.
CONFIGS_HOME_DIR=(
  tmux/.tmux.conf
  shell/.zshrc
  shell/.bashrc
  .gitconfig
  .gitignore
)

# Конфиги копируются всегда — раньше это зависело от "$#" -eq 0,
# из-за чего `./install.sh y` ничего не устанавливал.
for i in "${CONFIGS_HOME_DIR[@]}"; do
  if [ "$i" = "shell/.zshrc" ]; then
    # Собираем .zshrc с флагом oh-my-zsh (иначе ветка if в .zshrc не сработает)
    { printf "export USE_OH_MY_ZSH='true'\n"; cat shell/minimal.zshrc; cat shell/.zshrc; } > ~/.zshrc
  else
    cp -rvf "${i}" ~/
  fi
done

mkdir -p ~/.dotfiles
# zsh reads ~/.zshenv before ANY .zshrc — non-interactive shells (tmux panes,
# IDE terminals, `zsh -c`) get Homebrew's bin only through this file.
cp -f shell/zshenv ~/.zshenv
echo "✅ shell/zshenv -> ~/.zshenv"
# Remember where this repo lives (used by zsh_compat to find *_impl files).
{
  echo "# Автоматически сгенерировано install.sh — не редактировать"
  echo "export DOTFILES_DIR=\"$REPO_DIR\""
} > ~/.dotfiles/dotfiles.env

for i in "${CONFIGS[@]}"; do
  if [ ! -e "${i}" ]; then
    echo "⚠️  пропускаем ${i} — файла нет в репозитории" >&2
    continue
  fi
  if [ -d "${i}" ]; then
    mkdir -p "$HOME/.dotfiles/$(basename "${i}")"
    cp -rfv "${i}" "$HOME/.dotfiles/"
  else
    cp -f "${i}" ~/.dotfiles/
    echo "✅ ${i} -> ~/.dotfiles/$(basename "${i}")"
  fi
done

# Ghostty config goes to ~/.config/ghostty/config (its real location),
# NOT into ~/.dotfiles — a file named "config" there would be meaningless.
mkdir -p ~/.config/ghostty
if [ -f ghostty/config ]; then
  cp -f ghostty/config ~/.config/ghostty/config
  echo "✅ ghostty/config -> ~/.config/ghostty/config"
fi

# Git identities: ~/.gitconfig includes profiles from ~/.gitconfig.d/.
# Create missing profiles from templates, but never overwrite a filled-in profile.
mkdir -p "$HOME/.gitconfig.d"
for kind in personal work; do
  target="$HOME/.gitconfig.d/$kind.gitconfig"
  template="git/gitconfig-$kind.example"
  if [[ -f "$target" ]]; then
    if grep -q "YOUR_" "$target"; then
      echo "⚠️  $target содержит placeholder — заполни name/email"
    else
      echo "✅ $target"
    fi
  elif [[ -f "$template" ]]; then
    cp "$template" "$target"
    echo "⚠️  создан $target из шаблона — заполни name/email"
  else
    echo "⚠️  нет шаблона $template — git-идентичность не настроена"
  fi
done

# Optional installers are skipped in configs-only mode.
if [[ "$CONFIGS_ONLY" == 1 ]]; then
  echo "ℹ️  configs-only: install'er'ы и bootstrap пропущены"
else
  ./installers/install-oh-my-zsh.sh || true
  ./installers/install_fzf.sh || true
  ./installers/install_tmux_persist.sh || true
fi

if [[ "$BOOTSTRAP_CHOICE" == "y" ]]; then
  ./scripts/bootstrap.sh --install --yes || echo "⚠️ bootstrap завершился с ошибкой"
fi

echo "✅ Готово. Перезагрузите shell:  reload-zsh"

exit 0
