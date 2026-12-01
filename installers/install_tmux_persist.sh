#!/usr/bin/env bash
# OS autostart for tmux persistence: one supervisor restores sessions at
# login/boot and snapshots them every TMUX_PERSIST_INTERVAL seconds (default 900).
# Idempotent: unit files are rewritten only when contents change.
#   ./installers/install_tmux_persist.sh [--print|--check]
set -uo pipefail
SCRIPT="${TMUX_PERSIST_SCRIPT:-$HOME/.dotfiles/tmux_persist.sh}"
INTERVAL="${TMUX_PERSIST_INTERVAL:-900}"
if [[ ! -f "$SCRIPT" ]]; then
  SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tmux/tmux_persist.sh"
fi
IS_MAC=0
uname -s | grep -q Darwin && IS_MAC=1

unit() {
  if [[ $IS_MAC -eq 1 ]]; then
    printf '%s\n' "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<plist version=\"1.0\"><dict>
  <key>Label</key><string>com.bakhbk.tmux-persist</string>
  <key>ProgramArguments</key><array>
    <string>/bin/bash</string><string>$SCRIPT</string><string>serve</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>EnvironmentVariables</key><dict>
    <key>TMUX_PERSIST_INTERVAL</key><string>$INTERVAL</string>
  </dict>
</dict></plist>"
  else
    printf '%s\n' "[Unit]
Description=Keep tmux sessions alive and snapshot them every ${INTERVAL}s

[Service]
Type=simple
ExecStart=/bin/bash $SCRIPT serve
Environment=TMUX_PERSIST_INTERVAL=${INTERVAL}

[Install]
WantedBy=default.target"
  fi
}

if [[ "${1:-}" == "--print" ]]; then unit; exit 0; fi
if ! command -v tmux >/dev/null 2>&1; then echo "⚠️  tmux не установлен — пропускаем"; exit 0; fi
if [[ ! -f "$SCRIPT" ]]; then echo "⚠️  tmux_persist.sh не найден — запусти ./install.sh"; exit 1; fi

if [[ $IS_MAC -eq 1 ]]; then
  dest="$HOME/Library/LaunchAgents/com.bakhbk.tmux-persist.plist"
  tmp="${dest}.new"; mkdir -p "$(dirname "$dest")"; unit > "$tmp"
  if cmp -s "$tmp" "$dest" 2>/dev/null; then rm -f "$tmp"; echo "ℹ️  $dest — без изменений"
  else mv "$tmp" "$dest"; echo "✅ $dest"; fi
  launchctl unload "$dest" >/dev/null 2>&1 || true
  launchctl load "$dest" || echo "⚠️  launchctl load не удалось"
  echo "✅ tmux persist: launchd-агент com.bakhbk.tmux-persist (snapshot каждые $INTERVAL s)"
else
  dest="$HOME/.config/systemd/user/tmux-persist.service"
  tmp="${dest}.new"; mkdir -p "$(dirname "$dest")"; unit > "$tmp"
  if cmp -s "$tmp" "$dest" 2>/dev/null; then rm -f "$tmp"; echo "ℹ️  $dest — без изменений"
  else mv "$tmp" "$dest"; echo "✅ $dest"; fi
  systemctl --user daemon-reload
  systemctl --user enable tmux-persist.service || echo "⚠️  systemctl --user enable failed"
  systemctl --user start tmux-persist.service || echo "⚠️  tmux-persist.service не запущен"
  if ! loginctl show-user "${USER:-}" 2>/dev/null | grep -q 'Linger=yes'; then
    echo "⚠️  Linger=no → tmux не стартует без GUI-сессии: loginctl enable-linger $USER"
  fi
  echo "✅ tmux persist: systemd tmux-persist.service (snapshot каждые $INTERVAL s)"
fi
