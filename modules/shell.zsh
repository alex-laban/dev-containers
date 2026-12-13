# System-wide interactive configuration. User ~/.zshrc is read afterwards.
[[ -o interactive ]] || return

export ZSH=/opt/oh-my-zsh
ZSH_THEME=ys
DISABLE_AUTO_UPDATE=true
zstyle ':omz:update' mode disabled
ZSH_CACHE_DIR="$HOME/.cache/oh-my-zsh"
ZSH_COMPDUMP="$HOME/.zcompdump"
mkdir -p "$ZSH_CACHE_DIR"

plugins=(git)
(( $+commands[docker] )) && plugins+=(docker docker-compose)
(( $+commands[kubectl] )) && plugins+=(kubectl)
(( $+commands[helm] )) && plugins+=(helm)
(( $+commands[go] )) && plugins+=(golang)
(( $+commands[cargo] )) && plugins+=(rust)
source "$ZSH/oh-my-zsh.sh"

[[ -t 0 && -t 1 ]] && eval "$(fzf --zsh)"
eval "$(zoxide init zsh)"
source /opt/zsh-autosuggestions/zsh-autosuggestions.zsh
# Must follow other interactive widgets and plugins.
source /opt/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
