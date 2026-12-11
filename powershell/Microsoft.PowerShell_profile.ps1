# fnm
fnm env --use-on-cd --version-file-strategy=recursive | Out-String | Invoke-Expression
Set-FnmOnLoad

# env variables
$env:EDITOR = "nvim"
$env:YAZI_FILE_ONE = "$env:SCOOP\apps\git\current\usr\bin\file.exe"

# aliases
Set-Alias -Name lg -Value lazygit
Set-Alias -Name co -Value copilot
function vibe { copilot --yolo @args }

# yazi shell wrapper (cd on exit)
function y {
	$tmp = (New-TemporaryFile).FullName
	yazi @args --cwd-file="$tmp"
	$cwd = Get-Content -Path $tmp -Encoding UTF8
	$hasChangedDir = -not [String]::IsNullOrEmpty($cwd) -and $cwd -ne $PWD.Path
	if ($hasChangedDir) {
		Set-Location -LiteralPath (Resolve-Path -LiteralPath $cwd).Path
	}
	Remove-Item -Path $tmp -ErrorAction SilentlyContinue
}

if (-not [Console]::IsOutputRedirected) {
	# PSReadLine
	if ($PSVersionTable.PSVersion.Major -ge 7) {
		Set-PSReadLineOption -EditMode Windows `
							 -PredictionSource History `
							 -PredictionViewStyle ListView `
							 -Colors @{ "Error" = "#FF5555" }
	} else {
		Set-PSReadLineOption -EditMode Windows `
							 -Colors @{ "Error" = "#FF5555" }
	}

	# oh my posh (cached to avoid spawning oh-my-posh.exe on every shell start)
	$ompConfig = "$env:XDG_CONFIG_HOME\oh-my-posh\star-win-term.omp.json"
	$ompCacheDir = if ($env:XDG_CACHE_HOME) { "$env:XDG_CACHE_HOME\pwsh" } else { "$env:TEMP\pwsh" }
	$ompCache = "$ompCacheDir\oh-my-posh-init.ps1"
	$ompExe = (Get-Command oh-my-posh -ErrorAction SilentlyContinue).Source
	$cacheMissing = -not (Test-Path $ompCache)
	$cacheStale = $false
	if (-not $cacheMissing) {
		$cacheTime = (Get-Item $ompCache).LastWriteTimeUtc
		$configNewer = (Test-Path $ompConfig) -and ((Get-Item $ompConfig).LastWriteTimeUtc -gt $cacheTime)
		$exeNewer = $ompExe -and ((Get-Item $ompExe).LastWriteTimeUtc -gt $cacheTime)
		$cacheStale = $configNewer -or $exeNewer
	}
	if ($cacheMissing -or $cacheStale) {
		New-Item -ItemType Directory -Path $ompCacheDir -Force | Out-Null
		oh-my-posh init pwsh --config $ompConfig --print | Set-Content -Path $ompCache -Encoding UTF8
	}
	. $ompCache
	$env:POSH_SESSION_ID = [guid]::NewGuid().ToString()
}
