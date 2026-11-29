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

# All taps declared across the Brewfile(s), one per line
brewfile_taps() {
  local file
  while IFS= read -r file; do
    awk '/^tap /{gsub(/"/, "", $2); print $2}' "$file"
  done < <(brew_bundle_files)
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
