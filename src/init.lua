-- init.lua — Entrypoint for Blue Hive Sync (_G.BlueHiveSync modular build).
local G = _G.BlueHiveSync

-- Core
G.Require("core/state")
G.Require("core/json")
G.Require("core/config")

-- Readers
G.Require("readers/stats")
G.Require("readers/world")
G.Require("readers/buffs")
G.Require("readers/telemetry")

-- Network
G.Require("network/sync")

-- UI
G.Require("ui/theme")
local Win = G.Require("ui/window")
local Tabs = G.Require("ui/tabs")

local winObj = Win.create()
Tabs.build(winObj)

-- Idempotent teardown stored on _G.BlueHiveSync.Cleanup
local function cleanup()
	local ST = G.State
	if ST.cleaned then
		return
	end
	ST.cleaned = true
	ST.alive = false
	for i = 1, #ST.conns do
		pcall(function()
			ST.conns[i]:Disconnect()
		end)
	end
	G.Env.tClear(ST.conns)
	if G.UI.Screen then
		pcall(function()
			G.UI.Screen:Destroy()
		end)
	end
end
G.Cleanup = cleanup

-- Boot read-only telemetry & hourly auto-sync loop
local World = G.Readers.World
local Tele = G.Telemetry
local Net = G.Network
local Env = G.Env
local U = G.Util
local Const = G.Const
local ST = G.State
local cfg = G.Config

World.loadZones()

Env.tSpawn(function()
	pcall(Tele.sampleBuff)
	pcall(Tele.sampleHoney)
	if G.UI.UpdateLabels then
		G.UI.UpdateLabels()
	end

	if cfg.autoEnabled and U.trim(cfg.url) ~= "" and G.GetKey() ~= "" then
		Net.setStatus("Initial auto-sync in 6s...", G.Theme.C.Sky)
		Env.tWait(6)
		if ST.alive and cfg.autoEnabled then
			Net.doSync("auto")
		end
	end

	local nextBuff = os.clock() + Const.BUFF_SEC
	local nextHoney = os.clock() + Const.HONEY_SEC

	while ST.alive do
		Env.tWait(1)
		if not ST.alive then
			break
		end
		local c = os.clock()
		if c >= nextBuff then
			nextBuff = c + Const.BUFF_SEC
			pcall(Tele.sampleBuff)
		end
		if c >= nextHoney then
			nextHoney = c + Const.HONEY_SEC
			pcall(Tele.sampleHoney)
		end
		if cfg.autoEnabled and not ST.sending and os.time() >= ST.nextAt then
			if U.trim(cfg.url) ~= "" and G.GetKey() ~= "" then
				Env.tSpawn(function()
					Net.doSync("auto")
				end)
			else
				ST.nextAt = os.time() + Const.SYNC_SEC
			end
		end
		if G.UI.UpdateLabels then
			G.UI.UpdateLabels()
		end
	end
end)

print("[Blue Hive Sync] Loaded for " .. G.Account.LP.Name .. " (" .. G.Account.BADGE .. ", UserId " .. G.Account.UID .. ") via _G.BlueHiveSync.")
