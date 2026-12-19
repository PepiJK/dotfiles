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

# Variable name -> example path (relative to $Root) used in the fix snippet
$RequiredEnv = [ordered]@{
	SCOOP                   = "scoop"
	XDG_CONFIG_HOME         = ".xdg\config"
	XDG_DATA_HOME           = ".xdg\data"
	XDG_CACHE_HOME          = ".xdg\cache"
	XDG_STATE_HOME          = ".xdg\state"
	XDG_BIN_HOME            = ".xdg\bin"
	XDG_RUNTIME_DIR         = ".xdg\runtime"
	NUGET_PACKAGES           = ".nuget\packages"
	NUGET_HTTP_CACHE_PATH    = ".nuget\v3-cache"
	NUGET_PLUGINS_CACHE_PATH = ".nuget\plugins-cache"
	DOTNET_CLI_HOME          = ""
	GH_CONFIG_DIR            = ".config\gh"
	AZURE_CONFIG_DIR         = ".config\azure"
	AZURE_DEVOPS_CACHE_DIR   = ".xdg\cache\azure-devops"
	COPILOT_HOME             = ".copilot"
	COPILOT_CACHE_HOME       = ".xdg\cache\copilot"
	TEMP                    = ".temp"
	TMP                     = ".temp"
	NPM_CONFIG_CACHE        = ".npm-cache"
	NPM_CONFIG_PREFIX       = ".npm-global"
	NPM_CONFIG_USERCONFIG   = ".config\npm\user.npmrc"
	NPM_CONFIG_GLOBALCONFIG = ".config\npm\global.npmrc"
	VSCODE_EXTENSIONS       = ".vscode-extensions"
	VSCODE_AGENT_FOLDER     = ".vscode-server"
	VSCODE_CLI_DATA_DIR     = ".vscode-server\cli"
}

$FileEnvVars = @("NPM_CONFIG_USERCONFIG", "NPM_CONFIG_GLOBALCONFIG")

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
	Write-Host "`nExample script to fix them (adjust `$Root for this machine, run in PowerShell, then open a new terminal):`n"
	$ExampleRoot = "C:\_Projekte\_Software"
	if ($env:SCOOP) {
		$ExampleRoot = Split-Path -Parent $env:SCOOP
	}
	Write-Host "`$Root = `"$ExampleRoot`" # adjust per machine"
	$CreatedPaths = @()
	foreach ($name in $MissingEnv) {
		$rel = $RequiredEnv[$name]
		$target = if ($rel) { "`$Root\$rel" } else { "`$Root" }
		Write-Host "[Environment]::SetEnvironmentVariable('$name', `"$target`", 'User')"
		$isNewPath = $CreatedPaths -notcontains $rel
		if ($isNewPath) {
			$CreatedPaths += $rel
			$isFileVar = $FileEnvVars -contains $name
			if ($isFileVar) {
				Write-Host "New-Item -ItemType File -Path `"$target`" -Force | Out-Null"
			} else {
				Write-Host "New-Item -ItemType Directory -Path `"$target`" -Force | Out-Null"
			}
		}
	}
	exit 1
}

# Merge the target user's PATH so prerequisite checks work under a separate admin account
$UserPath = (Get-ItemProperty $UserEnvKey -Name "Path" -ErrorAction SilentlyContinue).Path
$ExtraPaths = @("$env:SCOOP\shims", $env:NPM_CONFIG_PREFIX)
if ($UserPath) {
	$ExtraPaths += ($UserPath -split ';')
}
$CurrentPaths = $env:PATH -split ';'
foreach ($entry in $ExtraPaths) {
	$isNewEntry = $entry -and ($CurrentPaths -notcontains $entry)
	if ($isNewEntry) {
		$env:PATH = "$entry;$env:PATH"
		$CurrentPaths += $entry
	}
}

# Scoop: sync missing buckets and apps from scoop/scoopfile.json
$ScoopCmd = "$env:SCOOP\shims\scoop.ps1"
if (-not (Test-Path $ScoopCmd)) {
	$ScoopCmd = Get-Command scoop -ErrorAction SilentlyContinue
}
$ScoopfilePath = Join-Path $Dotfiles "scoop\scoopfile.json"
$MissingPrereqs = @()

