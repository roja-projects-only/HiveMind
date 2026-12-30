# AGENTS.md — Operating Instructions for HiveMind

Persistent instructions for agents working on **HiveMind** (`https://github.com/roja-projects-only/HiveMind`), the public, read-only Bee Swarm Simulator sync client, StatMonitor telemetry recorder, and opt-in VIP Private-Server Monitor for Delta / Roblox.

## 1. Mandatory BSS Client Reference (`bss-client-ref/`)
- Always inspect **`bss-client-ref/`** (`bss-client-ref/scripts/` and `bss-client-ref/sourcemap.json`, local gitignored decompiled BSS client reference) **before** implementing or debugging any BSS client reader, stat lookup, buff/passive/beequip decoder, or event listener (`ClientStatCache`, `ReplicatedStorage.Events`, `CollectiblesAnimator`, `BuffTile`, `PassiveTile`, `LocalBalloons`, `LocalFX`, `LocalPlanters`, `Beequips`, etc.).
- Never guess Roblox instance paths, upvalue indexes, table keys, or event argument shapes when `bss-client-ref/` can verify them directly.
- **`bss-client-ref/` is strictly local and gitignored** — never commit or push it to the public repository, and do not modify files inside it.

## 2. Delta & Universal Lua 5.1 Rules
- Keep all scripts as **`.lua`** (NOT `.luau`) and follow [`DELTA_COMPATIBILITY.md`](DELTA_COMPATIBILITY.md).
- Store shared state, modules, UI handles, live telemetry, and cleanup in **`_G.BlueHiveSync`** (with `_G.BSSMonitor` compatibility aliases for the integrated VIP Server Monitor).
- Avoid Luau-only syntax: `continue`, `const`, `export type`, type annotations, compound assignments (`+=`, `-=`, `*=`, `/=`, `%=`), and `--!nocheck` / `--!strict` / `--!nonstrict` / `--!native` directives.
- Never pass multi-return `select(...)` directly into `FindFirstChild` / `WaitForChild` — capture a single local variable first.
- Use executor shims from `core/state.lua` / `DELTA_COMPATIBILITY.md` for HTTP requests, `getupvalue`, GUI parenting, and UTF-8 strings.

## 3. Read-Only Sync, Telemetry & Diagnostic Tools
- All sync code (`src/readers/`, `src/network/`), telemetry collectors, and standalone diagnostic scripts (`tools/`) must stay **100% read-only**.
- Never call gameplay remotes, `ItemPackageEvent`, `PlayerActivesCommand`, `:Equip(`, `TeleportService`, or `hookfunction` in sync, telemetry, or diagnostic tools.
- For live event monitoring in telemetry/tools, use **passive `.OnClientEvent:Connect(...)`** and direct read-only table/instance reads only, and disconnect every connection cleanly on teardown.
- The integrated VIP Server Monitor (`src/monitor/`) is opt-in and loads **PAUSED** by default (`autoStart = false`).

## 4. Public Repository Privacy & Build Workflow
- Never commit personal URLs, Roblox usernames, UserIds, Discord webhooks, `hm_*` API keys, runtime configs (`bss_sync_config.json`, `bss_telemetry_buf_*.json`, `bss_telemetry_probe*.json`), or `bss-client-ref/`.
- Always edit source modules under `src/**/*.lua` — never edit `main.lua` directly.
- Always run **`node scripts/build.mjs`** after editing `src/` to rebuild `main.lua` and run syntax, vararg, read-only, privacy, zero-emoji, and webhook icon checks.
- Do not push to remote unless explicitly requested.

## 5. Standalone Diagnostic Tools (`tools/`)
- Place exploratory and verification scripts under `tools/` (NOT in `MODULE_ORDER` inside `scripts/build.mjs`, so they are never bundled into `main.lua`).
- Diagnostic scripts must still pass `validateLuaBundle()` from `scripts/build.mjs` (Lua 5.1 syntax, balanced blocks, read-only safety, and privacy leak guards).
