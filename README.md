<div align="center">

<h1>OpenCode Profile Switcher</h1>

**Isolated OpenCode V2 profiles — config, credentials, sessions, MCP servers, skills and plugins — one `/profile` away.**

[![OpenCode V2](https://img.shields.io/badge/OpenCode-V2-000000?style=flat-square)](https://opencode.ai)
[![Tested on 2.6.7](https://img.shields.io/badge/tested-2.6.7-2563eb?style=flat-square)](https://opencode.ai)
[![Windows Linux WSL](https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20WSL-374151?style=flat-square)](#requirements)
[![License MIT](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](LICENSE)

<img src="assets/demo-profile-switcher.gif" alt="Terminal demo: opencode work creates a profile, /profile opens the picker, switching to personal, then /exit and ocp list" width="760">

<sub>Real terminal recording - OpenCode 2.6.7 on WSL2 (Ubuntu 24.04). Also available as <a href="assets/demo-profile-switcher.mp4">MP4</a>.</sub>

[Features](#features) · [Quick start](#quick-start) · [Usage](#usage) · [How it works](#how-it-works) · [Troubleshooting](#troubleshooting) · [Prior art](#prior-art--inspiration)

</div>

> [!NOTE]
> **Built for OpenCode V2** (tested on **2.6.7**) on **Windows** (PowerShell) and **Linux / WSL** (bash or zsh). The in-TUI switcher is a TUI plugin; the `opencode work` shortcut and true data isolation come from a small launcher script because OpenCode resolves its data directories before any plugin loads.

## Features

Juggling a work account, a personal account and a side project in OpenCode usually means logging out and back in, editing `opencode.jsonc` by hand, and hoping your sessions and MCP tokens don't mix.

**OpenCode Profile Switcher** gives each context its own complete OpenCode environment:

- **Switch from inside the TUI** — type `/profile`, pick a profile, done. Or jump straight there with `/profile work`.
- **Real isolation** — every profile has its own SQLite database (sessions, messages, provider credentials, MCP OAuth tokens), config, plugins, skills, agents, logs and cache.
- **`opencode work` from your shell** — PowerShell on Windows, bash/zsh on Linux, WSL and macOS. Creates the profile on first use and opens it in the current directory.
- **Windows, Linux, WSL** — one TUI plugin, two small launchers (`launcher.ps1`, `launcher.sh`) and installers for each platform.
- **One background service per profile** — OpenCode V2's shared server runs per profile on its own automatically assigned port (29000–29999), so profiles can run side by side.
- **Zero dependencies** — one TypeScript TUI plugin plus small PowerShell / shell scripts. No build step, no npm install.
- **Self-provisioning** — creating a profile copies the switcher into it and reserves its service port, so switching works from every profile.

## Quick start

### Requirements

- [OpenCode V2](https://opencode.ai) on `PATH` (tested with **2.6.7**)
- **Windows:** Windows PowerShell 5.1+ or PowerShell 7+
- **Linux / WSL / macOS:** `bash` or `zsh` (tested on **Ubuntu 24.04 in WSL2** with `bash`; macOS uses the same scripts)

### Install — Windows (PowerShell)

```powershell
git clone https://github.com/ImFiru/opencode-profile-switcher.git
cd opencode-profile-switcher
powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1
```

### Install — Linux, WSL or macOS

```bash
git clone https://github.com/ImFiru/opencode-profile-switcher.git
cd opencode-profile-switcher
bash scripts/install.sh
```

Then **open a new terminal** (or run `source ~/.bashrc` / `source ~/.zshrc` / `. $PROFILE`) and start OpenCode:

```bash
opencode
```

Type `/profile` inside the TUI. That's it.

> [!TIP]
> **WSL:** install OpenCode for Linux *inside* WSL first (for example `curl -fsSL https://opencode.ai/install | bash`). The Windows `opencode.exe` and the WSL `opencode` have separate homes and profiles. You can run `bash scripts/install.sh` directly from a Windows clone mounted at `/mnt/c/...`; the scripts are pinned to LF line endings by `.gitattributes`.

<details>
<summary><b>What the installer changes</b></summary>

<br>

**Windows (`scripts/install.ps1`)**

| Path | Purpose |
| --- | --- |
| `~/.config/opencode/plugins/opencode-profile/` | TUI plugin (`tui.ts`, `package.json`) for the default profile |
| `~/.config/opencode/profile-switcher/launcher.ps1` | PowerShell `opencode` and `ocp` functions |
| `$PROFILE` | Adds a managed `# >>> opencode-profile-switcher >>>` block that dot-sources `launcher.ps1` |
| Existing profiles under `~/.config/opencode-profiles/` | Refreshes their copy of the TUI plugin |

**Linux / WSL / macOS (`scripts/install.sh`)**

| Path | Purpose |
| --- | --- |
| `~/.config/opencode/plugins/opencode-profile/` | TUI plugin (`tui.ts`, `package.json`) for the default profile |
| `~/.config/opencode/profile-switcher/launcher.sh` | bash/zsh `opencode` and `ocp` functions |
| `~/.bashrc` and/or `~/.zshrc` | Adds a managed `# >>> opencode-profile-switcher >>>` block that sources `launcher.sh` |
| Existing profiles under `~/.config/opencode-profiles/` | Refreshes their copy of the TUI plugin |

Your existing default profile (`~/.config/opencode`, `~/.local/share/opencode`) is **not** modified on either platform.

</details>

<details>
<summary><b>Manual install</b></summary>

<br>

**Windows**

1. Copy `tui.ts` and `package.json` to `~/.config/opencode/plugins/opencode-profile/`.
2. Copy `scripts/launcher.ps1` to `~/.config/opencode/profile-switcher/launcher.ps1`.
3. Add this to your PowerShell profile (`notepad $PROFILE`):

```powershell
$ocpLauncher = Join-Path $HOME '.config\opencode\profile-switcher\launcher.ps1'
if (Test-Path -LiteralPath $ocpLauncher) { . $ocpLauncher }
```

**Linux / WSL / macOS**

1. Copy `tui.ts` and `package.json` to `~/.config/opencode/plugins/opencode-profile/`.
2. Copy `scripts/launcher.sh` to `~/.config/opencode/profile-switcher/launcher.sh`.
3. Add this to `~/.bashrc` or `~/.zshrc`:

```sh
OCP_LAUNCHER_DIR="$HOME/.config/opencode/profile-switcher"
[ -f "$OCP_LAUNCHER_DIR/launcher.sh" ] && . "$OCP_LAUNCHER_DIR/launcher.sh"
```

4. Open a new terminal and run `opencode`.

</details>

## Usage

The shell commands are identical in **PowerShell**, **bash** and **zsh**.

### Inside OpenCode

| Command | What it does |
| --- | --- |
| `/profile` | Opens the profile picker. Current profile is marked, and **+ New profile…** creates one on the spot. |
| `/profile work` | Switches to `work` directly. If it doesn't exist, asks once to create it, then switches. |
| Command palette → **Switch profile** | Same picker, without typing a slash command. |

Switching suspends the current TUI, starts OpenCode for the target profile **in the same terminal and working directory**, and waits for it. When you `/exit` the new TUI, control returns cleanly to your shell.

### From PowerShell (Windows) or bash/zsh (Linux, WSL, macOS)

| Command | Effect |
| --- | --- |
| `opencode` | Default profile (your normal OpenCode setup). |
| `opencode work` | Launch the `work` profile. Created automatically on first use. |
| `opencode work run "summarise this repo"` | Run any OpenCode command inside the `work` profile. |
| `opencode --profile work [args...]` | Explicit form — use it if a file or folder named `work` exists in the current directory. |
| `opencode default` | Launch the default profile. |
| `ocp` or `ocp list` | List profiles. |
| `ocp work` | Shortcut to launch the `work` profile. |
| `ocp create work` | Create a profile without launching it. |
| `ocp delete work` | Delete a profile and its data (stops its background service first). |
| `ocp path work` | Print a profile's directory. |

> [!TIP]
> If a folder named `work` exists in the current directory, `opencode work` treats it as a directory (normal OpenCode behaviour). Use `opencode --profile work` or `opencode ./work` to be explicit. A simple name is auto-created as a profile only when no such file or folder exists and `work` is not an OpenCode subcommand.

### Example

```text
PS C:\Users\me> opencode work
Created OpenCode profile 'work' at C:\Users\me\.config\opencode-profiles\work
# ... OpenCode opens the freshly isolated 'work' profile ...
```

```bash
user@wsl:~$ opencode work
Created OpenCode profile 'work' at /home/user/.config/opencode-profiles/work
# ... OpenCode opens the freshly isolated 'work' profile ...
```

Inside that TUI:

```text
> /profile
╭─ Switch profile ───────────────────────────────────────────────────╮
│  default                Standard OpenCode folders                  │
│  ● work (current)       ~/.config/opencode-profiles/work           │
│  personal               ~/.config/opencode-profiles/personal       │
│  + New profile…         Create a new isolated profile              │
╰────────────────────────────────────────────────────────────────────╯
```

Pick `personal`, confirm, and OpenCode restarts into the `personal` profile without leaving the terminal.

## How it works

OpenCode V2 resolves its global directories **once at process start** from standard XDG environment variables. The launcher (`launcher.ps1` on Windows, `launcher.sh` on Linux/WSL/macOS) sets those per profile before OpenCode boots:

| Variable | Profile value | What it isolates |
| --- | --- | --- |
| `XDG_CONFIG_HOME` | `<profile>/config` | `opencode/opencode.json(c)`, `cli.json`, plugins, agents, skills, `service.json` (port + password) |
| `XDG_DATA_HOME` | `<profile>/data` | `opencode/opencode.db` — **sessions, messages, credentials/auth, MCP OAuth tokens, plugin storage** — plus logs and repos |
| `XDG_STATE_HOME` | `<profile>/state` | Background-service registration, prompt history, TUI state |
| `XDG_CACHE_HOME` | `<profile>/cache` | Model/package cache and binary cache |

The plugin reads the active profile from `OPENCODE_PROFILE`. When you switch, it:

1. Creates the target profile directory if needed (and copies itself in, plus a unique `service.json` port).
2. Builds the target environment (`XDG_*` variables) for the new profile.
3. Suspends the current TUI renderer (so this process stays alive and keeps the shell waiting).
4. Spawns `opencode` with that environment, `cwd` preserved, inheriting the terminal.
5. When the new TUI exits, destroys the suspended renderer properly and returns the child's exit code.

### Profile layout

```text
~/.config/opencode-profiles/
├── work/
│   ├── config/opencode/
│   │   ├── opencode.jsonc            # your config (new profiles start empty)
│   │   ├── service.json              # {"port": 29000, "password": "..."}
│   │   ├── agents/  skills/  plugins/
│   │   └── plugins/opencode-profile/ # the switcher, copied automatically
│   ├── data/opencode/
│   │   ├── opencode.db               # sessions + credentials + MCP tokens
│   │   └── log/
│   ├── state/opencode/
│   └── cache/
└── personal/
    └── ...
```

- `default` is special: it is your existing OpenCode profile in the standard locations (`~/.config/opencode`, `~/.local/share/opencode`, ...). On Windows those live under `C:\Users\<you>`, on Linux/WSL under `/home/<you>`.
- Named profiles live under `~/.config/opencode-profiles/<name>/`. Override the root with the `OPENCODE_PROFILES_ROOT` environment variable.
- Profile names: letters, digits, `.`, `_`, `-`; up to 41 characters; `default` is reserved.
- The launcher passes `OPENCODE_PROFILE`, `OPENCODE_PROFILES_ROOT`, `OPENCODE_DEFAULT_XDG_*` and `OCP_OPENCODE_BIN` to the process tree so the plugin knows where it is and can return to `default`.

### New profiles start empty

Isolation means a new profile does **not** inherit your default config or logins. To start from your existing setup, copy files into it before or after first launch.

**PowerShell:**

```powershell
copy "$HOME\.config\opencode\opencode.jsonc" "$HOME\.config\opencode-profiles\work\config\opencode\"
```

**bash / zsh:**

```sh
cp ~/.config/opencode/opencode.jsonc ~/.config/opencode-profiles/work/config/opencode/
```

Then launch `opencode work` and sign in with `/connect` once for that profile's providers.

## Customization

| Setting | How |
| --- | --- |
| Profiles location | Set `OPENCODE_PROFILES_ROOT` before launching (or edit the fallback in the launcher). |
| Service port | Each profile gets a free port in 29000–29999 on creation. Change one with `opencode work service set port 29500`. |
| OpenCode binary (Windows) | The launcher picks `opencode.exe` from `PATH` (fallback: `~/.opencode/bin/opencode.exe`). |
| OpenCode binary (Linux/WSL/macOS) | The launcher checks `PATH`, then `~/.opencode/bin/opencode`, `~/.local/bin/opencode`, `/usr/local/bin/opencode`, `/usr/bin/opencode`, `/opt/homebrew/bin/opencode`. Set `OCP_OPENCODE_BIN_REAL` to force a path. |
| Working directory argument | `opencode work .` or `opencode --profile work /path/to/project`. |

## Notes & limitations

- **Profiles are a workflow boundary, not a security sandbox.** Tools still run as your user; all profiles can read the same filesystem.
- **Shell environment variables are inherited.** Provider keys already exported in your shell (e.g. `ANTHROPIC_API_KEY`) remain visible inside every profile through `{env:...}`. Use per-profile `.env` loading or set keys via `/connect` per profile for stronger separation.
- **Home compatibility directories stay shared.** `~/.claude` and `~/.agents` are read by OpenCode for compatibility regardless of `XDG_*`; set `OPENCODE_DISABLE_CLAUDE_CODE=1` if you want to disable the `.claude` side.
- **Project config stays shared.** A repo's `opencode.json` / `.opencode/` applies in every profile working in that repo.
- **One-way handoff.** Exiting the new TUI returns to your shell, not to the previous profile's TUI.
- **Background services keep running** after the TUI closes. Manage a profile's service with `opencode work service status`, `opencode work service stop`, or `opencode work service restart`.
- **`opencode work` shortcut needs PowerShell or bash/zsh.** Inside the TUI, `/profile` works in any profile started via the launcher (and in `default`). cmd.exe and POSIX `sh` are not covered by the wrapper; on Linux/WSL the installer targets bash and zsh.
- **Windows and Linux shells are separate environments.** A WSL profile lives in the WSL home and does not share credentials or sessions with the Windows default profile.
- **Tested with OpenCode 2.6.7.** The V2 TUI plugin API is still evolving; a future OpenCode release may change it.

## Troubleshooting

<details>
<summary><b><code>/profile</code> is not recognized</b></summary>

- You are in an OpenCode session started before the plugin was installed → close it and run `opencode` again.
- Check that `~/.config/opencode/plugins/opencode-profile/tui.ts` exists (re-run the installer if not).
- Inside OpenCode, run `/plugins` to see if `opencode.profile` loaded, or check the log at `~/.local/share/opencode/log/opencode.log` (Windows: `%USERPROFILE%\.local\share\opencode\log\opencode.log`) for `plugin` errors.

</details>

<details>
<summary><b><code>opencode work</code> opens a folder instead of a profile</b></summary>

A file or folder named `work` exists in the current directory. Use `opencode --profile work`, or remove/rename the folder.

</details>

<details>
<summary><b>The <code>opencode</code> or <code>ocp</code> shell function is not found after installing</b></summary>

- **Windows:** open a new PowerShell tab or run `. $PROFILE`. Check `Get-ExecutionPolicy -List` (RemoteSigned or Unrestricted works for the local profile file).
- **Linux / WSL / macOS:** open a new terminal or run `source ~/.bashrc` (or `source ~/.zshrc`). Check `type opencode`; if it shows the function, the installer worked. In WSL, make sure you are in an interactive bash/zsh session, not `sh`.

</details>

<details>
<summary><b>Port already in use when starting a profile</b></summary>

```bash
opencode work service set port 29500
```

(or pick any free port between 29000 and 29999). On PowerShell the same command works.

</details>

<details>
<summary><b>A profile is broken / I want to reset it</b></summary>

Remove only that profile (its background service is stopped automatically before deletion):

```bash
ocp delete work
```

Your other profiles and the default profile are untouched. To keep a running profile's service healthy after changing shell env vars: `opencode work service restart`.

</details>

## Uninstall

**Windows:**

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1
```

**Linux / WSL / macOS:**

```bash
bash scripts/uninstall.sh
```

Both remove the plugin, the launcher, and the managed shell rc block. Profile data is kept unless you pass `-PurgeProfiles` (PowerShell) or `--purge-profiles` (bash):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1 -PurgeProfiles
```

```bash
bash scripts/uninstall.sh --purge-profiles
```

Stop any running profile services first (e.g. `opencode work service stop`). The default profile is never touched by the uninstaller.

## Prior art & inspiration

Thanks to the projects that explored this space before and shaped the design and README of this one:

- [**xterr/ocp**](https://github.com/xterr/ocp) — isolated OpenCode V2 profiles with one background service per profile and a focus on env-var isolation.
- [**tbcrawford/opm**](https://github.com/tbcrawford/opm) — profile manager with a clean command set and a polished profile workflow.
- [**GinoNovello/opencode-profile-switcher**](https://github.com/GinoNovello/opencode-profile-switcher) — `/profile` live switching inside the OpenCode TUI (model profiles).
- [**SaymonMaster14/opencode-profile-switcher**](https://github.com/SaymonMaster14/opencode-profile-switcher) — TUI profile picker and profile management.
- [**mastorm/opencode-profiles**](https://github.com/mastorm/opencode-profiles) — per-session model profiles for the OpenCode V2 TUI.
- [**psicomante/opencode-authprofile**](https://github.com/psicomante/opencode-authprofile) — switching auth profiles from the TUI.
- [**tcdw/opencode-profile**](https://github.com/tcdw/opencode-profile) — simple isolated profiles for OpenCode.

## License

[MIT](LICENSE) © 2026 ImFiru
