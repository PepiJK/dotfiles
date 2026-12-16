# fnm
fnm env --use-on-cd --version-file-strategy=recursive | Out-String | Invoke-Expression
Set-FnmOnLoad

# env variables
$env:EDITOR = "nvim"
$env:YAZI_FILE_ONE = "$env:SCOOP\apps\git\current\usr\bin\file.exe"

# aliases
Set-Alias -Name lg -Value lazygit
Set-Alias -Name co -Value copilot
Set-Alias -Name ya -Value yazi
function vibe { copilot --yolo @args }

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

	# oh my posh
	oh-my-posh init pwsh --config "$env:XDG_CONFIG_HOME\oh-my-posh\star-win-term.omp.json" | Invoke-Expression
}
