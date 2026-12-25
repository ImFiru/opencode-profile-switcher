#Requires -Version 5.1
<#
.SYNOPSIS
    Installs the OpenCode Profile Switcher for the current user.

.DESCRIPTION
    Copies the TUI plugin into the default OpenCode config directory, installs
    the PowerShell launcher, updates existing profiles' copy of the plugin, and
    adds a managed block to the current PowerShell profile ($PROFILE).

.PARAMETER NoProfileUpdate
    Skip editing $PROFILE. You will then need to dot-source launcher.ps1 yourself.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1
#>
[CmdletBinding()]
param(
    [switch]$NoProfileUpdate
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot
$HomeDir = $HOME
$BaseConfig = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $HomeDir '.config' }
$ConfigRoot = Join-Path $BaseConfig 'opencode'
$ProfilesRoot = if ($env:OPENCODE_PROFILES_ROOT) { $env:OPENCODE_PROFILES_ROOT } else { Join-Path $HomeDir '.config\opencode-profiles' }

foreach ($required in @('tui.ts', 'package.json', 'scripts\launcher.ps1')) {
    $candidate = Join-Path $RepoRoot $required
    if (-not (Test-Path -LiteralPath $candidate)) {
        throw "Missing '$required' in $RepoRoot. Run this script from a clone of the repository."
    }
}

# 1. TUI plugin for the default profile (auto-discovered from plugins/<dir>).
$pluginDest = Join-Path $ConfigRoot 'plugins\opencode-profile'
New-Item -ItemType Directory -Force -Path $pluginDest | Out-Null
Copy-Item -LiteralPath (Join-Path $RepoRoot 'tui.ts') -Destination (Join-Path $pluginDest 'tui.ts') -Force
Copy-Item -LiteralPath (Join-Path $RepoRoot 'package.json') -Destination (Join-Path $pluginDest 'package.json') -Force

# 2. PowerShell launcher.
$launcherDir = Join-Path $ConfigRoot 'profile-switcher'
New-Item -ItemType Directory -Force -Path $launcherDir | Out-Null
$launcherDest = Join-Path $launcherDir 'launcher.ps1'
Copy-Item -LiteralPath (Join-Path $RepoRoot 'scripts\launcher.ps1') -Destination $launcherDest -Force

# 3. Refresh the copy of the plugin stored inside every existing named profile.
if (Test-Path -LiteralPath $ProfilesRoot) {
    $profiles = Get-ChildItem -LiteralPath $ProfilesRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notmatch '^[._]' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'config\opencode')) }
    foreach ($profileItem in $profiles) {
        $dest = Join-Path $profileItem.FullName 'config\opencode\plugins\opencode-profile'
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        Copy-Item -LiteralPath (Join-Path $RepoRoot 'tui.ts') -Destination (Join-Path $dest 'tui.ts') -Force
        Copy-Item -LiteralPath (Join-Path $RepoRoot 'package.json') -Destination (Join-Path $dest 'package.json') -Force
    }
    if ($profiles) {
        Write-Host ("Updated the switcher in {0} existing profile(s)." -f @($profiles).Count) -ForegroundColor DarkGray
    }
}

# 4. Load the launcher from the PowerShell profile.
$ProfileUpdated = $false
if (-not $NoProfileUpdate) {
    $profilePath = $PROFILE
    $escapedLauncher = $launcherDest.Replace("'", "''")
    $block = @"
# >>> opencode-profile-switcher >>>
`$ocpLauncher = '$escapedLauncher'
if (Test-Path -LiteralPath `$ocpLauncher) { . `$ocpLauncher }
# <<< opencode-profile-switcher <<<
"@
    $profileDir = Split-Path -Parent $profilePath
    if ($profileDir -and -not (Test-Path -LiteralPath $profileDir)) {
        New-Item -ItemType Directory -Force -Path $profileDir | Out-Null
    }
    $content = if (Test-Path -LiteralPath $profilePath) { Get-Content -LiteralPath $profilePath -Raw -ErrorAction SilentlyContinue } else { '' }
    if ($null -eq $content) { $content = '' }
    $markerPattern = '(?s)# >>> opencode-profile-switcher >>>.*?# <<< opencode-profile-switcher <<<'
    if ([regex]::IsMatch($content, $markerPattern)) {
        $updated = [regex]::Replace($content, $markerPattern, { param($m) $block })
    } elseif ($content -match 'profile-switcher[\\/]launcher\.ps1') {
        $updated = $content
    } else {
        $separator = if ($content.Length -gt 0 -and -not $content.EndsWith("`n")) { "`n`n" } elseif ($content.Length -gt 0) { "`n" } else { '' }
        $updated = $content + $separator + $block + "`n"
    }
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($profilePath, $updated, $utf8)
    $ProfileUpdated = $true
}

Write-Host ''
Write-Host 'OpenCode Profile Switcher installed.' -ForegroundColor Green
Write-Host ''
Write-Host ("  Plugin   : {0}" -f $pluginDest)
Write-Host ("  Launcher : {0}" -f $launcherDest)
if ($ProfileUpdated) { Write-Host ("  Profile  : {0}" -f $PROFILE) }
Write-Host ("  Profiles : {0}" -f $ProfilesRoot)
Write-Host ''
Write-Host 'Next steps:' -ForegroundColor Cyan
if ($ProfileUpdated) {
    Write-Host '  1. Open a new PowerShell tab (or run: . $PROFILE) so the opencode wrapper is loaded.'
} else {
    Write-Host ("  1. Add this to your PowerShell profile:  . '{0}'" -f $launcherDest)
}
Write-Host '  2. Restart OpenCode.'
Write-Host '  3. Inside OpenCode run: /profile'
Write-Host '     From PowerShell run:  opencode work'
Write-Host ''
