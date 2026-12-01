#!/usr/bin/env bash
# Plugin-free tmux persistence: snapshot sessions/windows/panes/cwd/layout and
# restore them after a reboot. No TPM, no `ps` scan, no status-right hack.
#   tmux_persist.sh save | restore | serve | status
set -uo pipefail
# launchd/systemd run without the login PATH — tmux from Homebrew must still be found.
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
SERVER="${TMUX_PERSIST_SERVER:-}"
SNAPSHOT="${TMUX_PERSIST_SNAPSHOT:-$HOME/.tmux/persist.tsv}"
INTERVAL="${TMUX_PERSIST_INTERVAL:-900}"
# Conservative allowlist: only these are re-run after a reboot (args are lost,
# so ssh/python/node are intentionally skipped). Override via TMUX_PERSIST_PROCS.
PROCS=" ${TMUX_PERSIST_PROCS:-vim nvim htop top less more tail man emacs watch bat glow} "

tmux_cmd() { if [[ -n "$SERVER" ]]; then tmux -L "$SERVER" "$@"; else tmux "$@"; fi }
running() { tmux_cmd list-sessions >/dev/null 2>&1; }
reusable() { case "$PROCS" in " $1 "*) return 0 ;; esac; return 1; }

save() {
  local session index name layout path command
  session="$(tmux_cmd list-sessions -F '#{session_name}' 2>/dev/null)"
  [[ -n "$session" ]] || { echo "tmux: сессий нет — снимок не трогаем"; return 0; }
  mkdir -p "$(dirname "$SNAPSHOT")"
  while IFS= read -r session; do
    while IFS='|' read -r index name layout; do
      while IFS='|' read -r _ path command; do
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$session" "$index" "$name" "$layout" "$path" "$command"
      done < <(tmux_cmd list-panes -t "$session:$index" -F '#{pane_index}|#{pane_current_path}|#{pane_current_command}')
    done < <(tmux_cmd list-windows -t "$session" -F '#{window_index}|#{window_name}|#{window_layout}')
  done <<< "$session" > "$SNAPSHOT"
  echo "✅ снимок: $SNAPSHOT ($(wc -l < "$SNAPSHOT") панелей)"
}

restore() {
  if [[ ! -s "$SNAPSHOT" ]]; then tmux_cmd new-session -d -s main; return 0; fi
  running && return 0
  local session index name layout path command cur_s="" cur_w="" first=1
  while IFS=$'\t' read -r session index name layout path command; do
    if [[ "$session" != "$cur_s" ]]; then
      tmux_cmd new-session -d -s "$session" -c "$path"
      tmux_cmd rename-window -t "$session" "$name"
      cur_s="$session"; cur_w="$index"; first=1
    elif [[ "$index" != "$cur_w" ]]; then
      tmux_cmd new-window -t "$session" -n "$name" -c "$path"
      cur_w="$index"; first=1
    else
      tmux_cmd split-window -t "$session:$cur_w" -c "$path"; first=0
    fi
    if [[ $first -eq 0 ]]; then tmux_cmd select-layout -t "$session:$cur_w" "$layout"; fi
    if reusable "$command"; then tmux_cmd send-keys -t "$session:$cur_w" "$command" C-m; fi
  done < "$SNAPSHOT"
  echo "✅ восстановлено из $SNAPSHOT"
}

serve() {
  restore
  while :; do
    sleep "$INTERVAL"
    if running; then save; else restore; fi
  done
}

status() {
  printf 'snapshot: %s\n' "$SNAPSHOT"
  [[ -s "$SNAPSHOT" ]] || { echo "пусто — запусти: tmux_persist.sh save"; return; }
  printf 'sessions: %s\npanes: %s\n' "$(cut -f1 "$SNAPSHOT" | sort -u | tr '\n' ' ')" "$(wc -l < "$SNAPSHOT")"
}

case "${1:-}" in
  save) save ;; restore) restore ;; serve) serve ;; status) status ;;
  *) echo "usage: $0 {save|restore|serve|status}"; exit 1 ;;
esac
