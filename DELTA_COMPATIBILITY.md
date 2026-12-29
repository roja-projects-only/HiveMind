# Delta & Roblox Executor Lua Compatibility Guide

Why `.lua` instead of `.luau`? Delta and other Roblox script executors run scripts via `loadstring(game:HttpGet(...))()` in an environment closer to **classic Lua 5.1 + Roblox globals**. Keeping all modules universal avoids parser/runtime failures.

## Rules Enforced by `scripts/build.mjs`

1. **Global `_G.BlueHiveSync` namespace** for shared state, config, module registry (`_G.BlueHiveSync.Require`), UI handles, live telemetry, and `Cleanup()`.
2. **No Luau-only syntax:** No `const`, `export type`, type annotations, compound assignments (`+=`, `-=`, `*=`, `/=`, `%=`), or `--!nocheck`/`--!strict` directives.
3. **No multi-return varargs inside Roblox APIs:** Never write `FindFirstChild(select(i, ...))` or `WaitForChild(select(i, ...))` — in Lua 5.1/Roblox, extra return values become the 2nd parameter (`recursive: bool`), throwing `Unable to cast string to bool`. Always capture into a local variable first (`local args = { ... }; local child = args[i]`).
4. **100% Read-Only:** No `FireServer`, `InvokeServer`, `ItemPackageEvent`, `PlayerActivesCommand`, `:Equip(`, `TeleportService`, or function hooks.
5. **Public-Repo Privacy Guard:** Build fails if personal URLs, Roblox UserIds, or Discord webhooks are ever committed to `src/`.
6. **Executor API Shims:**
   - HTTP: `request or http_request or (http and http.request) or (syn and syn.request) or (fluxus and fluxus.request)` (accepts `StatusCode`/`Body` and lowercase variants).
   - Upvalues: `(debug and debug.getupvalue) or getupvalue`.
   - GUI parent: `pcall(gethui)` -> `CoreGui` -> `LP:WaitForChild("PlayerGui")`.
   - Touch & Mouse: `InputBegan` + `InputChanged` supporting both `MouseButton1` and `Touch`.
