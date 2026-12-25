# OpenCode profile switcher - PowerShell launcher.
# Loaded from the PowerShell profile. Gives you:
#   opencode                 -> default profile
#   opencode work            -> "work" profile (created on first use)
#   opencode --profile work  -> explicit form, e.g. `opencode --profile work run "..."`
#   /profile                 -> in-TUI switcher (TUI plugin, separate file)
#   ocp list|create|delete|path [name]

$script:OcpRoot = if ($env:OPENCODE_PROFILES_ROOT) { $env:OPENCODE_PROFILES_ROOT } else { Join-Path $HOME '.config\opencode-profiles' }
$script:OcpConfigRoot = Split-Path -Parent $PSScriptRoot
$script:OcpPluginSource = Join-Path $script:OcpConfigRoot 'plugins\opencode-profile'
$script:OcpSubcommands = @(
  'upgrade', 'update', 'uninstall', 'acp', 'api', 'debug', 'auth', 'mcp', 'plugin', 'models',
  'stats', 'mini', 'run', 'session', 'service', 'reload', 'machine', 'pair', 'serve'
)
$script:OcpEnvVars = @(
  'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'XDG_CACHE_HOME',
  'OPENCODE_PROFILE', 'OPENCODE_PROFILES_ROOT', 'OCP_OPENCODE_BIN',
  'OPENCODE_DEFAULT_XDG_CONFIG_HOME', 'OPENCODE_DEFAULT_XDG_DATA_HOME',
  'OPENCODE_DEFAULT_XDG_STATE_HOME', 'OPENCODE_DEFAULT_XDG_CACHE_HOME'
)

function Get-OcpRealOpencode {
  $cmd = Get-Command opencode.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cmd) { return $cmd.Source }
  $fallback = Join-Path $HOME '.opencode\bin\opencode.exe'
  if (Test-Path -LiteralPath $fallback) { return $fallback }
  return $null
}

function Test-OcpProfileName {
  param([string]$Name)
  if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
  if ($Name -eq 'default') { return $false }
  return ($Name -match '^[A-Za-z0-9][A-Za-z0-9._-]{0,40}$')
}

function Test-OcpProfile {
  param([string]$Name)
  if ($Name -eq 'default') { return $true }
  if (-not (Test-OcpProfileName $Name)) { return $false }
  return (Test-Path -LiteralPath (Join-Path $script:OcpRoot $Name) -PathType Container)
}

function Get-OcpProfileNames {
  $names = @('default')
  if (Test-Path -LiteralPath $script:OcpRoot) {
    $dirs = Get-ChildItem -LiteralPath $script:OcpRoot -Directory -ErrorAction SilentlyContinue |
      Where-Object { Test-OcpProfileName $_.Name } |
      Sort-Object Name
    foreach ($dir in $dirs) { $names += $dir.Name }
  }
  return $names
}

function Test-OcpPortFree {
  param([int]$Port)
  $listener = $null
  try {
    $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
    $listener.Start()
    $listener.Stop()
    return $true
  } catch {
    return $false
  } finally {
    if ($listener) { try { $listener.Stop() } catch {} }
  }
}

function Get-OcpFreePort {
  $used = @{}
  foreach ($name in (Get-OcpProfileNames)) {
    if ($name -eq 'default') { continue }
    $file = Join-Path $script:OcpRoot (Join-Path $name 'config\opencode\service.json')
    if (Test-Path -LiteralPath $file) {
      try {
        $json = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        if ($json.port) { $used[[int]$json.port] = $true }
      } catch {}
    }
  }
  for ($port = 29000; $port -le 29999; $port++) {
    if ($used.ContainsKey($port)) { continue }
    if (Test-OcpPortFree $port) { return $port }
  }
  throw 'No free port found for the new profile (range 29000-29999).'
}

function New-OcpProfile {
  param([string]$Name)
  if (-not (Test-OcpProfileName $Name)) {
    throw "Invalid profile name `"$Name`". Use letters, digits, '.', '_' or '-' (not 'default')."
  }
  $profileRoot = Join-Path $script:OcpRoot $Name
  $configDir = Join-Path $profileRoot 'config\opencode'
  $pluginDir = Join-Path $configDir 'plugins\opencode-profile'
  if (-not (Test-Path -LiteralPath $profileRoot)) {
    foreach ($dir in @(
      $pluginDir,
      (Join-Path $profileRoot 'data'),
      (Join-Path $profileRoot 'state'),
      (Join-Path $profileRoot 'cache')
    )) {
      New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    if (Test-Path -LiteralPath $script:OcpPluginSource) {
      Copy-Item -Path (Join-Path $script:OcpPluginSource '*') -Destination $pluginDir -Recurse -Force
    }
    $serviceFile = Join-Path $configDir 'service.json'
    if (-not (Test-Path -LiteralPath $serviceFile)) {
      $port = Get-OcpFreePort
      $utf8 = New-Object System.Text.UTF8Encoding($false)
      [System.IO.File]::WriteAllText($serviceFile, ('{"port":' + $port + '}' + "`n"), $utf8)
    }
    Write-Host "Created OpenCode profile '$Name' at $profileRoot" -ForegroundColor DarkGray
    return
  }
  # Repair a partially existing profile (e.g. the directory was created by hand).
  if (-not (Test-Path -LiteralPath $pluginDir) -and (Test-Path -LiteralPath $script:OcpPluginSource)) {
    New-Item -ItemType Directory -Force -Path $pluginDir | Out-Null
    Copy-Item -Path (Join-Path $script:OcpPluginSource '*') -Destination $pluginDir -Recurse -Force
  }
  $serviceFile = Join-Path $configDir 'service.json'
  if (-not (Test-Path -LiteralPath $serviceFile)) {
    $port = Get-OcpFreePort
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($serviceFile, ('{"port":' + $port + '}' + "`n"), $utf8)
  }
}

