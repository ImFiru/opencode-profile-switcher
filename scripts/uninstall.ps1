#Requires -Version 5.1
<#
.SYNOPSIS
    Removes the OpenCode Profile Switcher from the current user.

.DESCRIPTION
    Removes the TUI plugin, the PowerShell launcher, and the managed block in
    the current PowerShell profile ($PROFILE). Profile data in
    ~/.config/opencode-profiles is kept unless -PurgeProfiles is passed.

.PARAMETER PurgeProfiles
    Also delete the profiles directory (sessions, credentials, configs). This
    is destructive. Stop any running profile services first.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1
#>
[CmdletBinding()]
param(
    [switch]$PurgeProfiles
)

$ErrorActionPreference = 'Stop'
$HomeDir = $HOME
$BaseConfig = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $HomeDir '.config' }
$ConfigRoot = Join-Path $BaseConfig 'opencode'
$ProfilesRoot = if ($env:OPENCODE_PROFILES_ROOT) { $env:OPENCODE_PROFILES_ROOT } else { Join-Path $HomeDir '.config\opencode-profiles' }

$pluginDir = Join-Path $ConfigRoot 'plugins\opencode-profile'
if (Test-Path -LiteralPath $pluginDir) {
    Remove-Item -LiteralPath $pluginDir -Recurse -Force
    Write-Host ("Removed plugin: {0}" -f $pluginDir) -ForegroundColor DarkGray
}

$launcherDir = Join-Path $ConfigRoot 'profile-switcher'
if (Test-Path -LiteralPath $launcherDir) {
    Remove-Item -LiteralPath $launcherDir -Recurse -Force
    Write-Host ("Removed launcher: {0}" -f $launcherDir) -ForegroundColor DarkGray
}

$profilePath = $PROFILE
if (Test-Path -LiteralPath $profilePath) {
    $content = Get-Content -LiteralPath $profilePath -Raw
    if ($null -ne $content) {
        $pattern = '(?s)\r?\n?# >>> opencode-profile-switcher >>>.*?# <<< opencode-profile-switcher <<<\r?\n?'
        if ([regex]::IsMatch($content, $pattern)) {
            $updated = [regex]::Replace($content, $pattern, "`n")
            $utf8 = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($profilePath, $updated, $utf8)
            Write-Host ("Removed launcher block from: {0}" -f $profilePath) -ForegroundColor DarkGray
        }
    }
}

if ($PurgeProfiles -and (Test-Path -LiteralPath $ProfilesRoot)) {
    Remove-Item -LiteralPath $ProfilesRoot -Recurse -Force
    Write-Host ("Deleted profiles directory: {0}" -f $ProfilesRoot) -ForegroundColor Yellow
} elseif (Test-Path -LiteralPath $ProfilesRoot) {
    Write-Host ("Profiles kept at: {0}" -f $ProfilesRoot) -ForegroundColor DarkGray
    Write-Host '  (pass -PurgeProfiles to delete them as well)' -ForegroundColor DarkGray
}

Write-Host 'OpenCode Profile Switcher uninstalled.' -ForegroundColor Green
Write-Host 'The default OpenCode profile was not modified. Open a new PowerShell tab to finish.' -ForegroundColor DarkGray
