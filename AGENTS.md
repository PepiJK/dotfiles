---
title: Dotfiles
---

# Dotfiles

Cross-platform dotfiles for Arch Linux (bash) and Windows 11 (PowerShell 7).

## Setup

**Linux:** `bash setup.sh` (no arguments)
**Windows:** `.\setup.ps1 -UserName <username>` (run as Administrator)

Both scripts create symlinks (or junctions on Windows) from the target locations into this repo, so edits here are live immediately.
The setup scripts are the source of truth for link targets and platform-specific setup behavior.

## Agent guidance

Read `.agents/AGENTS.md` before editing; it defines the global coding, scope, testing, and Git rules for work in this repository.
Whenever a configuration entry is added or edited, update the `Structure` table with its source and link targets.

## Documented workflows

- Before creating a branch, read `docs/agents/branch-template.md`.
- Before creating a commit, read `docs/agents/commit-template.md`.
- Before creating an issue or work item, read `docs/agents/issue-template-guidance.md`.
- Before creating or updating a pull request, read `docs/agents/pull-request-template.md`.
- Before creating a release, read `.github/release_template.md`.
- Before locating code or doing structural or cross-component work, read `ARCHITECTURE.md`; update it in the same change when structure, components, data stores, integrations, or invariants change, and add each settled domain term to its Domain language section as `**Term**:` with a one- or two-sentence definition followed by `_Avoid_:` synonyms.
- Before working in an area, read the ADRs in `docs/adr/` that touch it and flag any conflict explicitly; record a decision without asking when it is hard to reverse, surprising without context, and the result of a real trade-off, using `docs/adr/NNNN-kebab-slug.md` with a short title and 1-3 sentences on context, decision, and why, and supersede rather than rewrite a changed decision.

## Structure

