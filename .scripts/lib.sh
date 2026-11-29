#!/bin/bash
# Shared helpers for sync.sh, cleanup.sh, and tools.sh — source, don't execute.

DOTFILES="${DOTFILES:-$HOME/.dotfiles}"
CORP_BREWFILE="${CORP_BREWFILE:-$HOME/corp-Brewfile}"

log() {
  echo "============================================"
  echo "▶ $*"
}

brew_bundle_files() {
  printf '%s\n' "$DOTFILES/Brewfile"
  [[ -f "$CORP_BREWFILE" ]] && printf '%s\n' "$CORP_BREWFILE"
}

# All taps the Brewfile(s) need, one per line: `tap` lines plus the tap of every
# fully qualified `brew "owner/repo/formula"` / `cask` entry (lowercase, as `brew tap` prints them)
brewfile_taps() {
  local file
  while IFS= read -r file; do
    awk -F'"' '
      /^tap /{print tolower($2)}
      /^(brew|cask) /{if (split($2, part, "/") == 3) print tolower(part[1] "/" part[2])}
    ' "$file"
  done < <(brew_bundle_files) | sort -u
}

trust_brewfile_taps() {
  brewfile_taps | xargs -I{} brew trust {}
}

# gum picker over the given sections; runs the caller's run_section for each pick.
interactive_select() { # interactive_select <header> <section...>
  local header="$1"
  shift
  if ! command -v gum >/dev/null; then
    echo "gum is required for -i (brew install gum)" >&2
    exit 1
  fi

  local selected
  if ! selected=$(gum choose --no-limit --selected='*' --header "$header" "$@"); then
    echo "Cancelled."
    exit 0
  fi

  if [[ -z "$selected" ]]; then
    echo "Nothing selected."
    exit 0
  fi

  local section
  while IFS= read -r section; do
    [[ -z "$section" ]] && continue
    run_section "$section"
  done <<<"$selected"
}
