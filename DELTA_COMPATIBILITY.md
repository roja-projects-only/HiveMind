# Delta & Roblox Executor Lua Compatibility Guide

Why `.lua` instead of `.luau`? Delta and other Roblox script executors run scripts via `loadstring(game:HttpGet(...))()` in an environment closer to **classic Lua 5.1 + Roblox globals**. Keeping all modules universal avoids parser/runtime failures.

## Rules Enforced by `scripts/build.mjs`

1. **Global `_G.BlueHiveSync` namespace** for shared state, config, module registry (`_G.BlueHiveSync.Require`), UI handles, live telemetry, VIP Monitor engine, and `Cleanup()`. Runtime compatibility aliases are also exposed on `_G.BSSMonitor`.
2. **No Luau-only syntax:** No `continue`, `const`, `export type`, type annotations, compound assignments (`+=`, `-=`, `*=`, `/=`, `%=`), or `--!nocheck`/`--!strict` directives.
3. **No multi-return varargs inside Roblox APIs:** Never write `FindFirstChild(select(i, ...))` or `WaitForChild(select(i, ...))` — in Lua 5.1/Roblox, extra return values become the 2nd parameter (`recursive: bool`), throwing `Unable to cast string to bool`. Always capture into a local variable first (`local args = { ... }; local child = args[i]`).
4. **Module-Scoped Read-Only Safety:** No `FireServer`, `InvokeServer`, `ItemPackageEvent`, `PlayerActivesCommand`, `:Equip(`, or function hooks anywhere. `TeleportService` and `ExperienceService` are forbidden across all sync/telemetry modules (`core/`, `readers/`, `network/`, `tools/`) and allowed **only** inside the opt-in `src/monitor/rejoin.lua` + `src/monitor/rejoin_watcher.lua` modules (`autoRejoin = false` by default). The opt-in VIP Server Monitor (`src/monitor/`) loads **PAUSED** by default and uses `VirtualInputManager:SendKeyEvent` chat commands (`/kick` or `/ban`) only when explicitly started or invoked manually.
5. **Public-Repo Privacy Guard:** Build fails if personal URLs, Roblox UserIds, personal usernames, Discord webhooks, `hm_*` keys, or `privateServerLinkCode=` links are ever committed to `src/`.
6. **Executor API Shims:**
   - HTTP: `request or http_request or (http and http.request) or (syn and syn.request) or (fluxus and fluxus.request)` (accepts `StatusCode`/`Body` and lowercase variants).
   - Upvalues: `(debug and debug.getupvalue) or getupvalue`.
   - GUI parent: `pcall(gethui)` -> `CoreGui` -> `LP:WaitForChild("PlayerGui")`.
   - Touch & Mouse: `InputBegan` + `InputChanged` supporting both `MouseButton1` and `Touch`.
   - UTF-8 strings: Use literal UTF-8 instead of `\xHH` or `\u{...}` escapes.
