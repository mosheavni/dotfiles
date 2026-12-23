#!/bin/zsh
load_completion_from_cmd() {
  local cmd=$1
  local args=("${@:2}")
  local completion_file="${ZSH_CACHE_DIR}/completions/_${cmd}"

  [[ -n $ZSH_CACHE_DIR && -n $commands[$cmd] ]] || return

  # Regenerate if missing or older than 30 days
  if [[ ! -f $completion_file ]] || [[ $(find "$completion_file" -mtime +30 2>/dev/null) ]]; then
    eval "$cmd ${args[*]}" >|$completion_file &|
  fi
}

# Constants at the top
GENCOMPL_FPATH="${HOME}/.zsh/complete"

# Let belak/zsh-utils (compstyle_prez_setup) handle most zstyles
# Only keep plugin-specific configuration here
zstyle :plugin:zsh-completion-generator programs ggrep

# Group related paths together
fpath+=(
  "${ZSH_CACHE_DIR}/completions"
  "$HOME/.docker/completions"
  "/opt/homebrew/share/zsh/site-functions"
  "${GENCOMPL_FPATH}"
  "${HOME}/.zfunc"
)

# Infrastructure tools use bash-style completers; defer bashcompinit and the
# completer registration to the first TAB press instead of shell startup
_lazy_bash_complete() {
  local completer=$service
  [[ $service == aws ]] && completer=aws_completer
  autoload -U +X bashcompinit && bashcompinit
  complete -o nospace -C "$completer" "$service" # re-register for future TABs
  _bash_complete -C "$completer"                 # serve this TAB
}
compdef _lazy_bash_complete terraform terragrunt aws

# Lazy load completions - only generate on first use for faster startup
typeset -A _lazy_completions=(
  kubectl 'completion zsh'
  helm 'completion zsh'
  asdf 'completion zsh'
  gh 'completion --shell zsh'
  argocd 'completion zsh'
  wezterm 'shell-completion --shell zsh'
  op 'completion zsh'
  gitleaks 'completion zsh'
  uvx '--generate-shell-completion zsh'
)
for _cmd _args in "${(@kv)_lazy_completions}"; do
  eval "$_cmd() { unfunction $_cmd; load_completion_from_cmd $_cmd $_args; $_cmd \"\$@\" }"
done
unset _cmd _args _lazy_completions
