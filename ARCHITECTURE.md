---
title: Architecture
---

# Architecture

## Project Structure

- `.agents/` — Agent instructions, global MCP server configuration, and repository-managed skills for Google Antigravity and GitHub Copilot.
- `.github/` — GitHub issue and pull-request templates.
- `bash/` — Bash startup configuration.
- `copilot/` — GitHub Copilot CLI settings and LSP configuration (Windows only).
- `docs/` — Workflow guidance and architecture decisions.
- `fuzzel/` — Fuzzel Wayland application launcher configuration (Linux only).
- `ghostty/` — Ghostty terminal configuration.
- `greetd/` — greetd + tuigreet Wayland display manager configuration, Catppuccin Mocha TTY palette, systemd drop-in, PAM keyring unlock, quiet printk sysctl, and console font config (Linux only).
- `gtk/` — GTK 3 and GTK 4 / libadwaita Catppuccin Mocha color overrides and `adw-gtk3-dark` settings (Linux only).
- `lazygit/` — Lazygit configuration.
- `mako/` — Mako Wayland notification daemon configuration (Linux only).
- `niri/` — Niri Wayland compositor configuration (Linux only).
- `nvim/` — Neovim setup and plugin configuration.
- `oh-my-posh/` — Prompt themes for Ghostty and Windows Terminal.
- `powershell/` — Windows PowerShell profile.
- `scoop/` — Windows Scoop bucket and app manifest (`scoopfile.json`) synced by `setup.ps1`.
- `swaylock/` — Swaylock Wayland screen locker configuration (Linux only).
- `tmux/` — Shared tmux/psmux configuration.
- `vscode/` — Visual Studio Code settings and keybindings.
- `waybar/` — Waybar Wayland status bar configuration and stylesheet (Linux only).
- `windows-terminal/` — Windows Terminal settings.
- `yazi/` — Yazi terminal file manager configuration, Catppuccin Mocha theme, and package manifest.

## High-Level System Diagram

```mermaid
flowchart LR
    Repository["Dotfiles repository"] --> LinuxSetup["setup.sh"]
    Repository --> WindowsSetup["setup.ps1"]
    LinuxSetup --> LinuxTargets["Linux user configuration paths"]
    WindowsSetup --> WindowsTargets["Windows user, XDG, and Scoop paths"]
    LinuxSetup --> AgentTargets["AI agent instructions and skills"]
    WindowsSetup --> AgentTargets
```

## Core Components

- `setup.sh` is the Linux installer entry point. It creates symlinks from repository configurations to the user's home and application configuration paths.
- `setup.ps1` is the Windows installer entry point. It targets a named user, requires Administrator privileges plus Scoop and XDG environment variables, creates symlinks and application-data junctions, and reports missing prerequisites. It installs missing buckets and apps from `scoop/scoopfile.json` only when the process SID matches the target user's SID. A separate administrator gets commands for the target user to run so Scoop operates on its Git repositories under the owning account.
- The Bash and PowerShell profiles are interactive shell entry points. They load prompt and runtime tooling and expose command shortcuts.
- The terminal, editor, multiplexer, and prompt folders contain settings consumed by their respective applications; Neovim also bootstraps its plugins at startup.

## Architectural invariants

- **Theme consistency:** All themed applications (terminals, editors, multiplexer, prompt, and Wayland desktop components) standardize on **Catppuccin Mocha**.
- `setup.sh` and `setup.ps1` remain the source of truth for configuration-to-target mappings; shared configuration targets stay aligned across platforms.
- Repository configuration is the live source: setup scripts create links or junctions rather than independent copies.
- Platform-specific behavior stays behind guards in shared configuration or in a platform-specific configuration file.
- The shared `.tmux.conf` holds common settings and Linux TPM plugins, while `.psmux.conf` sources `~/.tmux.conf` and layers Windows-only psmux settings and PPM plugins so TPM and PPM only scan their own platform's plugins.

## Data Stores

- tmux-resurrect/psmux-resurrect, with tmux-continuum/psmux-continuum, persists multiplexer session state in user-local files. No application database, cache, or queue is configured.

## External Integrations

