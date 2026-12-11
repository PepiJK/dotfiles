#Requires -RunAsAdministrator

param(
	[Parameter(Mandatory)]
	[string]$UserName
)

Write-Host "Setting up symlinks..."

$Dotfiles = Split-Path -Parent $MyInvocation.MyCommand.Path

$UserHome = "C:\Users\$UserName"
if (-not (Test-Path $UserHome)) {
	Write-Error "User profile directory not found: $UserHome"
	exit 1
}
$UserLocalAppData = "$UserHome\AppData\Local"
$UserAppData = "$UserHome\AppData\Roaming"

# Resolve the actual Documents folder (may be redirected to OneDrive)
$UserSID = (New-Object System.Security.Principal.NTAccount($UserName)).Translate([System.Security.Principal.SecurityIdentifier]).Value
$UserDocuments = (Get-ItemProperty "Registry::HKEY_USERS\$UserSID\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders" -ErrorAction SilentlyContinue).Personal
if (-not $UserDocuments) {
	$UserDocuments = "$UserHome\Documents"
}

# Variable name -> expected path (relative to $env:SCOOP) used in the example fix script
$RequiredEnv = [ordered]@{
	SCOOP                   = ""
	XDG_CONFIG_HOME         = ".config"
	XDG_DATA_HOME           = ".local\share"
	XDG_CACHE_HOME          = ".cache"
	XDG_STATE_HOME          = ".local\state"
	XDG_BIN_HOME            = ".local\bin"
	XDG_RUNTIME_DIR         = ".local\run"
	NUGET_PACKAGES          = "persist\nuget\packages"
	GH_CONFIG_DIR           = ".config\gh"
	AZURE_CONFIG_DIR        = ".config\azure"
	COPILOT_HOME            = ".copilot"
	TEMP                    = "temp"
	TMP                     = "temp"
	NPM_CONFIG_CACHE        = "npm-cache"
	NPM_CONFIG_PREFIX       = "npm-global"
	NPM_CONFIG_USERCONFIG   = ".config\npm\user.npmrc"
	NPM_CONFIG_GLOBALCONFIG = ".config\npm\global.npmrc"
	VSCODE_EXTENSIONS       = ".vscode-extensions"
	VSCODE_AGENT_FOLDER     = ".vscode-server"
	VSCODE_CLI_DATA_DIR     = ".vscode-server\cli"
}

$MissingEnv = @()
$UserEnvKey = "Registry::HKEY_USERS\$UserSID\Environment"
foreach ($name in $RequiredEnv.Keys) {
	# The elevated session may not see variables of the target user, so fall back to their persisted ones
	$value = (Get-Item "Env:$name" -ErrorAction SilentlyContinue).Value
	if (-not $value) {
		$value = (Get-ItemProperty $UserEnvKey -Name $name -ErrorAction SilentlyContinue).$name
	}
	if ($value) {
		Set-Item "Env:$name" $value
	}
	$isUnset = -not $value
	$isMissingPath = $value -and -not (Test-Path $value)
	if ($isUnset -or $isMissingPath) {
		$MissingEnv += $name
	}
}

if ($MissingEnv.Count -gt 0) {
	Write-Host "Missing or invalid environment variables (unset or path does not exist):" -ForegroundColor Red
	$MissingEnv | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
	Write-Host "`nExample script to fix them (adjust the root, run in PowerShell, then open a new terminal):`n"
	Write-Host '$Root = "C:\Program Files\EigeneProgramme"'
	foreach ($name in $MissingEnv) {
		$rel = $RequiredEnv[$name]
		if ($rel) {
			Write-Host "[Environment]::SetEnvironmentVariable('$name', `"`$Root\$rel`", 'User')"
		} else {
			Write-Host "[Environment]::SetEnvironmentVariable('$name', `$Root, 'User')"
		}
	}
	Write-Host "`nMake sure the directories exist (create them or install the tools via Scoop)."
	exit 1
}
$UserProfilePath = "$UserDocuments\PowerShell\Microsoft.PowerShell_profile.ps1"
$UserProfilePath51 = "$UserDocuments\WindowsPowerShell\Microsoft.PowerShell_profile.ps1"

function Link {
	param (
		[string]$Src,
		[string]$Dst
	)

	$FullSrc = $Src
	if (-not [System.IO.Path]::IsPathRooted($Src)) {
		$FullSrc = Join-Path $Dotfiles $Src
	}

	$Parent = Split-Path -Parent $Dst
	if (-not (Test-Path $Parent)) {
		New-Item -ItemType Directory -Path $Parent -Force | Out-Null
	}

	if (Test-Path $Dst) {
		Remove-Item $Dst -Force
	}

	New-Item -ItemType SymbolicLink -Path $Dst -Target $FullSrc | Out-Null
	Write-Host "LINK  $Dst -> $FullSrc"
}