function Stop-OcpProfileService {
  param([string]$Name)
  $exe = Get-OcpRealOpencode
  if ($exe) {
    try {
      # stop the profile's background service (and wait for it to exit)
      Invoke-OcpOpencode -Profile $Name -Rest @('service', 'stop') *> $null
    } catch {}
  }
  # Fallback for a partially deleted profile: kill an opencode process still
  # listening on the profile's saved port, if one remains.
  $serviceFile = Join-Path $script:OcpRoot (Join-Path $Name 'config\opencode\service.json')
  if (Test-Path -LiteralPath $serviceFile) {
    $port = $null
    try {
      $json = Get-Content -LiteralPath $serviceFile -Raw | ConvertFrom-Json
      if ($json.port) { $port = [int]$json.port }
    } catch {}
    if ($port) {
      for ($attempt = 0; $attempt -lt 10; $attempt++) {
        $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue)
        if ($listeners.Count -eq 0) { break }
        foreach ($listener in $listeners) {
          $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$($listener.OwningProcess)" -ErrorAction SilentlyContinue
          if ($proc -and $proc.Name -like 'opencode*') {
            Stop-Process -Id $listener.OwningProcess -Force -ErrorAction SilentlyContinue
          }
        }
        Start-Sleep -Milliseconds 300
      }
    }
  }
}

function Remove-OcpProfile {
  param([string]$Name)
  if ($Name -eq 'default') { throw "The 'default' profile cannot be removed." }
  if (-not (Test-OcpProfile $Name)) { throw "Profile '$Name' does not exist." }
  $profileDir = Join-Path $script:OcpRoot $Name
  Stop-OcpProfileService -Name $Name
  $lastError = $null
  for ($attempt = 0; $attempt -lt 12; $attempt++) {
    try {
      if (Test-Path -LiteralPath $profileDir) {
        Remove-Item -LiteralPath $profileDir -Recurse -Force -ErrorAction Stop
      }
      if (-not (Test-Path -LiteralPath $profileDir)) {
        Write-Host "Removed OpenCode profile '$Name'." -ForegroundColor DarkGray
        return
      }
    } catch {
      $lastError = $_
    }
    Start-Sleep -Milliseconds 300
  }
  $reason = ''
  if ($lastError) { $reason = ' ' + $lastError.Exception.Message }
  throw "Profile '$Name' is still in use and could not be deleted.$reason Close any OpenCode TUI using it, stop its service with 'opencode $Name service stop', and try again."
}

function Invoke-OcpOpencode {
  param([string]$Profile = 'default', [string[]]$Rest = @())
  $exe = Get-OcpRealOpencode
  if (-not $exe) {
    Write-Host 'opencode.exe was not found in PATH.' -ForegroundColor Red
    return
  }
  $saved = @{}
  foreach ($v in $script:OcpEnvVars) {
    $saved[$v] = [Environment]::GetEnvironmentVariable($v, 'Process')
  }
  $base = @{
    'XDG_CONFIG_HOME' = $saved['XDG_CONFIG_HOME']
    'XDG_DATA_HOME'   = $saved['XDG_DATA_HOME']
    'XDG_STATE_HOME'  = $saved['XDG_STATE_HOME']
    'XDG_CACHE_HOME'  = $saved['XDG_CACHE_HOME']
  }
  $subdirs = @{
    'XDG_CONFIG_HOME' = 'config'
    'XDG_DATA_HOME'   = 'data'
    'XDG_STATE_HOME'  = 'state'
    'XDG_CACHE_HOME'  = 'cache'
  }
  $code = 0
  try {
    foreach ($key in $base.Keys) {
      if ($Profile -eq 'default') {
        [Environment]::SetEnvironmentVariable($key, $base[$key], 'Process')
      } else {
        $value = Join-Path (Join-Path $script:OcpRoot $Profile) $subdirs[$key]
        [Environment]::SetEnvironmentVariable($key, $value, 'Process')
      }
      [Environment]::SetEnvironmentVariable("OPENCODE_DEFAULT_$key", $base[$key], 'Process')
    }
    [Environment]::SetEnvironmentVariable('OPENCODE_PROFILE', $Profile, 'Process')
    [Environment]::SetEnvironmentVariable('OPENCODE_PROFILES_ROOT', $script:OcpRoot, 'Process')
    [Environment]::SetEnvironmentVariable('OCP_OPENCODE_BIN', $exe, 'Process')
    & $exe @Rest
    if ($null -ne $LASTEXITCODE) { $code = $LASTEXITCODE }
  } finally {
    foreach ($v in $script:OcpEnvVars) {
      [Environment]::SetEnvironmentVariable($v, $saved[$v], 'Process')
    }
  }
  $global:LASTEXITCODE = $code
}