if (-not $ScoopCmd) {
	$MissingPrereqs += "Scoop - install with: irm get.scoop.sh | iex (into `$env:SCOOP)"
} elseif (Test-Path $ScoopfilePath) {
	$Scoopfile = Get-Content $ScoopfilePath -Raw | ConvertFrom-Json
	$MissingBuckets = @($Scoopfile.buckets | Where-Object { -not (Test-Path "$env:SCOOP\buckets\$($_.Name)") })
	$MissingApps = @($Scoopfile.apps | Where-Object { $_.Name -and -not (Test-Path "$env:SCOOP\apps\$($_.Name)\current") } |
		ForEach-Object { "$($_.Source)/$($_.Name)" })

	if (-not $MissingBuckets -and -not $MissingApps) {
		Write-Host "Scoop buckets and apps up to date."
	} elseif ([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne $UserSID) {
		$MissingPrereqs += "Scoop - run in non-elevated PowerShell as ${UserName}:"
		foreach ($bucket in $MissingBuckets) {
			$MissingPrereqs += "  scoop bucket add $($bucket.Name) $($bucket.Source)"
		}
		if ($MissingApps) {
			$MissingPrereqs += "  scoop install $($MissingApps -join ' ')"
		}
	} else {
		foreach ($bucket in $MissingBuckets) {
			& $ScoopCmd bucket add $bucket.Name $bucket.Source
		}
		if ($MissingApps) {
			& $ScoopCmd install @MissingApps
		}
	}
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

# Windows Terminal (MS Store — only link installed editions)
$WinTermPackages = @(
	"$UserLocalAppData\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe"
	"$UserLocalAppData\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe"
)
foreach ($pkg in $WinTermPackages) {
	if (Test-Path $pkg) {
		Link "windows-terminal\settings.json" "$pkg\LocalState\settings.json"
	}
}

# AI Agents (GitHub Copilot — Windows work setup)
Link ".agents\AGENTS.md" "$env:COPILOT_HOME\copilot-instructions.md"
Link ".agents\mcp-config.json" "$env:COPILOT_HOME\mcp-config.json"
Link "copilot\settings.json" "$env:COPILOT_HOME\settings.json"
Link "copilot\lsp-config.json" "$env:COPILOT_HOME\lsp-config.json"

# AI Agent Skills (GitHub Copilot)
$AgentSkills = @("pepi-unslop", "pepi-project-setup", "pepi-interview", "pepi-retro", "pepi-full-implement", "pepi-babysit-pr", "pepi-review-loop")
foreach ($skill in $AgentSkills) {
	$skillDir = ".agents\skills\$skill"
	LinkJunction $skillDir "$env:COPILOT_HOME\skills\$skill"
}

# Expose COPILOT_HOME at $UserHome\.copilot so VS Code Agent Mode reads the same instructions and skills
$CopilotTarget = [System.IO.Path]::GetFullPath($env:COPILOT_HOME).TrimEnd('\')
$CopilotLink = [System.IO.Path]::GetFullPath("$UserHome\.copilot").TrimEnd('\')
$isDifferentCopilotPath = $CopilotLink -ne $CopilotTarget
if ($isDifferentCopilotPath) {
	if (Test-Path $CopilotLink) {
		Remove-Item $CopilotLink -Force -Recurse
	}
	New-Item -ItemType Junction -Path $CopilotLink -Target $CopilotTarget | Out-Null
	Write-Host "JUNCTION  $CopilotLink -> $CopilotTarget"
}

# Tmux / Psmux
Link "tmux\.tmux.conf" "$UserHome\.tmux.conf"
Link "tmux\.psmux.conf" "$UserHome\.psmux.conf"

# Lazygit
Link "lazygit\config.yml" "$env:XDG_CONFIG_HOME\lazygit\config.yml"

# Neovim
Link "nvim\init.lua" "$env:XDG_CONFIG_HOME\nvim\init.lua"

# Yazi
Link "yazi\yazi.toml" "$UserAppData\yazi\config\yazi.toml"
Link "yazi\theme.toml" "$UserAppData\yazi\config\theme.toml"
Link "yazi\package.toml" "$UserAppData\yazi\config\package.toml"

# VS Code (standard install)
Link "vscode\settings.json" "$UserAppData\Code\User\settings.json"
Link "vscode\keybindings.json" "$UserAppData\Code\User\keybindings.json"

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

# Aspire (only when ASPIRE_HOME is configured and exists)
$AspireHome = (Get-Item "Env:ASPIRE_HOME" -ErrorAction SilentlyContinue).Value
if (-not $AspireHome) {
	$AspireHome = (Get-ItemProperty $UserEnvKey -Name "ASPIRE_HOME" -ErrorAction SilentlyContinue).ASPIRE_HOME
}
if ($AspireHome -and (Test-Path $AspireHome)) {
	$AspireTarget = "$env:XDG_DATA_HOME\aspire"
	$AspireLink = "$UserHome\.aspire"
	if (-not (Test-Path $AspireTarget)) {
		New-Item -ItemType Directory -Path $AspireTarget -Force | Out-Null
	}
	if (Test-Path $AspireLink) {
		Remove-Item $AspireLink -Force -Recurse
	}
	New-Item -ItemType Junction -Path $AspireLink -Target $AspireTarget | Out-Null
	Write-Host "JUNCTION  $AspireLink -> $AspireTarget"
}

# Check non-Scoop tools and post-install packages
$HasWinTermStable = Test-Path "$UserLocalAppData\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe"
$HasWinTermPreview = Test-Path "$UserLocalAppData\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe"
$HasWinTermCmd = [bool](Get-Command wt -ErrorAction SilentlyContinue)
if (-not ($HasWinTermStable -or $HasWinTermPreview -or $HasWinTermCmd)) {
	$MissingPrereqs += "Windows Terminal - install from the Microsoft Store"
}

$HasVsCodeCmd = [bool](Get-Command code -ErrorAction SilentlyContinue)
$HasVsCodeUser = Test-Path "$UserLocalAppData\Programs\Microsoft VS Code\Code.exe"
if (-not ($HasVsCodeCmd -or $HasVsCodeUser)) {
	$MissingPrereqs += "VS Code - install via the standard Windows installer"
}

$HasCopilotCmd = [bool](Get-Command copilot -ErrorAction SilentlyContinue)
$HasCopilotNpm = Test-Path "$env:NPM_CONFIG_PREFIX\copilot.ps1"
if (-not ($HasCopilotCmd -or $HasCopilotNpm)) {
	$MissingPrereqs += "GitHub Copilot CLI - install with: npm install -g @github/copilot (after fnm install --lts)"
}

$HasChromeDevToolsMcp = [bool](Get-Command chrome-devtools-mcp -ErrorAction SilentlyContinue) -or (Test-Path "$env:NPM_CONFIG_PREFIX\chrome-devtools-mcp.ps1")
if (-not $HasChromeDevToolsMcp) {
	$MissingPrereqs += "Chrome DevTools MCP - install with: npm install -g chrome-devtools-mcp"
}

$HasTsLs = [bool](Get-Command typescript-language-server -ErrorAction SilentlyContinue) -or (Test-Path "$env:NPM_CONFIG_PREFIX\typescript-language-server.ps1")
if (-not $HasTsLs) {
	$MissingPrereqs += "TypeScript Language Server - install with: npm install -g typescript typescript-language-server"
}

$HasCsharpLs = [bool](Get-Command csharp-ls -ErrorAction SilentlyContinue) -or (Test-Path "$env:DOTNET_CLI_HOME\.dotnet\tools\csharp-ls.exe")
if (-not $HasCsharpLs) {
	$MissingPrereqs += "C# Language Server - install with: dotnet tool install -g csharp-ls"
}

$HasYaziFlavor = Test-Path "$UserAppData\yazi\config\flavors\catppuccin-mocha.yazi"
if (-not $HasYaziFlavor) {
	$MissingPrereqs += "Yazi catppuccin-mocha flavor - install with: ya pkg install"
}

$HasPpm = Test-Path "$PsmuxTarget\plugins\ppm\ppm.ps1"
if (-not $HasPpm) {
	$MissingPrereqs += 'Psmux Plugin Manager (PPM) - install with: git clone --depth 1 https://github.com/psmux/psmux-plugins.git "$env:TEMP\psmux-plugins"; Copy-Item "$env:TEMP\psmux-plugins\ppm" "$env:USERPROFILE\.psmux\plugins\ppm" -Recurse -Force; Remove-Item "$env:TEMP\psmux-plugins" -Recurse -Force'
}

if ($MissingPrereqs.Count -gt 0) {
	Write-Host "`nMissing tools or packages:" -ForegroundColor Yellow
	$MissingPrereqs | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
}

Write-Host "Done."
