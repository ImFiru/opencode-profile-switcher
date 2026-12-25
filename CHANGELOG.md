# Changelog

## 1.0.0 — 2026-12-25

Initial release.

- TUI plugin with `/profile`, `/profile <name>`, `/profiles`, and command palette entry **Switch profile**.
- Profile picker with create-on-demand and a **+ New profile…** action.
- Full per-profile isolation of config, credentials, sessions, MCP servers, skills, agents, plugins, logs and cache via `XDG_*` directories.
- One background service per profile on an automatically assigned port (29000–29999).
- In-place profile switching in the same terminal and working directory.
- Windows PowerShell launcher (`scripts/launcher.ps1`) with `opencode <profile>` and `ocp` helpers.
- Linux / WSL / macOS bash and zsh launcher (`scripts/launcher.sh`) with the same commands.
- Install and uninstall scripts for Windows and Linux/WSL/macOS.
- `ocp delete` stops the profile's background service first and retries locked files, so deleting an in-use profile works cleanly.
- Terminal demo recording in `assets/demo-profile-switcher.gif` and `assets/demo-profile-switcher.mp4`.