function opencode {
  param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)
  if ($null -eq $Arguments) { $Arguments = @() }
  $profile = 'default'
  $rest = @()
  $count = $Arguments.Count
  if ($count -gt 0) {
    $first = $Arguments[0]
    if ($first -eq '--profile') {
      if ($count -lt 2) {
        Write-Host 'Usage: opencode --profile <name> [opencode args...]' -ForegroundColor Yellow
        return
      }
      $profile = $Arguments[1]
      $rest = @($Arguments | Select-Object -Skip 2)
      if ($profile -ne 'default' -and -not (Test-OcpProfile $profile)) {
        if (-not (Test-OcpProfileName $profile)) {
          Write-Host "Invalid profile name '$profile'. Use letters, digits, '.', '_' or '-'." -ForegroundColor Red
          return
        }
        New-OcpProfile $profile
      }
    } elseif ($first -eq 'default') {
      $profile = 'default'
      $rest = @($Arguments | Select-Object -Skip 1)
    } elseif (Test-OcpProfile $first) {
      $profile = $first
      $rest = @($Arguments | Select-Object -Skip 1)
    } elseif ((-not ($script:OcpSubcommands -contains $first)) -and (Test-OcpProfileName $first) -and (-not (Test-Path -LiteralPath $first))) {
      # `opencode work` when no such directory exists: treat it as a profile shortcut, creating it on first use.
      $profile = $first
      $rest = @($Arguments | Select-Object -Skip 1)
      if (-not (Test-OcpProfile $profile)) { New-OcpProfile $profile }
    } else {
      $profile = 'default'
      $rest = $Arguments
    }
  }
  Invoke-OcpOpencode -Profile $profile -Rest $rest
}

function ocp {
  param([string]$Command = 'list', [string]$Name)
  switch ($Command.ToLowerInvariant()) {
    'list' {
      foreach ($name in (Get-OcpProfileNames)) {
        if ($name -eq 'default') {
          Write-Host 'default  (standard OpenCode folders)'
        } else {
          Write-Host ("{0}  {1}" -f $name, (Join-Path $script:OcpRoot $name))
        }
      }
    }
    'create' {
      if (-not $Name) { Write-Host 'Usage: ocp create <name>' -ForegroundColor Yellow; return }
      if (Test-OcpProfile $Name) { Write-Host "Profile '$Name' already exists."; return }
      New-OcpProfile $Name
    }
    'delete' {
      if (-not $Name) { Write-Host 'Usage: ocp delete <name>' -ForegroundColor Yellow; return }
      if ($Name -eq 'default') { Write-Host "The 'default' profile cannot be deleted." -ForegroundColor Red; return }
      if (-not (Test-OcpProfile $Name)) { Write-Host "Profile '$Name' does not exist." -ForegroundColor Yellow; return }
      try { Remove-OcpProfile $Name } catch { Write-Host $_.Exception.Message -ForegroundColor Red; return }
    }
    'path' {
      if (-not $Name) { Write-Host 'Usage: ocp path <name>' -ForegroundColor Yellow; return }
      if ($Name -eq 'default') { Write-Host (Join-Path $HOME '.config\opencode') }
      elseif (Test-OcpProfile $Name) { Write-Host (Join-Path $script:OcpRoot $Name) }
      else { Write-Host "Profile '$Name' does not exist." -ForegroundColor Yellow }
    }
    'help' {
      Write-Host 'Usage: ocp [name] | ocp list | ocp create <name> | ocp delete <name> | ocp path <name>'
      Write-Host 'Switch in a terminal with: opencode <name>   (or: opencode --profile <name> [args...])'
      Write-Host 'Inside OpenCode: type /profile or use the command palette -> "Switch profile".'
    }
    default {
      # Shortcut: `ocp work` (or `ocp work <args...>` via the opencode wrapper) launches that profile.
      if (-not $Name -and (Test-OcpProfileName $Command)) {
        if (-not (Test-OcpProfile $Command)) { New-OcpProfile $Command }
        Invoke-OcpOpencode -Profile $Command -Rest @()
        return
      }
      Write-Host 'Usage: ocp [name] | ocp list | ocp create <name> | ocp delete <name> | ocp path <name>'
      Write-Host 'Switch in a terminal with: opencode <name>   (or: opencode --profile <name> [args...])'
      Write-Host 'Inside OpenCode: type /profile or use the command palette -> "Switch profile".'
    }
  }
}
