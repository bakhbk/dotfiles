# Dotfiles

Shell, tmux, Ghostty and git configuration for macOS and Linux. Config only — no tools.

## Install

```bash
git clone https://github.com/bakhbk/dotfiles.git ~/dotfiles && cd ~/dotfiles && ./install.sh --configs-only
```

Copies configs to `~/.dotfiles`, `~/.zshrc`, `~/.tmux.conf`, `~/.gitconfig.d/` — no packages, no prompts.
Plain `./install.sh` asks each time; `./install.sh -y` also bootstraps zsh, bat, tmux, fzf, neovim.

## Check
```bash
./installers/doctor.sh           # diagnostics
./scripts/tests/test_install.sh  # self-test
```

`[user]` is never global: identities resolve per repository path (`git/git_profile.sh`). MIT.
