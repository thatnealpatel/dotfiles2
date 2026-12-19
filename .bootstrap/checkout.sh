#!/usr/bin/env bash
# Pass a backup directory for the initial checkout. Without arguments,
# convert an existing full checkout without pulling or running stages.
set -euo pipefail
cd "$HOME"
dg() { git --git-dir="$HOME/.dotfiles" --work-tree="$HOME" "$@"; }

if [ $# -eq 0 ] && [ "$(dg config --bool core.sparseCheckout)" = true ]; then
  exit 0
fi

# Use the same paths for collision backups and Git's persistent checkout
# rules. Cone mode would also include every file at the repository root.
paths=(.bootstrap .zshenv .config/jj .config/nvim .config/tmux .config/zsh)
case $(uname -s) in
  Darwin) paths+=(.config/ghostty .config/papercolor.itermcolors) ;;
  Linux) ;;
  *) echo 'unsupported checkout platform' >&2; exit 1 ;;
esac

if [ $# -gt 0 ]; then
  backup=$1
  dg ls-tree -rz --name-only HEAD -- "${paths[@]}" |
    while IFS= read -r -d '' f; do
      if [ -e "$f" ] || [ -L "$f" ]; then
        mkdir -p "$backup/$(dirname "$f")"
        mv "$f" "$backup/$f"
        echo "moved ~/$f to $backup/$f" >&2
      fi
    done
else
  # Remember only tracked files outside this host's allowlist. Let Git
  # remove clean copies and preserve local changes, then report what happened.
  legacy=()
  while IFS= read -r -d '' f; do
    if [ -e "$f" ] || [ -L "$f" ]; then legacy+=("$f"); fi
  done < <(dg ls-files -z -- "${paths[@]/#/:(exclude)}")
fi

# Anchor each pattern at the work tree root.
dg sparse-checkout set --no-cone "${paths[@]/#//}"
if [ $# -gt 0 ]; then
  dg checkout --quiet
elif [ ${#legacy[@]} -gt 0 ]; then
  for f in "${legacy[@]}"; do
    if [ -e "$f" ] || [ -L "$f" ]; then
      printf 'dotfiles: kept ~/%s (local changes)\n' "$f"
    else
      printf 'dotfiles: removed ~/%s\n' "$f"
    fi
  done
fi
