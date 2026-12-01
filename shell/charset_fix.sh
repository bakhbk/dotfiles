# Terminal-mode repair for Ghostty + tmux + SSH.
#
# Two independent problems:
#
# 1) Incomplete terminfo. If TERM (e.g. xterm-ghostty) has no entry on this
#    machine, zle cannot find setaf/el/smkx and the prompt renders garbage
#    ("?➜", doubled characters). Falling back to xterm-256color fixes it.
#
# 2) Leftover input modes after a dropped SSH session. When the remote side
#    (usually tmux with `set -g mouse on`) exits uncleanly, the local terminal
#    still has mouse reporting enabled. Ghostty then writes SGR mouse sequences
#    (CSI < 0;25;27 M) into the shell, and because the escape prefix is eaten
#    they show up as junk like "0;25;27MO;25;27m". Same for bracketed paste.
#    We reset those modes whenever we are NOT inside tmux.

term_guard() {
  [[ -z "${TERM:-}" || "$TERM" == "dumb" || "$TERM" == "unknown" ]] && return 0
  command -v infocmp >/dev/null 2>&1 || return 0
  caps=$(infocmp -1 "$TERM" 2>/dev/null)
  if [[ -z "$caps" || "${caps}" != *setaf=* ]]; then
    export TERM=xterm-256color
  fi
}

term_guard

# Turn off mouse reporting, bracketed paste and any DEC/ISO charset switch.
# Safe to call repeatedly; tmux owns these modes while it is running, so we
# only touch them outside tmux.
reset_term_modes() {
  printf '\033[?1000l\033[?1002l\033[?1003l\033[?1006l'   # mouse modes off
  printf '\033[?2004l'                                   # bracketed paste off
  printf '\033(B\033[0m'                                 # ASCII charset, SGR reset
  stty sane 2>/dev/null
}

# Manual escape hatch: run `fixterm` after a disconnect.
fixterm() {
  reset_term_modes
}

# Before every prompt: clear a stale charset, and clear mouse modes only when
# we are not inside tmux (tmux re-enables them itself when it starts).
_precmd_term() {
  printf '\033(B\033[0m'
  if [[ -z "${TMUX:-}" ]]; then
    reset_term_modes
  fi
}

# Wrap ssh so an abrupt disconnect cannot leave the terminal in a broken mode.
ssh() {
  local rc=0
  command ssh "$@" || rc=$?
  [[ -z "${TMUX:-}" ]] && reset_term_modes
  return $rc
}

precmd_functions+=(_precmd_term)