| Folder              | Config                                 | Linked to                                                                                                                                                                                                                                                                                                 |
| ------------------- | -------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `bash/`             | `.bashrc`                              | `~/.bashrc`                                                                                                                                                                                                                                                                                               |
| `copilot/`          | `settings.json`                        | `$env:COPILOT_HOME\settings.json` (Windows only)                                                                                                                                                                                                                                                                |
| `fuzzel/`           | `fuzzel.ini`                           | `~/.config/fuzzel/fuzzel.ini` (Linux only)                                                                                                                                                                                                                                                                |
| `ghostty/`          | `config`                               | `~/.config/ghostty/config`                                                                                                                                                                                                                                                                                |
| `greetd/`           | `config.toml`, `catppuccin-mocha.vtrgb`, `override.conf`, `20-quiet-printk.conf`, `pam-greetd`, `vconsole.conf` | `/etc/greetd/`, `/etc/systemd/system/greetd.service.d/override.conf`, `/etc/sysctl.d/20-quiet-printk.conf`, `/etc/pam.d/greetd`, `/etc/vconsole.conf` (Linux only, installed via `sudo` when `/etc/greetd` exists)                                                                                  |
| `gtk/`              | `gtk.css`, `settings.ini`              | `~/.config/gtk-3.0/`, `~/.config/gtk-4.0/` (Linux only; uses `adw-gtk-theme` + `gsettings`)                                                                                                                                                                                                               |
| `lazygit/`          | `config.yml` (Python diff buffer)      | `~/.config/lazygit/config.yml` (Linux) / `$XDG_CONFIG_HOME\lazygit\config.yml` (Windows)                                                                                                                                                                                                                  |
| `mako/`             | `config`                               | `~/.config/mako/config` (Linux only)                                                                                                                                                                                                                                                                      |
| `niri/`             | `config.kdl`                           | `~/.config/niri/config.kdl` (Linux only)                                                                                                                                                                                                                                                                  |
| `nvim/`             | `init.lua` (plugins, parsers, and LSP) | `~/.config/nvim/init.lua` (Linux) / `$XDG_CONFIG_HOME\nvim\init.lua` (Windows)                                                                                                                                                                                                                            |
| `oh-my-posh/`       | `*.omp.json`                           | `~/.config/oh-my-posh/` (Linux) / `$XDG_CONFIG_HOME\oh-my-posh\` (Windows)                                                                                                                                                                                                                                |
| `.agents/`          | `AGENTS.md` (global instructions)      | `~/.gemini/antigravity-cli/rules/AGENTS.md` (Linux) / `$env:COPILOT_HOME\copilot-instructions.md` (Windows)                                                                                                                                                                                                    |
| `.agents/`          | `mcp-config.json` (global MCP servers) | `~/.gemini/config/mcp_config.json` (Linux) / `$env:COPILOT_HOME\mcp-config.json` (Windows)                                                                                                                                                                                                                     |
| `.agents/skills/`   | Per-skill folders (`SKILL.md` + files) | `~/.gemini/antigravity-cli/skills/<skill>/` (Linux) / `$env:COPILOT_HOME\skills\<skill>\` (Windows junctions)                                                                                                                                                                                                  |
| `powershell/`       | `Microsoft.PowerShell_profile.ps1`     | `~\Documents\PowerShell\`, `~\Documents\WindowsPowerShell\` (Windows only)                                                                                                                                                                                    |
| `scoop/`            | `scoopfile.json`                       | Imported by `setup.ps1` via `scoop import` when buckets or apps are missing (Windows only)                                                                                                                                                                    |
| `swaylock/`         | `config`                               | `~/.config/swaylock/config` (Linux only)                                                                                                                                                                                                                      |
| `tmux/`             | `.tmux.conf`                           | `~/.tmux.conf`                                                                                                                                                                                                                                                |
| `vscode/`           | `settings.json`, `keybindings.json`    | `~/.config/Code/User/` (Linux) / `$UserAppData\Code\User\` (Windows standard profile) / `$SCOOP\persist\vscode\data\user-data\User\` (Windows Scoop portable)                                                                                                 |
| `waybar/`           | `config.jsonc`, `style.css`, `power-menu.xml`, `icons/` | `~/.config/waybar/`, `~/.local/share/icons/Papirus-Dark/16x16{,@2x}/panel` (Linux only)                                                                                                                                                                                                                                   |
| `windows-terminal/` | `settings.json`                        | `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal*\LocalState\` (Windows only, MS Store)                                                                                                                                                                     |
| `yazi/`             | `yazi.toml`, `theme.toml`, `package.toml` | `~/.config/yazi/` (Linux) / `$UserAppData\yazi\config\` (Windows)                                                                                                                                                                                             |

## Platform notes

- **tmux:** shared config, Windows-only settings guarded with `if-shell 'if ($env:OS -ne "Windows_NT") { exit 1 }'`. On Windows, psmux is used instead of native tmux, and `setup.ps1` creates a `$UserHome\.psmux` junction pointing to `$env:XDG_CONFIG_HOME\psmux`.
- **oh-my-posh:** two themes — `star-ghostty.omp.json` for Ghostty (Linux), `star-win-term.omp.json` for Windows Terminal. On Windows, `EnsureScoopAppDataJunctions` links `%LOCALAPPDATA%\oh-my-posh` to `$SCOOP\AppData\Local\oh-my-posh`.
- **Windows setup** must run as Administrator to create symlinks and junctions, validates that all required user environment variables in `$RequiredEnv` exist and point to valid paths (`SCOOP`, `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_CACHE_HOME`, `XDG_STATE_HOME`, `XDG_BIN_HOME`, `XDG_RUNTIME_DIR`, `NUGET_PACKAGES`, `GH_CONFIG_DIR`, `AZURE_CONFIG_DIR`, `COPILOT_HOME`, `TEMP`, `TMP`, `NPM_CONFIG_CACHE`, `NPM_CONFIG_PREFIX`, `NPM_CONFIG_USERCONFIG`, `NPM_CONFIG_GLOBALCONFIG`, `VSCODE_EXTENSIONS`, `VSCODE_AGENT_FOLDER`, `VSCODE_CLI_DATA_DIR`), syncs missing Scoop buckets/apps from `scoop/scoopfile.json` via `scoop import`, and reports missing non-Scoop prerequisites (Scoop, Windows Terminal, VS Code, GitHub Copilot CLI, Yazi flavor).
- **PowerShell profile** and **Windows Terminal** are Windows-only; no Linux equivalents in this repo.
- **Wayland desktop** (`fuzzel/`, `greetd/`, `gtk/`, `mako/`, `niri/`, `swaylock/`, `waybar/`) is Linux-only; handled only by `setup.sh` (`greetd/` files are installed into `/etc/greetd/`, `/etc/systemd/system/greetd.service.d/`, `/etc/sysctl.d/`, `/etc/pam.d/`, and `/etc/vconsole.conf` with `644` permissions via `sudo` when `/etc/greetd` exists; `gtk/` links into `~/.config/gtk-3.0/` and `~/.config/gtk-4.0/` and sets `gsettings` for `adw-gtk3-dark` + `prefer-dark`).
- **VS Code** is linked to `~/.config/Code/User/` on Linux and to both `$UserAppData\Code\User\` (standard profile) and `$SCOOP\persist\vscode\data\user-data\User\` (Scoop portable) on Windows.

## Conventions

- **Theme:** Prefer **Catppuccin Mocha** everywhere (terminals, editors, multiplexer, prompt, and Wayland desktop apps).
- Never add platform-specific logic directly into shared configs — use guards (`if-shell`, `$IsWindows`, etc.) or separate files.
- Keep cross-platform link definitions in sync between `setup.sh` and `setup.ps1`; platform-specific configs belong only in the applicable script.
- All files use LF line endings, tabs for indentation (spaces for YAML), UTF-8, and a final newline — enforced via `.editorconfig` (present in the repo root).
- **AI coding agents:** Linux is the home setup and uses **Google Antigravity** (no Copilot); Windows is the work setup and uses **GitHub Copilot** (no Antigravity/Gemini). Each platform links global instructions and skills to a single global target so agents do not load them twice. On Windows, `setup.ps1` also junctions `$UserHome\.copilot` to `$env:COPILOT_HOME` (when they differ) so VS Code Agent Mode reads the same instructions and skills as Copilot CLI.
- **`.agents/`** contains `AGENTS.md` (global context, linked to `~/.gemini/antigravity-cli/rules/AGENTS.md` on Linux and `$env:COPILOT_HOME\copilot-instructions.md` on Windows) and `mcp-config.json` (global MCP servers, linked to `~/.gemini/config/mcp_config.json` on Linux and `$env:COPILOT_HOME\mcp-config.json` on Windows).
- **`.agents/skills/`** contains one folder per repository-managed skill (e.g. `pepi-unslop`, `pepi-project-setup`, `pepi-interview`, `pepi-visualize`, `pepi-show-me`, `pepi-retro`, listed explicitly in `setup.sh`/`setup.ps1`). Each folder contains `SKILL.md` and any supporting files, and is linked as a whole into `~/.gemini/antigravity-cli/skills/<skill>/` on Linux and `$env:COPILOT_HOME\skills\<skill>\` on Windows.

## Validation

- This repository has no build, test, or lint configuration.
- For setup or instruction changes, run `bash -n setup.sh`, a syntax-only PowerShell parse of `setup.ps1`, and `git diff --check`. Do not execute the setup scripts as validation because they replace destination paths.
