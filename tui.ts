/**
 * OpenCode Profile Switcher — TUI plugin.
 *
 * Adds `/profile` (alias `/profiles`) and a "Switch profile" command to the
 * OpenCode V2 TUI. Each profile is an isolated OpenCode environment selected
 * through XDG_* directories; switching suspends the current TUI and runs
 * OpenCode for the selected profile in the same terminal and working directory.
 *
 * The profile directories are created by the PowerShell launcher, or on demand
 * by this plugin when a profile is selected for the first time.
 */
import { Plugin } from "@opencode/plugin/tui"
import { spawn } from "node:child_process"
import { existsSync } from "node:fs"
import { copyFile, mkdir, readdir, readFile, writeFile } from "node:fs/promises"
import net from "node:net"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const PLUGIN_DIR_NAME = "opencode-profile"
const SELF_DIR = path.dirname(fileURLToPath(import.meta.url))
const XDG_KEYS = ["XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME"] as const
const NAME_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,40}$/
const RESERVED = new Set(["default"])

type Env = Record<string, string | undefined>

function homeDir() {
  return process.env.USERPROFILE || process.env.HOME || os.homedir()
}

function profilesRoot() {
  return process.env.OPENCODE_PROFILES_ROOT || path.join(homeDir(), ".config", "opencode-profiles")
}

function currentProfile() {
  return process.env.OPENCODE_PROFILE || "default"
}

function profileDir(name: string) {
  return path.join(profilesRoot(), name)
}

function validName(name: string) {
  return NAME_RE.test(name) && !RESERVED.has(name.toLowerCase())
}

function profileExists(name: string) {
  if (name === "default") return true
  if (!validName(name)) return false
  return existsSync(profileDir(name))
}

async function listProfiles(): Promise<string[]> {
  let entries: Awaited<ReturnType<typeof readdir>> = []
  try {
    entries = await readdir(profilesRoot(), { withFileTypes: true })
  } catch {
    entries = []
  }
  const names = (entries as any[])
    .filter((entry) => entry.isDirectory() && validName(entry.name))
    .map((entry) => entry.name as string)
    .sort((a, b) => a.localeCompare(b))
  return ["default", ...names]
}

function isPortFree(port: number) {
  return new Promise<boolean>((resolve) => {
    const server = net.createServer()
    server.once("error", () => resolve(false))
    server.listen(port, "127.0.0.1", () => server.close(() => resolve(true)))
  })
}

async function allocatePort() {
  const used = new Set<number>()
  for (const name of await listProfiles()) {
    if (name === "default") continue
    try {
      const text = await readFile(path.join(profileDir(name), "config", "opencode", "service.json"), "utf8")
      const parsed = JSON.parse(text)
      if (typeof parsed?.port === "number") used.add(parsed.port)
    } catch {
      // A profile without a service file has no reserved port.
    }
  }
  for (let port = 29000; port <= 29999; port++) {
    if (used.has(port)) continue
    if (await isPortFree(port)) return port
  }
  throw new Error("No free port found for the new profile (range 29000-29999).")
}

async function copyDir(src: string, dst: string) {
  await mkdir(dst, { recursive: true })
  for (const entry of await readdir(src, { withFileTypes: true })) {
    const from = path.join(src, entry.name)
    const to = path.join(dst, entry.name)
    if (entry.isDirectory()) await copyDir(from, to)
    else if (entry.isFile()) await copyFile(from, to)
  }
}

async function ensureProfile(name: string) {
  if (name === "default") return
  if (!validName(name)) {
    throw new Error(`Invalid profile name "${name}". Use letters, digits, ".", "_" or "-".`)
  }
  const dir = profileDir(name)
  const exists = existsSync(dir)
  if (!exists) {
    await mkdir(path.join(dir, "config", "opencode", "plugins"), { recursive: true })
    await mkdir(path.join(dir, "data"), { recursive: true })
    await mkdir(path.join(dir, "state"), { recursive: true })
    await mkdir(path.join(dir, "cache"), { recursive: true })
  }
  // Install a copy of this plugin so the new profile can switch profiles too.
  const pluginDst = path.join(dir, "config", "opencode", "plugins", PLUGIN_DIR_NAME)
  if (!existsSync(pluginDst)) await copyDir(SELF_DIR, pluginDst)
  // Give the new profile its own background-service port to avoid clashing with default.
  const serviceFile = path.join(dir, "config", "opencode", "service.json")
  if (!existsSync(serviceFile)) {
    const port = await allocatePort()
    await mkdir(path.dirname(serviceFile), { recursive: true })
    await writeFile(serviceFile, JSON.stringify({ port }, null, 2) + "\n", "utf8")
  }
}

function targetEnv(name: string): Env {
  const env: Env = { ...process.env }
  if (name === "default") {
    for (const key of XDG_KEYS) {
      const fallback = env[`OPENCODE_DEFAULT_${key}`]
      if (fallback) env[key] = fallback
      else delete env[key]
    }
  } else {
    const dir = profileDir(name)
    env.XDG_CONFIG_HOME = path.join(dir, "config")
    env.XDG_DATA_HOME = path.join(dir, "data")
    env.XDG_STATE_HOME = path.join(dir, "state")
    env.XDG_CACHE_HOME = path.join(dir, "cache")
  }
  env.OPENCODE_PROFILE = name
  env.OPENCODE_PROFILES_ROOT = profilesRoot()
  return env
}

