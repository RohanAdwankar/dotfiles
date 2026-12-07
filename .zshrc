timestamp_prompt='[%D{%H:%M:%S}] '
[[ $PROMPT == $timestamp_prompt* ]] || PROMPT="$timestamp_prompt$PROMPT"
unset timestamp_prompt
autoload -Uz compinit
compinit

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/go/bin:/opt/homebrew/opt/python@3.14/libexec/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
dotfiles() { git -C "${${(%):-%x}:A:h}" "$@"; }
alias vi=nvim
alias gitt='git log --oneline --graph --all'
alias python=python3
alias ls='ls -ltra'
alias codex='codex --yolo'
alias rg='rg -Sn'
alias n=newts
alias s='vi $(mktemp -p ~/scratch)'
alias rm=trash
alias check='git add . && git commit -m "checkpoint"'
export HISTSIZE=10000
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' menu select

cargo() {
  if [[ "${1:-}" == init ]]; then
    shift
    cargo-init-rohan "$@"
  else
    command cargo "$@"
  fi
}
