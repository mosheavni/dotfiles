#!/bin/zsh
# Load order matters: PATH and plugin settings must come before antidote,
# zsh.d after it, starship last.

# --- Shell basics -----------------------------------------------------------
export ZDOTDIR=$HOME
export XDG_CONFIG_HOME=$HOME/.config
export LANG=en_US
export LC_CTYPE=en_US.UTF-8
export LC_ALL=en_US.UTF-8

# --- PATH -------------------------------------------------------------------
typeset -gU path fpath # no duplicates
export PNPM_HOME="$HOME/Library/pnpm"
path=(
  ${ASDF_DATA_DIR:-$HOME/.asdf}/shims
  /opt/homebrew/bin
  /opt/homebrew/sbin
  /opt/homebrew/opt/make/libexec/gnubin
  ${KREW_ROOT:-$HOME/.krew}/bin
  /opt/homebrew/opt/curl/bin
  $HOME/.bin
  $HOME/.docker/bin
  $HOME/.local/bin
  $HOME/.local/share/dotfiles-python/bin
  $HOME/.cargo/bin
  $HOME/go/bin
  /usr/local/sbin
  $PNPM_HOME
  $path
)
path+=($HOME/Repos/moshe/devops-scripts/*(N/x)) # each subdir, if any
export PATH

# --- Plugins (antidote) -----------------------------------------------------
# oh-my-zsh variables expected by the omz plugins in .zsh_plugins.txt
[[ -n "$ZSH" ]] || export ZSH="${${(%):-%x}:a:h}"
[[ -n "$ZSH_CUSTOM" ]] || ZSH_CUSTOM="$ZSH/custom"
[[ -n "$ZSH_CACHE_DIR" ]] || ZSH_CACHE_DIR="$ZSH/cache"
[[ -w "$ZSH_CACHE_DIR" ]] || ZSH_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/antidote"
[[ -d "$ZSH_CACHE_DIR/completions" ]] || mkdir -p "$ZSH_CACHE_DIR/completions"
unset ZSH_AUTOSUGGEST_USE_ASYNC

source $HOME/.antidote/antidote.zsh
zsh_plugins=$ZDOTDIR/.zsh_plugins.zsh
if [[ ! $zsh_plugins -nt $ZDOTDIR/.zsh_plugins.txt ]]; then
  antidote bundle <$ZDOTDIR/.zsh_plugins.txt >$zsh_plugins
fi
source $zsh_plugins

# --- Environment ------------------------------------------------------------
export EDITOR='nvim'
export MANPAGER='nvim +Man!'
export TMPDIR=$HOME/tmp
cdpath=(. ~ ~/Repos)
export AWS_PAGER=""
export AWS_DEFAULT_REGION=us-east-1
export GIT_DEFAULT_ORG=mosheavni
export CMP_COMPLETION='<C-Space>'
export PJ_DIRS='~/Repos/,~/.dotfiles,~/.config/lightvim'

# --- fzf --------------------------------------------------------------------
[[ -f ~/.fzf.zsh ]] && source ~/.fzf.zsh
export FZF_DEFAULT_OPTS='--height=100% --layout=reverse --border --info=inline --highlight-line'
export FZF_CTRL_T_COMMAND='rg --color=never --files --hidden --follow -g "!.git"'
export FZF_CTRL_T_OPTS="--preview 'bat --color=always --style=numbers,changes {}' --walker-skip .git,node_modules"
_fzf_r=(
  --scheme=history --ansi
  --color=hl:underline,hl+:underline,header:italic
  "--header 'Press CTRL-Y to copy command into clipboard'"
  "--preview 'echo {2..} | bat --color=always -pl bash'"
  "--preview-window 'down:4:wrap'"
  "--bind 'ctrl-/:toggle-preview'"
  "--bind 'ctrl-y:execute-silent(echo -n {2..} | pbcopy)+abort'"
  "--prompt='History> '"
)
export FZF_CTRL_R_OPTS="${_fzf_r[*]}"
unset _fzf_r

# --- Aliases and functions --------------------------------------------------
for ZSH_FILE in $ZDOTDIR/zsh.d/*.zsh(N); do
  source $ZSH_FILE
done
[[ -f $HOME/corp-aliases.sh ]] && zsh-defer source $HOME/corp-aliases.sh

# --- Kubernetes -------------------------------------------------------------
export KUBECONFIG=$HOME/.kube/config
export KUBECTL_EXTERNAL_DIFF="kdiff"
export KUBERNETES_EXEC_INFO='{"apiVersion": "client.authentication.k8s.io/v1beta1"}'

# --- AI config sync (once a day, in the background) -------------------------
() {
  local stamp=$HOME/.cache/ai-sync-stamp
  if [[ ! -f $stamp || $(date +%Y%m%d) != $(date -r $stamp +%Y%m%d 2>/dev/null) ]]; then
    {
      date
      ~/.dotfiles/ai/sync-ai-config.sh
    } >>~/Library/Logs/ai-sync.log 2>&1 &|
  fi
}

# --- Prompt (last) ----------------------------------------------------------
eval "$(starship init zsh)"