async function switchProfile(context: any, target: string) {
  if (target === currentProfile()) {
    context.ui.toast.show({ message: `Already using profile "${target}"`, variant: "info" })
    return
  }
  try {
    await ensureProfile(target)
  } catch (error: any) {
    context.ui.toast.show({
      title: "Could not create profile",
      message: String(error?.message ?? error),
      variant: "error",
      duration: 8000,
    })
    return
  }

  const env = targetEnv(target)
  const bin = process.env.OCP_OPENCODE_BIN || process.execPath
  let child: ReturnType<typeof spawn> | undefined
  try {
    // Suspend (not destroy) the current TUI so this process keeps running and
    // the shell that launched us waits for the new TUI to finish.
    await context.renderer.suspend()
    child = spawn(bin, [], { env, cwd: process.cwd(), stdio: "inherit", windowsHide: false })
    await new Promise<void>((resolve, reject) => {
      child!.once("spawn", () => resolve())
      child!.once("error", (error) => reject(error))
    })
  } catch (error: any) {
    if (child) child = undefined
    try {
      await context.renderer.resume()
    } catch {}
    context.ui.toast.show({
      title: "Profile switch failed",
      message: String(error?.message ?? error),
      variant: "error",
      duration: 8000,
    })
    return
  }

  const code = await new Promise<number>((resolve) => {
    child!.once("exit", (exitCode, signal) => resolve(exitCode ?? (signal ? 1 : 0)))
  })
  // Tear down the suspended renderer properly before returning to the CLI.
  try {
    context.renderer.destroy()
  } catch {
    // The renderer may already be gone; we are exiting anyway.
  }
  process.exitCode = code
}

async function switchFlow(context: any, preset?: string) {
  let target = preset?.trim()
  if (target) {
    if (!validName(target)) {
      context.ui.toast.show({
        title: "Invalid profile name",
        message: `"${target}" is not valid. Use letters, digits, ".", "_" or "-".`,
        variant: "error",
        duration: 6000,
      })
      return
    }
    if (!profileExists(target)) {
      const create = await context.ui.dialog.confirm({
        title: "Create profile",
        message: `Profile "${target}" does not exist yet. Create it and switch to it?`,
        label: { confirm: "Create & switch", cancel: "Cancel" },
      })
      if (!create) return
    }
    if (target === currentProfile()) {
      context.ui.toast.show({ message: `Already using profile "${target}"`, variant: "info" })
      return
    }
    const ok = await context.ui.dialog.confirm({
      title: "Switch profile",
      message: `Switch from "${currentProfile()}" to "${target}"? OpenCode will restart.`,
      label: { confirm: "Switch", cancel: "Cancel" },
    })
    if (!ok) return
    await switchProfile(context, target)
    return
  }

  const names = await listProfiles()
  const NEW = "__new__"
  const selected = await context.ui.dialog.select<string>({
    title: "Switch profile",
    placeholder: "Select a profile",
    current: currentProfile(),
    options: [
      ...names.map((name) => ({
        title: name === currentProfile() ? `${name} (current)` : name,
        value: name,
        description: name === "default" ? "Standard OpenCode folders" : profileDir(name),
      })),
      { title: "+ New profile…", value: NEW, description: "Create a new isolated profile", category: "Actions" },
    ],
  })
  if (selected === undefined || selected === null) return

  if (selected === NEW) {
    const raw = await context.ui.dialog.prompt({
      title: "New profile",
      description: "Letters, digits, dots, dashes and underscores.",
      placeholder: "work",
    })
    const name = raw?.trim()
    if (!name) return
    if (!validName(name)) {
      context.ui.toast.show({
        title: "Invalid profile name",
        message: `"${name}" is not valid. Use letters, digits, ".", "_" or "-".`,
        variant: "error",
        duration: 6000,
      })
      return
    }
    if (profileExists(name)) {
      context.ui.toast.show({ message: `Profile "${name}" already exists.`, variant: "warning" })
      return
    }
    await switchProfile(context, name)
    return
  }

  if (selected === currentProfile()) {
    context.ui.toast.show({ message: `Already using profile "${selected}"`, variant: "info" })
    return
  }
  const ok = await context.ui.dialog.confirm({
    title: "Switch profile",
    message: `Switch from "${currentProfile()}" to "${selected}"? OpenCode will restart.`,
    label: { confirm: "Switch", cancel: "Cancel" },
  })
  if (!ok) return
  await switchProfile(context, selected)
}

export default Plugin.define({
  id: "opencode.profile",
  setup(context) {
    context.keymap.layer(() => ({
      mode: "global",
      priority: 20,
      commands: [
        {
          id: "profile.switch",
          title: "Switch profile",
          description: "Switch to another OpenCode profile (isolated config, auth, MCPs, skills and sessions)",
          group: "Profile",
          palette: true,
          slash: { name: "profile", aliases: ["profiles"], arguments: true },
          suggested: true,
          run: (input) => switchFlow(context, input),
        },
      ],
    }))
  },
})
