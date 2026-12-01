# shellcheck shell=bash
# ctmux [folder ...] [command] — project workspace built from plain tmux commands.
# (No external session manager; the old YAML-based helper is gone.)
# One window, one pane per folder (cwd = that folder), each pane runs <command> (default pwd).
# Without folders: every subdirectory of the current directory. Re-running with an
# existing session does not duplicate panes.
# TMUX_SERVER=<name> targets an isolated tmux server (used by the tests).
ctmux() {
  local base name arg dir first_dir pane dirs="" count=0 cmdwords=""
  base="$PWD"
  name="$(basename "$base")"
  tmux_of() {
    if [[ -n "${TMUX_SERVER:-}" ]]; then tmux -L "$TMUX_SERVER" "$@"; else tmux "$@"; fi
  }

  for arg in "$@"; do
    [[ -z "$arg" ]] && continue
    if [[ -d "$base/$arg" || -d "$arg" ]]; then
      dirs+="$arg"$'\n'
    else
      cmdwords+="$arg "
    fi
  done
  command="${cmdwords:-pwd}"
  if [[ -z "$dirs" ]]; then
    for dir in "$base"/*/; do
      if [[ -d "$dir" ]]; then dirs+="$(basename "$dir")"$'\n'; fi
    done
  fi
  if [[ -z "$dirs" ]]; then echo "ctmux: нет папок в $base"; return 1; fi

  if tmux_of list-sessions -F '#{session_name}' | grep -qx "$name"; then
    echo "ctmux: сессия '$name' уже существует — tmux attach -t $name"
    return 0
  fi

  first_dir="$(printf '%s\n' "$dirs" | head -1)"
  tmux_of new-session -d -s "$name" -c "$base/$first_dir"
  while IFS= read -r dir; do
    [[ -z "$dir" ]] && continue
    tmux_of split-window -t "$name" -c "$base/$dir"
    count=$((count + 1))
  done <<< "$(printf '%s\n' "$dirs" | tail -n +2)"
  tmux_of select-layout -t "$name" tiled
  while IFS= read -r pane; do
    [[ -z "$pane" ]] && continue
    tmux_of send-keys -t "$pane" "$command" C-m
  done <<< "$(tmux_of list-panes -t "$name" -F '#{pane_id}')"
  echo "ctmux: session $name, $((count + 1)) panes → tmux attach -t $name"
}
