-- readers/stats.lua — Read-only ClientStatCache, CoreStats backpack %, and Totals deltas.
local G = _G.BlueHiveSync
local RS = G.Services.RS
local LP = G.Account.LP
local D = G.Data
local Env = G.Env

local R = {}

function R.req(...)
	local n = RS
	local args = { ... }
	for i = 1, #args do
		if not n then
			return nil
		end
		local child = args[i]
		n = n:FindFirstChild(child)
	end
	if not n then
		return nil
	end
	local ok, mod = pcall(require, n)
	if ok then
		return mod
	end
	return nil
end

G.Mods = G.Mods or {}
G.Mods.CSC = R.req("ClientStatCache")
G.Mods.BuffTile = R.req("Gui", "TileDisplay", "BuffTile")
G.Mods.Planters = R.req("LocalPlanters")

function R.readCache()
	local csc = G.Mods.CSC
	if not csc or type(csc.Get) ~= "function" or type(Env.getUpval) ~= "function" then
		return nil
	end
	local ok, a, b = pcall(Env.getUpval, csc.Get, 1)
	if not ok then
		return nil
	end
	local up = (type(a) == "table") and a or b
	if type(up) == "table" then
		return up
	end
	return nil
end

function R.getStats(waitSec)
	local s = R.readCache()
	if s then
		return s
	end
	if not G.Mods.CSC then
		G.Mods.CSC = R.req("ClientStatCache")
	end
	if G.Mods.CSC and type(G.Mods.CSC.Get) == "function" then
		local ok, r = pcall(function()
			return G.Mods.CSC:Get()
		end)
		if ok and type(r) == "table" then
			return r
		end
	end
	local dl = os.clock() + (waitSec or 15)
	while os.clock() < dl do
		Env.tWait(0.25)
		s = R.readCache()
		if s then
			return s
		end
	end
	return nil
end

function R.bagPct()
	local core = LP:FindFirstChild("CoreStats")
	if not core then
		return nil
	end
	local p = core:FindFirstChild("Pollen")
	local m = core:FindFirstChild("Capacity")
	local pv = (p and tonumber(p.Value)) or 0
	local mv = (m and tonumber(m.Value)) or 0
	if mv <= 0 then
		return nil
	end
	return Env.clamp(math.floor((pv / mv) * 100 + 0.5), 0, 100)
end

function R.totals(st)
	local o = {
		bossKills = 0,
		vicKills = 0,
		bugKills = 0,
		planters = 0,
		questsDone = 0,
		balloonsCreated = 0,
	}
	if type(st) ~= "table" then
		return o
	end
	local tot = st.Totals
	if type(tot) == "table" then
		if type(tot.Kills) == "table" then
			for mob, n in pairs(tot.Kills) do
				local v = tonumber(n) or 0
				if D.boss[mob] then
					o.bossKills = o.bossKills + v
				elseif D.vic[mob] then
					o.vicKills = o.vicKills + v
				else
					o.bugKills = o.bugKills + v
				end
			end
		end
		o.planters = tonumber(tot.PlanterDataCreated) or 0
		o.balloonsCreated = tonumber(tot.BalloonsCreated) or 0
	end
	if type(st.Quests) == "table" and type(st.Quests.Completed) == "table" then
		o.questsDone = #st.Quests.Completed
	end
	return o
end

G.Readers = G.Readers or {}
G.Readers.Stats = R
return R
