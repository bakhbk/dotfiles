export PATH="$HOME/.local/bin:$PATH"
if [[ "$OSTYPE" == darwin* ]]; then
    prefix=/usr/local
    [[ "$(uname -m)" == arm64 ]] && prefix=/opt/homebrew
    export PATH="$prefix/bin:$PATH"
fi
[ -f ~/.dotfiles/dotfiles.env ] && source ~/.dotfiles/dotfiles.env
[ -f ~/.dotfiles/bash_tools ] && source ~/.dotfiles/bash_tools