- **Setup runtime:** Windows setup depends on Scoop, the Windows registry's Shell Folders lookup, and validated environment variables for XDG paths (`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_CACHE_HOME`, `XDG_STATE_HOME`, `XDG_BIN_HOME`, `XDG_RUNTIME_DIR`), tooling storage (`NUGET_PACKAGES`, `NUGET_HTTP_CACHE_PATH`, `NUGET_PLUGINS_CACHE_PATH`, `DOTNET_CLI_HOME`, `GH_CONFIG_DIR`, `AZURE_CONFIG_DIR`, `AZURE_DEVOPS_CACHE_DIR`, `COPILOT_HOME`, `COPILOT_CACHE_HOME`, `NPM_CONFIG_CACHE`, `NPM_CONFIG_PREFIX`, `NPM_CONFIG_USERCONFIG`, `NPM_CONFIG_GLOBALCONFIG`, `VSCODE_EXTENSIONS`, `VSCODE_AGENT_FOLDER`, `VSCODE_CLI_DATA_DIR`), and temp directories (`TEMP`, `TMP`). When `ASPIRE_HOME` exists, it also junctions `$UserHome\.aspire` to `$env:XDG_DATA_HOME\aspire`.
- **Shell tooling:** The Bash and PowerShell profiles initialize `fnm` and Oh My Posh; Bash also loads Angular CLI (`ng`) completions. Shortcuts invoke Lazygit, Neovim, Yazi (`y` cwd-on-exit wrapper), Claude (`claude`), and GitHub Copilot CLI (`copilot`).
- **Yazi:** Uses `package.toml` (`ya pkg install`) to install the `yazi-rs/flavors:catppuccin-mocha` flavor referenced by `theme.toml`.
- **Agent hosts:** Linux (home setup) deploys instructions (`AGENTS.md`), skills (`skills/`), and global MCP servers (`mcp_config.json`) to Google Antigravity's shared global config (`~/.gemini/config/`) so both Antigravity CLI and Antigravity App read the same location; Windows (work setup) deploys instructions, global MCP servers (`mcp-config.json`), and skills to GitHub Copilot CLI (`$env:COPILOT_HOME`) and junctions `$UserHome\.copilot` to `$env:COPILOT_HOME` when they differ so VS Code Agent Mode reads the same location. Each platform links to a single global location to avoid duplicate loading.
- **Terminal and multiplexer tooling:** The settings target Ghostty, Windows Terminal, tmux, and psmux. Windows Terminal integrates profiles from WSL, Azure Cloud Shell, and Visual Studio. Linux tmux uses TPM with tmux-sensible, tmux-resurrect, tmux-continuum, and catppuccin/tmux; Windows psmux uses PPM with psmux-sensible, psmux-resurrect, psmux-continuum, and psmux-theme-catppuccin.
- **Lazygit:** Editor actions use Neovim via `os.editPreset: "nvim"`. The shared config uses Python 3 (`python`) to buffer Git's native diff in memory so Git can release mapped files while Lazygit shows the first page. This prevents Windows error 1224 when saving those files.
- **Neovim:** `lazy.nvim` bootstraps catppuccin/nvim, Comment.nvim, nvim-treesitter, nvim-lspconfig, nvim-cmp (cmp-nvim-lsp, cmp-buffer, cmp-path, cmp-cmdline, LuaSnip, cmp_luasnip, and friendly-snippets), Telescope (with plenary), neo-tree.nvim (with nui.nvim and nvim-web-devicons), which-key, gitsigns, and lualine (with nvim-web-devicons). Missing Tree-sitter parsers are installed on demand using tree-sitter-cli and a C compiler. It enables the Angular (`angularls`) and TypeScript (`ts_ls`) language servers, which must be installed separately.
- **Other editors and schemas:** VS Code settings integrate Prettier, the C# formatter, VSCodeVim, Material Icon Theme, and GitHub Copilot. VS Code trusts schema sources at `aka.ms`, `developer.microsoft.com`, `json-schema.org`, `json.schemastore.org`, `raw.githubusercontent.com`, `schemastore.azurewebsites.net`, and `www.schemastore.org`; Oh My Posh themes also use the raw GitHub schema.

## Deployment & Infrastructure

The repository is installed locally per user, not built as an application. `setup.sh` maps configurations into Linux home and `.config` paths. `setup.ps1 -UserName` maps them into Windows user, XDG, Scoop-managed, and Windows Terminal paths; it runs elevated. No hosted application infrastructure is defined here.

## Security Considerations

The setup scripts replace existing target paths before linking repository content, so their mappings must remain correct. Windows installation is privileged and acts on the explicitly selected user profile; configuration flows from the repository to local user settings, with no service-facing application boundary.

## Domain language

- **Link source**: A tracked configuration file or directory that setup exposes in an application profile. _Avoid_: installed copy.
- **Link target**: A user-profile path linked to a repository source. _Avoid_: copied config.
- **Platform-specific config**: A separate file or guarded section used only on one operating system, selected by the corresponding setup script. _Avoid_: override.
