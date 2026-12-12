# shellcheck shell=bash
# shellcheck source=/dev/null

# ----------------------------
# functions and shell-agnostic
# ----------------------------

function virtual_env_activate() {
	if [[ -n "$VIRTUAL_ENV" ]]; then
		# check the current folder belong to earlier VIRTUAL_ENV folder
		parentdir="$(dirname "$VIRTUAL_ENV")"
		if [[ "$PWD"/ != "$parentdir"/* ]]; then
			# $VIRTUAL_ENV can be inherited by subshells that never sourced
			# activate, so deactivate (defined by activate) may not exist.
			if declare -f deactivate > /dev/null; then
				deactivate
			else
				unset VIRTUAL_ENV
			fi
		fi
	fi

	if [ -f .python-version ] && [ ! -d ./.venv ]; then
		uv venv
	fi

	if [[ -z "$VIRTUAL_ENV" ]]; then
		# if .venv folder is found then activate the vitualenv
		if [ -d ./.venv ] && [ -f ./.venv/bin/activate ]; then
			source ./.venv/bin/activate

			# if pyproject.toml is found then sync the virtualenv
			if [[ -f pyproject.toml ]]; then
				uv sync --all-groups
			fi
		fi
	fi
}

function zsh_completion() {
	# Set up FPATH for completions - prefer home-manager, then Nix profile, then Homebrew
	if [ -d ~/.local/state/home-manager/gcroots/current-home/home-path/share/zsh/site-functions ]; then
		export FPATH=~/.local/state/home-manager/gcroots/current-home/home-path/share/zsh/site-functions:$FPATH
	fi
	if [ -d ~/.nix-profile/share/zsh/site-functions ]; then
		export FPATH=~/.nix-profile/share/zsh/site-functions:$FPATH
	fi

	if [ -n "$brew_prefix" ]; then
		export FPATH=$brew_prefix/share/zsh/site-functions:$FPATH
	elif [[ "$OSTYPE" == "darwin"* ]]; then
		echo "⚠️ Warning: Homebrew not found on macOS - some shell features may not work properly" >&2
	fi

	# Load zsh plugins - prefer home-manager, then Nix profile, fallback to Homebrew
	if [ -f ~/.local/state/home-manager/gcroots/current-home/home-path/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]; then
		source ~/.local/state/home-manager/gcroots/current-home/home-path/share/zsh-autosuggestions/zsh-autosuggestions.zsh
	elif [ -f ~/.nix-profile/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]; then
		source ~/.nix-profile/share/zsh-autosuggestions/zsh-autosuggestions.zsh
	elif [ -f "$brew_prefix/share/zsh-autosuggestions/zsh-autosuggestions.zsh" ]; then
		source "$brew_prefix/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
	else
		echo "⚠️ Warning: zsh-autosuggestions not found" >&2
	fi

	if [ -f ~/.local/state/home-manager/gcroots/current-home/home-path/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]; then
		source ~/.local/state/home-manager/gcroots/current-home/home-path/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
	elif [ -f ~/.nix-profile/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]; then
		source ~/.nix-profile/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
	elif [ -f "$brew_prefix/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]; then
		source "$brew_prefix/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
	else
		echo "⚠️ Warning: zsh-syntax-highlighting not found" >&2
	fi

	if [ -f "$brew_prefix/share/google-cloud-sdk" ]; then
		source "$brew_prefix/share/google-cloud-sdk/path.zsh.inc"
		source "$brew_prefix/share/google-cloud-sdk/completion.zsh.inc"
	fi

	if [[ -f ~/.orbstack/bin/docker ]]; then
		source ~/.orbstack/shell/init.zsh 2>/dev/null || :
	fi

	export FPATH=$DOTFILES/work/zsh/site-functions:$FPATH

	# Makefile completion
	zstyle ':completion:*:*:make:*' tag-order 'targets'
	zstyle ':completion:*:make:*:targets' call-command true

  # mkdir -p ~/.zfunc
  # pass-cli completions zsh > ~/.zfunc/_pass-cli

	autoload -Uz compinit
	compinit
}

function bash_completion() {
	if [ -f "$brew_prefix/share/google-cloud-sdk" ]; then
		source "$brew_prefix/share/google-cloud-sdk/path.bash.inc"
		source "$brew_prefix/share/google-cloud-sdk/completion.bash.inc"
	fi
}

# mise's own precmd/PROMPT_COMMAND hook re-prepends its shims on every prompt
# redraw, so a one-time add_to_path would only win until the next prompt.
# Registered after mise's hook (see shell-specific configuration below), this
# re-prepends Rex's bin dir on every redraw too, keeping it first. No-ops via
# add_to_path when $REX_BIN_DIR is unset (i.e. outside Rex's terminal).
function _rex_path_prepend() {
	add_to_path prepend "$REX_BIN_DIR"
}

# ----------------------------
# Nix
# ----------------------------

# Source Nix daemon to make nix commands available in PATH
# Moved from .zprofile to maintain centralized shell configuration
if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
	source '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
fi

# HACK: Ensure shell/bin comes before ~/.nix-profile/bin in PATH
add_to_path prepend "$DOTFILES/shell/bin" # personal and custom scripts

# ----------------------------
# globals
# ----------------------------

brew_prefix="$DOTFILES_BREW_PREFIX"
shell="$DOTFILES_SHELL"

# ----------------------------
# shell-agnostic configuration
# ----------------------------

if [ -f ~/.cargo/env ]; then
	source "$HOME/.cargo/env"
fi

if [ -n "$brew_prefix" ] || [ -d "/nix/store" ]; then
	eval "$(atuin init "$shell" --disable-up-arrow)"
	eval "$(direnv hook "$shell")"
	eval "$(mise activate "$shell")"
	eval "$(zoxide init "$shell")"
	eval "$(starship init "$shell")"
fi

# Default container backend: podman, with its socket resolved fresh each
# shell (see docker-backend) instead of a hardcoded path that goes stale
# when podman moves it. Swap for a session with `eval "$(docker-backend env
# docker)"` (or orbstack/socktainer).
if command -v podman > /dev/null 2>&1; then
	eval "$(docker-backend env podman)" 2>/dev/null
fi

# load ~/.security/.soloio_ent_lic_exports file if it exists (no warning if absent)
if [ -f "$HOME/.security/.soloio_ent_lic_exports" ]; then
	set -a
	# shellcheck source=/dev/null
	source "$HOME/.security/.soloio_ent_lic_exports"
	set +a
fi

# warn if the commit signature verification trust file is missing (see ~/.gitconfig_signing)
if [ ! -f "$HOME/.config/git/allowed_signers" ]; then
	echo "Warning: $HOME/.config/git/allowed_signers does not exist (commit signature verification will not work)"
fi

# ----------------------------
# shell-specific configuration
# ----------------------------

if [[ $shell == "zsh" ]]; then
	zsh_completion
	if [ -n "$brew_prefix" ]; then
		source <(fzf --zsh)
	fi

	# Registered after mise activate's own precmd hook above, so ours runs
	# last in the same cycle and Rex's bin dir stays first in PATH
	autoload -Uz add-zsh-hook
	add-zsh-hook precmd _rex_path_prepend

	# Default WORDCHARS includes "/", so backward-kill-word (Ctrl+W) treats a
	# whole path as one word instead of stopping at each path segment.
	WORDCHARS=${WORDCHARS//\//}

	# Vanilla zsh ships no bindings for these xterm-style CSI sequences (only
	# oh-my-zsh/prezto add them), so Delete/Home/End land unbound and the
	# trailing byte of the sequence (e.g. "~" for Delete) gets self-inserted.
	zmodload zsh/terminfo
	# shellcheck disable=SC2154 # terminfo is a zsh assoc array from zmodload above, not a bash var
	bindkey "${terminfo[kdch1]}" delete-char
	# shellcheck disable=SC2154
	bindkey "${terminfo[khome]}" beginning-of-line
	# shellcheck disable=SC2154
	bindkey "${terminfo[kend]}" end-of-line

elif [[ $shell == "bash" ]]; then
	bash_completion
	if [ -n "$brew_prefix" ]; then
		eval "$(fzf --bash)"
	fi

	# Appended after mise's own PROMPT_COMMAND entry above, so ours runs last
	# in the same cycle and Rex's bin dir stays first in PATH
	PROMPT_COMMAND="${PROMPT_COMMAND};_rex_path_prepend"

fi

# ----------------------------------
# overrides
# ----------------------------------

function cd() {
	builtin cd "$@" || return
	virtual_env_activate
}
cd . # trigger cd overrides when shell starts

function z() {
	__zoxide_z "$@" && cd . || return
}

function zi() {
	__zoxide_zi "$@" && cd . || return

}
