#!/usr/bin/env bash

echo "Setting up symlinks..."

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

link() {
	local src="$1"
	local dst="$2"

	if [[ "$src" != /* ]]; then
		src="$DOTFILES/$src"
	fi

	mkdir -p "$(dirname "$dst")"
	rm -rf "$dst"
	ln -s "$src" "$dst"
	echo "LINK  $dst -> $src"

}

# Bash
link "bash/.bashrc" "$HOME/.bashrc"

# Ghostty
link "ghostty/config" "$HOME/.config/ghostty/config"

# Oh My Posh
link "oh-my-posh/star-ghostty.omp.json" "$HOME/.config/oh-my-posh/star-ghostty.omp.json"
link "oh-my-posh/star-win-term.omp.json" "$HOME/.config/oh-my-posh/star-win-term.omp.json"

# AI Agents (Google Antigravity & GitHub Copilot)
link ".agents/AGENTS.md" "$HOME/.gemini/antigravity-cli/rules/AGENTS.md"
link ".agents/AGENTS.md" "$HOME/.github/copilot-instructions.md"
link ".agents/AGENTS.md" "$HOME/.agents/AGENTS.md"
link "copilot/settings.json" "${COPILOT_HOME:-$HOME/.copilot}/settings.json"

# AI Agent Skills (Google Antigravity & GitHub Copilot)
for skill in pepi-unslop pepi-project-setup pepi-interview pepi-visualize pepi-show-me pepi-retro; do
	link ".agents/skills/$skill" "$HOME/.gemini/antigravity-cli/skills/$skill"
	link ".agents/skills/$skill" "$HOME/.agents/skills/$skill"
done

# Tmux
link "tmux/.tmux.conf" "$HOME/.tmux.conf"

# Lazygit
link "lazygit/config.yml" "$HOME/.config/lazygit/config.yml"
link "lazygit/extdiff.sh" "$HOME/.config/lazygit/extdiff.sh"

# Neovim
link "nvim/init.lua" "$HOME/.config/nvim/init.lua"

# VS Code (Linux path)
VSCODE_DIR="$HOME/.config/Code/User"
link "vscode/settings.json" "$VSCODE_DIR/settings.json"
link "vscode/keybindings.json" "$VSCODE_DIR/keybindings.json"

# Wayland desktop (Linux only)
link "fuzzel/fuzzel.ini" "$HOME/.config/fuzzel/fuzzel.ini"
link "mako/config" "$HOME/.config/mako/config"
link "niri/config.kdl" "$HOME/.config/niri/config.kdl"
link "swaylock/config" "$HOME/.config/swaylock/config"
link "waybar/config.jsonc" "$HOME/.config/waybar/config.jsonc"
link "waybar/style.css" "$HOME/.config/waybar/style.css"

echo "Done."
