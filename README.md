# HiveMind

Bee Swarm Simulator account sync, StatMonitor telemetry recorder, and **opt-in VIP Private-Server Monitor** for **Delta / Roblox** (Elerium + Lucide UI, zero external module `HttpGet` dependencies, shared state in `_G.BlueHiveSync`).

## Quick Run (1-Line Loader)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/main.lua"))()
```

- Always loads the latest built `main.lua` directly from GitHub Raw CDN (no paste limits, zero Vercel deploy usage).
- **Read-Only Sync & Telemetry:** The account sync and StatMonitor pipeline never calls `FireServer`, `InvokeServer`, equips, teleports, item commands, or function hooks.
- **Opt-In VIP Server Monitor:** Integrated natively in the **Monitor** tab (formerly standalone `BSS-Monitor`). Starts **PAUSED** by default (`autoStart = false`); when explicitly started in a private server you own, it checks player hive level requirements, runs `/kick` or `/ban` chat commands via `VirtualInputManager`, automatically escalates rejoining kicked players to `/ban` (`Ban on Rejoin`, on by default), supports mobile webhook fallback with `@mention` + tap-to-copy commands, and sends moderation embeds to its own dedicated Discord webhook URL.
- **Opt-In Auto-Rejoin & Private Server Link (v2.4.0):** Adapted from `atlasbss` for universal Delta / Lua 5.1 (`autoRejoin = false` by default, `Public Server Fallback` OFF by default for VIP hosts). Supports `?privateServerLinkCode=`, `?linkCode=`, or raw numeric codes, embedded post-teleport error watcher (`512–767`), Error 273 same-account guard, VIP Lag-Reset → cooldown → auto-rejoin handshake, Alt-Follow-Reset sync, soft-freeze watchdog, reversible Safe Mobile Anti-Lag, and Discord disconnect/rejoin embeds.
- **No Secrets Stored Here:** Your `Ingest URL`, `X-BSS-Key`, StatMonitor webhook, Monitor webhook, Discord User ID, Private Server Link, and whitelist stay strictly on your device inside `bss_sync_config.json`.

## Setup

1. Run the loader above in Delta or any Roblox executor.
2. **Config tab:** Paste your personal `hm_*` API key from Blue Hive Sync settings (the Ingest URL is built in) and click **Save & Sync Hive**. Manual sends, initial boot syncs, and **Save Local Hive .json** upload the hive snapshot **only** (never partial hourly graphs, and never resetting your 60m graph timer).
3. **Sync tab:** View sync status, rolling 60m graph timer, **Live Telemetry**, and trigger **Send Hive Snapshot** at any time.
4. **Monitor tab (VIP Server Hosts):**
   - If you previously used standalone `BSS-Monitor`, existing settings in `BSS-Monitor/config.json` (rules, timing, whitelist, Monitor webhook URL, Discord User ID) are **auto-migrated** into `bss_sync_config.json` on first run.
   - Monitor loads **PAUSED** (previewing live server hives without sending alerts or commands). Click **Start Monitor** (or toggle **Auto-Start on Load** in **Config**) to begin enforcement.
   - View live players, kicked/banned list, live controls, and **Server Health & Reset** (2-tap kick-all reset, optional **Auto-Reset on Sustained Lag**, and **Max Uptime Reset** in **Config**).
5. **Webhooks tab:** Configure **both** optional Discord webhooks in one place — **StatMonitor Graph** (`Send Test Graph`) and **VIP Monitor & Lag** (`Send Test Alert`, `Test Lag Alert (3x)`). Set an optional **VIP Server ID** in **Config → Lag & Reset Settings** to include a 1-tap Roblox Private Server Configure link in Discord alerts.
6. **Logs tab:** Unified **Activity Logs** (Sync + Monitor, `Log Level`, `Clear Logs`) plus **Dev & Diagnostics** (`Save Local Hive .json`, `Reset Hour Buffer`, `Test Chat`).

- **PC Hide/Show:** `;` (Semicolon)
- **Mobile / Delta:** Draggable floating toggle button (enabled by default on touchscreens)

## `_G.BSSMonitor` Compatibility Aliases

Existing runtime commands continue to work alongside `_G.BlueHiveSync`:

```lua
_G.BSSMonitor.start()                 -- Start VIP Monitor
_G.BSSMonitor.stop()                  -- Stop VIP Monitor
_G.BSSMonitor.toggle()                -- Toggle Monitor on/off
_G.BSSMonitor.scan()                  -- Run scan cycle (or preview scan when paused)
_G.BSSMonitor.status()                -- Get status table
_G.BSSMonitor.ban("username")         -- Manual kick/ban
_G.BSSMonitor.getLowestStats()        -- Preview lowest-stat non-whitelisted player
_G.BSSMonitor.kickLowest()            -- /kick lowest-stat player (no rejoin ban)
_G.BSSMonitor.whitelist("username")   -- Add to whitelist (persisted)
_G.BSSMonitor.unwhitelist("username") -- Remove from whitelist (persisted)
_G.BSSMonitor.testChat()              -- Send test chat message
_G.BSSMonitor.testWebhook()           -- Send test Monitor Discord alert
_G.BSSMonitor.lagStatus()             -- Get live ping, PhysFPS & uptime snapshot
_G.BSSMonitor.testLagAlert()          -- Send 3 separate test lag pings to Discord
_G.BSSMonitor.kickAll()               -- Kick everyone (stay in server)
_G.BSSMonitor.resetServer()           -- Kick everyone and leave to reset VIP server
_G.BSSMonitor.joinPrivateServer()     -- Join configured private server link
_G.BSSMonitor.rejoin()                -- Rejoin VIP link (or current server)
_G.BSSMonitor.setAntiLag(true)        -- Toggle reversible Safe Mobile Anti-Lag preset
_G.BSSMonitor.getLogs(20)             -- Read recent Monitor logs
_G.BSSMonitor.cleanup()               -- Full teardown
```

Legacy `_G.BSSMonitorConfig` overrides placed before the `loadstring` are also supported (`MINIMUM_LEVEL`, `REQUIRED_PERCENT`, `WEBHOOK_URL`, `DISCORD_USER_ID`, `DRY_RUN`, `USE_KICK`, `AUTO_START`, `WHITELIST`, `MOBILE_MODE`, etc.). Saved values in `bss_sync_config.json` take precedence after initial setup.

## Folder Structure

```text
src/
├── init.lua                # Entrypoint, cleanup, _G.BSSMonitor compat facade, background loops
├── core/                   # state.lua (_G.BlueHiveSync), json.lua, config.lua (+ legacy migration)
├── readers/                # stats.lua, world.lua, buffs.lua, telemetry.lua
├── network/                # sync.lua (ingest, test graph, local export)
├── monitor/                # logger.lua, scanner.lua, chat.lua, webhook.lua, engine.lua, lag.lua
└── ui/                     # theme.lua, notify.lua, window.lua, tabs.lua, monitor_tab.lua, webhooks_tab.lua, config_tab.lua, logs_tab.lua
scripts/
└── build.mjs               # Zero-dependency bundler + syntax/vararg/remote/privacy validator
main.lua                    # Built standalone output served by GitHub Raw CDN
```

## Rebuilding Locally

```bash
node scripts/build.mjs
```

See [`DELTA_COMPATIBILITY.md`](DELTA_COMPATIBILITY.md) for strict Delta / Roblox Lua 5.1 rules.
