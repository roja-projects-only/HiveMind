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

function R.cloneNumericMap(tbl)
	local out = {}
	if type(tbl) == "table" then
		for k, v in pairs(tbl) do
			local n = tonumber(v)
			if n and n == n then
				out[tostring(k)] = n
			end
		end
	end
	return out
end

function R.diffNumericMaps(a, b, maxKeys)
	local out = {}
	if type(b) ~= "table" then
		return out
	end
	local items = {}
	for k, vb in pairs(b) do
		local va = (type(a) == "table" and tonumber(a[k])) or 0
		local d = vb - va
		if d > 0 then
			items[#items + 1] = { k = k, d = d }
		end
	end
	if maxKeys and #items > maxKeys then
		table.sort(items, function(x, y)
			return x.d > y.d
		end)
		for i = 1, maxKeys do
			out[items[i].k] = items[i].d
		end
	else
		for i = 1, #items do
			out[items[i].k] = items[i].d
		end
	end
	return out
end

function R.balloon(st)
	if type(st) ~= "table" or type(st.HiveBalloon) ~= "table" then
		return nil
	end
	local hb = st.HiveBalloon
	return {
		pollen = tonumber(hb.Pollen) or 0,
		pollenReached = tonumber(hb.PollenReached) or 0,
		lastDecay = tonumber(hb.LastDecayUpdate) or 0,
	}
end

function R.pollenSnap(st)
	local out = {
		all = 0,
		converted = 0,
		convertedAtHive = 0,
		colors = {},
		zones = {},
		byTag = {},
	}
	if type(st) ~= "table" or type(st.Totals) ~= "table" or type(st.Totals.Pollen) ~= "table" then
		return out
	end
	local p = st.Totals.Pollen
	out.all = tonumber(p.All) or 0
	out.converted = tonumber(p.Converted) or 0
	out.convertedAtHive = tonumber(p.ConvertedAtHive) or 0
	out.colors = R.cloneNumericMap(p.Colors)
	out.zones = R.cloneNumericMap(p.Zones)
	out.byTag = R.cloneNumericMap(p.ByTag)
	return out
end

function R.collectiblesSnap(st)
	if type(st) ~= "table" or type(st.Totals) ~= "table" then
		return {}
	end
	return R.cloneNumericMap(st.Totals.Collectibles)
end

function R.happeningsSnap(st)
	if type(st) ~= "table" or type(st.Totals) ~= "table" then
		return {}
	end
	return R.cloneNumericMap(st.Totals.Happenings)
end

function R.farmingScalars(st)
	local out = {
		conversionLinks = 0,
		starsCaught = 0,
		coconutsCaught = 0,
		coconutsSpawned = 0,
		numHoneyToggles = 0,
		flowersPollinated = 0,
		honeyFromPetals = 0,
		bloomsDefeated = 0,
		farmedHoney = 0,
	}
	if type(st) ~= "table" or type(st.Totals) ~= "table" then
		return out
	end
	local tot = st.Totals
	out.conversionLinks = tonumber(tot["Conversion Links"]) or 0
	out.starsCaught = tonumber(tot.StarsCaught) or 0
	out.coconutsCaught = tonumber(tot.CoconutsCaught) or 0
	out.coconutsSpawned = tonumber(tot.CoconutsSpawned) or 0
	out.numHoneyToggles = tonumber(tot.NumHoneyToggles) or 0
	out.flowersPollinated = tonumber(tot.FlowersPollinated) or 0
	out.honeyFromPetals = tonumber(tot.HoneyFromPetals) or 0
	out.farmedHoney = tonumber(tot.FarmedHoney) or 0
	if type(tot.Blooms) == "table" and type(tot.Blooms.Defeated) == "table" then
		out.bloomsDefeated = tonumber(tot.Blooms.Defeated.Any) or 0
	end
	return out
end

function R.abilitiesSnap(st)
	local out = {}
	if type(st) ~= "table" or type(st.Abilities) ~= "table" then
		return out
	end
	for k, ab in pairs(st.Abilities) do
		if type(ab) == "table" and type(ab.TriggerValues) == "table" then
			out[tostring(k)] = tonumber(ab.TriggerValues[1]) or 0
		end
	end
	return out
end

function R.hiveMeta(st)
	if type(st) ~= "table" then
		return nil
	end
	local beeCount = 0
	local giftedCount = 0
	local levelSum = 0
	local hc = st.Honeycomb
	if type(hc) == "table" then
		for x = 1, 5 do
			local col = hc["x" .. tostring(x)]
			if type(col) == "table" then
				for y = 1, 10 do
					local c = col["y" .. tostring(y)]
					if type(c) == "table" and c.Type then
						beeCount = beeCount + 1
						levelSum = levelSum + (tonumber(c.Lvl) or 0)
						if type(c.Traits) == "table" then
							for ti = 1, #c.Traits do
								if c.Traits[ti] == "Gifted" then
									giftedCount = giftedCount + 1
									break
								end
							end
						end
					end
				end
			end
		end
	end
	local combosCount = 0
	if type(st.HiveCombos) == "table" and type(st.HiveCombos.Active) == "table" then
		for _, v in pairs(st.HiveCombos.Active) do
			if v then
				combosCount = combosCount + 1
			end
		end
	end
	local hat = nil
	if type(st.EquippedAccessories) == "table" and st.EquippedAccessories.Hat then
		hat = tostring(st.EquippedAccessories.Hat)
	end
	local avgLvl = 0
	if beeCount > 0 then
		avgLvl = math.floor((levelSum / beeCount) * 100 + 0.5) / 100
	end
	return {
		beeCount = beeCount,
		giftedCount = giftedCount,
		avgLevel = avgLvl,
		collector = st.EquippedCollector and tostring(st.EquippedCollector) or nil,
		hat = hat,
		activeCombosCount = combosCount,
	}
end

G.Readers = G.Readers or {}
G.Readers.Stats = R
return R
