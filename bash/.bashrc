# source local overrides
if [ -f "$HOME/.bashrc.local" ]; then
	source "$HOME/.bashrc.local"
fi

# skip if non-interactive
[[ $- != *i* ]] && return

# history
HISTSIZE=10000
HISTFILESIZE=20000
HISTCONTROL=ignoreboth
shopt -s histappend

# aliases
alias ls='ls -lah --color=auto'
alias grep='grep --color=auto'
alias lg='lazygit'
alias cc='claude'
alias nv='nvim'
alias agy='agy --dangerously-skip-permissions'

# yazi shell wrapper (cd on exit)
function y() {
	local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
	yazi "$@" --cwd-file="$tmp"
	IFS= read -r -d '' cwd < "$tmp"
	[ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && builtin cd -- "$cwd"
	rm -f -- "$tmp"
}

# env variables
export EDITOR="nvim"
export PATH="$HOME/.local/bin:$PATH"

# angular cli completions
if command -v ng >/dev/null 2>&1; then
	source <(ng completion script 2>/dev/null)
fi

# fnm setup
if command -v fnm >/dev/null 2>&1; then
	eval "$(fnm env --use-on-cd --shell bash)"
fi

# oh my posh (cached to avoid spawning oh-my-posh on every shell start)
if command -v oh-my-posh >/dev/null 2>&1; then
	_omp_config="$HOME/.config/oh-my-posh/star-ghostty.omp.json"
	_omp_cache="${XDG_CACHE_HOME:-$HOME/.cache}/bash/oh-my-posh-init.sh"
	_omp_bin="$(command -v oh-my-posh)"
	_omp_stale=0
	if [[ ! -f "$_omp_cache" ]]; then
		_omp_stale=1
	elif [[ -f "$_omp_config" && "$_omp_config" -nt "$_omp_cache" ]]; then
		_omp_stale=1
	elif [[ "$_omp_bin" -nt "$_omp_cache" ]]; then
		_omp_stale=1
	fi
	if [[ "$_omp_stale" -eq 1 ]]; then
		mkdir -p "$(dirname "$_omp_cache")"
		oh-my-posh init bash --config "$_omp_config" --print > "$_omp_cache"
	fi
	source "$_omp_cache"
	if [[ -r /proc/sys/kernel/random/uuid ]]; then
		read -r POSH_SESSION_ID < /proc/sys/kernel/random/uuid
		export POSH_SESSION_ID
	fi
	unset _omp_config _omp_cache _omp_bin _omp_stale
fi
