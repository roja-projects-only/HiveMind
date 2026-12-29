# HiveMind

100% **read-only** Bee Swarm Simulator account sync & StatMonitor telemetry recorder for **Delta / Roblox** (Elerium + Lucide UI, zero external UI `HttpGet` dependencies, shared state in `_G.BlueHiveSync`).

## Quick Run (1-Line Loader)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/main.lua"))()
```

- Always loads the latest built `main.lua` directly from GitHub Raw CDN (no paste limits, zero Vercel deploy usage).
- **100% Read-Only:** Never calls `FireServer`, `InvokeServer`, equips, teleports, item commands, or function hooks.
- **No Secrets Stored Here:** Your `Ingest URL`, `X-BSS-Key`, and optional `Discord Webhook URL` stay strictly on your device inside `bss_sync_config.json` (keyed automatically by `LP.UserId`).

## Setup

1. Run the loader above in Delta or any Roblox executor.
2. Open the **Setup** tab:
   - Enter your **Ingest URL** (`https://<your-dashboard>/api/ingest`)
   - Enter your **X-BSS-Key**
3. *(Optional)* Open the **Webhook** tab, paste a Discord webhook URL, and click **Send Test Graph** to verify PNG delivery.
4. Click **Send Now** in **Sync** — auto-sync runs every 1 hour with hourly StatMonitor telemetry.

- **PC Hide/Show:** `;` (Semicolon)
- **Mobile / Delta:** Draggable floating toggle button (enabled by default on touchscreens)

## Folder Structure

```text
src/
├── init.lua                # Entrypoint, cleanup, background loops
├── core/                   # state.lua (_G.BlueHiveSync), json.lua, config.lua
├── readers/                # stats.lua, world.lua, buffs.lua, telemetry.lua
├── network/                # sync.lua (ingest, test graph, local export)
└── ui/                     # theme.lua, notify.lua, window.lua, tabs.lua
scripts/
└── build.mjs               # Zero-dependency bundler + syntax/vararg/read-only/privacy validator
main.lua                    # Built standalone output served by GitHub Raw CDN
```

## Rebuilding Locally

```bash
node scripts/build.mjs
```

See [`DELTA_COMPATIBILITY.md`](DELTA_COMPATIBILITY.md) for strict Delta / Roblox Lua 5.1 rules.
