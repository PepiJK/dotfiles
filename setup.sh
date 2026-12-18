#!/usr/bin/env bash
set -euo pipefail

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

# AI Agents (Google Antigravity — Linux home setup)
link ".agents/AGENTS.md" "$HOME/.gemini/antigravity-cli/rules/AGENTS.md"
link ".agents/mcp-config.json" "$HOME/.gemini/config/mcp_config.json"

# AI Agent Skills (Google Antigravity)
for skill in pepi-unslop pepi-project-setup pepi-interview pepi-retro pepi-full-implement pepi-babysit-pr pepi-review-loop; do
	link ".agents/skills/$skill" "$HOME/.gemini/antigravity-cli/skills/$skill"
done

# Tmux
link "tmux/.tmux.conf" "$HOME/.tmux.conf"

# Lazygit
link "lazygit/config.yml" "$HOME/.config/lazygit/config.yml"

# Neovim
link "nvim/init.lua" "$HOME/.config/nvim/init.lua"

# Yazi
link "yazi/yazi.toml" "$HOME/.config/yazi/yazi.toml"
link "yazi/theme.toml" "$HOME/.config/yazi/theme.toml"
link "yazi/package.toml" "$HOME/.config/yazi/package.toml"

# VS Code (Linux path)
VSCODE_DIR="$HOME/.config/Code/User"
link "vscode/settings.json" "$VSCODE_DIR/settings.json"
link "vscode/keybindings.json" "$VSCODE_DIR/keybindings.json"

# Wayland desktop (Linux only)
link "fuzzel/fuzzel.ini" "$HOME/.config/fuzzel/fuzzel.ini"
link "gtk/gtk.css" "$HOME/.config/gtk-3.0/gtk.css"
link "gtk/settings.ini" "$HOME/.config/gtk-3.0/settings.ini"
link "gtk/gtk.css" "$HOME/.config/gtk-4.0/gtk.css"
link "gtk/settings.ini" "$HOME/.config/gtk-4.0/settings.ini"
link "mako/config" "$HOME/.config/mako/config"
link "niri/config.kdl" "$HOME/.config/niri/config.kdl"
link "swaylock/config" "$HOME/.config/swaylock/config"
link "waybar/config.jsonc" "$HOME/.config/waybar/config.jsonc"
link "waybar/style.css" "$HOME/.config/waybar/style.css"
link "waybar/power-menu.xml" "$HOME/.config/waybar/power-menu.xml"
link "waybar/icons" "$HOME/.config/waybar/icons"
link "waybar/icons/panel" "$HOME/.local/share/icons/Papirus-Dark/16x16/panel"
link "waybar/icons/panel" "$HOME/.local/share/icons/Papirus-Dark/16x16@2x/panel"

if command -v gsettings >/dev/null 2>&1; then
	gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
	gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark'
	gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark'
	if gsettings list-schemas | grep -qx 'org.gnome.nautilus.list-view'; then
		gsettings set org.gnome.nautilus.list-view default-zoom-level 'medium'
	fi
fi

install_system() {
	local src="$DOTFILES/$1"
	local dst="$2"
	SYSTEM_FILE_CHANGED=0

	if [[ -L "$dst" ]] || ! cmp -s "$src" "$dst" 2>/dev/null; then
		sudo install -Dm 644 "$src" "$dst"
		echo "COPY  $dst <- $src"
		SYSTEM_FILE_CHANGED=1
	fi
}

# Display manager (Linux only, system-level; installed with 644 when /etc/greetd exists)
if [[ -d /etc/greetd ]]; then
	install_system "greetd/config.toml" "/etc/greetd/config.toml"
	install_system "greetd/catppuccin-mocha.vtrgb" "/etc/greetd/catppuccin-mocha.vtrgb"
	install_system "greetd/override.conf" "/etc/systemd/system/greetd.service.d/override.conf"
	if [[ "$SYSTEM_FILE_CHANGED" -eq 1 ]]; then
		sudo systemctl daemon-reload
	fi
	install_system "greetd/20-quiet-printk.conf" "/etc/sysctl.d/20-quiet-printk.conf"
	install_system "greetd/pam-greetd" "/etc/pam.d/greetd"
	install_system "greetd/vconsole.conf" "/etc/vconsole.conf"
fi

# Check post-install tools and packages
missing_prereqs=()
if ! command -v oh-my-posh >/dev/null 2>&1; then
	missing_prereqs+=("Oh My Posh - install from https://ohmyposh.dev/docs/installation/linux")
fi
if ! command -v fnm >/dev/null 2>&1; then
	missing_prereqs+=("fnm - install from https://github.com/Schniz/fnm")
fi
if ! command -v chrome-devtools-mcp >/dev/null 2>&1; then
	missing_prereqs+=("Chrome DevTools MCP - install with: npm install -g chrome-devtools-mcp")
fi
if [[ ! -d "$HOME/.config/yazi/flavors/catppuccin-mocha.yazi" ]]; then
	missing_prereqs+=("Yazi catppuccin-mocha flavor - install with: ya pkg install")
fi
if [[ ! -d "$HOME/.tmux/plugins/tpm" ]]; then
	missing_prereqs+=("Tmux Plugin Manager (TPM) - install with: git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm")
fi
if [[ ! -d "/usr/share/icons/Papirus-Dark" ]]; then
	missing_prereqs+=("Papirus-Dark icon theme - install with: sudo pacman -S papirus-icon-theme")
fi

if [[ "${#missing_prereqs[@]}" -gt 0 ]]; then
	echo ""
	echo "Missing tools or packages:"
	for item in "${missing_prereqs[@]}"; do
		echo "  - $item"
	done
fi

echo "Done."