function LinkJunction {
	param (
		[string]$Src,
		[string]$Dst
	)

	$FullSrc = Join-Path $Dotfiles $Src

	$Parent = Split-Path -Parent $Dst
	if (-not (Test-Path $Parent)) {
		New-Item -ItemType Directory -Path $Parent -Force | Out-Null
	}

	if (Test-Path $Dst) {
		Remove-Item $Dst -Force -Recurse
	}

	New-Item -ItemType Junction -Path $Dst -Target $FullSrc | Out-Null
	Write-Host "JUNCTION  $Dst -> $FullSrc"
}

function EnsureScoopAppDataJunctions {
	$mappings = @(
		@{ Src = "$UserLocalAppData\oh-my-posh"; Dst = "$env:SCOOP\AppData\Local\oh-my-posh" }
	)

	foreach ($mapping in $mappings) {
		$srcParent = Split-Path -Parent $mapping.Src
		if (-not (Test-Path $srcParent)) {
			New-Item -ItemType Directory -Path $srcParent -Force | Out-Null
		}

		$dstParent = Split-Path -Parent $mapping.Dst
		if (-not (Test-Path $dstParent)) {
			New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
		}

		if (-not (Test-Path $mapping.Dst)) {
			New-Item -ItemType Directory -Path $mapping.Dst -Force | Out-Null
		}

		if (Test-Path $mapping.Src) {
			Remove-Item $mapping.Src -Force -Recurse
		}

		New-Item -ItemType Junction -Path $mapping.Src -Target $mapping.Dst | Out-Null
		Write-Host "JUNCTION  $($mapping.Src) -> $($mapping.Dst)"
	}
}

# PowerShell profile (PS 7)
Link "powershell\Microsoft.PowerShell_profile.ps1" $UserProfilePath
# PowerShell profile (PS 5.1)
Link "powershell\Microsoft.PowerShell_profile.ps1" $UserProfilePath51

# Oh My Posh
Link "oh-my-posh\star-ghostty.omp.json" "$env:XDG_CONFIG_HOME\oh-my-posh\star-ghostty.omp.json"
Link "oh-my-posh\star-win-term.omp.json" "$env:XDG_CONFIG_HOME\oh-my-posh\star-win-term.omp.json"

# Windows Terminal (MS Store)
Link "windows-terminal\settings.json" "$UserLocalAppData\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"

# Windows Terminal Preview (MS Store, same settings as stable)
Link "windows-terminal\settings.json" "$UserLocalAppData\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json"

# AI Agents (Google Antigravity & GitHub Copilot)
Link ".agents\AGENTS.md" "$UserHome\.gemini\antigravity-cli\rules\AGENTS.md"
Link ".agents\AGENTS.md" "$env:COPILOT_HOME\copilot-instructions.md"
Link ".agents\AGENTS.md" "$UserHome\.agents\AGENTS.md"
Link "copilot\settings.json" "$env:COPILOT_HOME\settings.json"

# AI Agent Skills (Google Antigravity & GitHub Copilot)
$AgentSkills = @("pepi-unslop", "pepi-project-setup", "pepi-interview", "pepi-visualize", "pepi-show-me", "pepi-retro")
foreach ($skill in $AgentSkills) {
	$skillDir = ".agents\skills\$skill"
	LinkJunction $skillDir "$UserHome\.gemini\antigravity-cli\skills\$skill"
	LinkJunction $skillDir "$UserHome\.agents\skills\$skill"
	LinkJunction $skillDir "$env:COPILOT_HOME\skills\$skill"
}

# Tmux
Link "tmux\.tmux.conf" "$UserHome\.tmux.conf"

# Lazygit
Link "lazygit\config.yml" "$env:XDG_CONFIG_HOME\lazygit\config.yml"
Link "lazygit\extdiff.sh" "$env:XDG_CONFIG_HOME\lazygit\extdiff.sh"

# Neovim
Link "nvim\init.lua" "$env:XDG_CONFIG_HOME\nvim\init.lua"

# Yazi
Link "yazi\yazi.toml" "$UserAppData\yazi\config\yazi.toml"
Link "yazi\theme.toml" "$UserAppData\yazi\config\theme.toml"
Link "yazi\package.toml" "$UserAppData\yazi\config\package.toml"

# VS Code
$VscodeDirs = @(
	"$UserAppData\Code\User"
	"$env:SCOOP\persist\vscode\data\user-data\User"
)
foreach ($VscodeDir in $VscodeDirs) {
	Link "vscode\settings.json" "$VscodeDir\settings.json"
	Link "vscode\keybindings.json" "$VscodeDir\keybindings.json"
}

# oh-my-posh AppData junctions
EnsureScoopAppDataJunctions

# Psmux
$PsmuxTarget = "$env:XDG_CONFIG_HOME\psmux"
$PsmuxLink = "$UserHome\.psmux"
if (-not (Test-Path $PsmuxTarget)) {
	New-Item -ItemType Directory -Path $PsmuxTarget -Force | Out-Null
}
if (Test-Path $PsmuxLink) {
	Remove-Item $PsmuxLink -Force -Recurse
}
New-Item -ItemType Junction -Path $PsmuxLink -Target $PsmuxTarget | Out-Null
Write-Host "JUNCTION  $PsmuxLink -> $PsmuxTarget"

Write-Host "Done."
