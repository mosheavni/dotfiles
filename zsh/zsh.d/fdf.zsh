#!/usr/bin/env zsh

function fdf() {
  (($# < 1)) && {
    print "Usage: $0 <directory> [<directory2> ...]"
    return 1
  }

  # Initialize empty array for directories
  dirs=()

  # Split all arguments by whitespace to handle both quoted and unquoted args
  typeset -a input_dirs
  for arg in "$@"; do
    input_dirs+=(${(z)arg})
  done

  # Process each input directory
  for input_dir in $input_dirs; do
    # Expand tilde if present
    input_dir="${input_dir/#\~/$HOME}"

    if [[ $input_dir == */ ]]; then
      # If ends with /, add all subdirectories
      dirs+=("${input_dir%/}"/*(/))
    else
      # Otherwise add the directory itself
      dirs+=("$input_dir"(/))
    fi
  done

  # Get wezterm panes with nvim - using read to avoid subprocess
  wezterm_json=$(wezterm cli list --format json)
  typeset -A pane_map
  while IFS=$'\t' read -r title pane_id; do
    pane_map[${title##*nvim: }]=$pane_id
  done < <(print $wezterm_json | jq -r '.[] | select(.title | contains("nvim: ")) | "\(.title)\t\(.tab_id)~\(.pane_id)"')

  # Process each directory and pipe to fzf
  for dir in $dirs; do
    dir_name=${dir:t}
    icon=${pane_map[$dir_name]:+ }
    icon=${icon:-  }
    print -f "%s%s\t%s\t%s\n" $icon $dir_name $dir ${pane_map[$dir_name]:-}
  done | fzf -d $'\t' --with-nth 1 | while IFS=$'\t' read -r _ full_dir tab_pane; do
    if [[ -n $tab_pane ]]; then
      tab_id=$(echo $tab_pane | cut -d'~' -f1)
      pane_id=$(echo $tab_pane | cut -d'~' -f2)
      wezterm cli activate-tab --tab-id "$tab_id"
      wezterm cli activate-pane --pane-id "$pane_id"
    else
      cd "$full_dir" || return
      printf '\e]7;file://%s%s\e\\' "${HOST:-$(hostname)}" "$PWD"
      nvim
    fi
  done
}
