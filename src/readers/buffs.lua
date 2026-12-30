-- readers/buffs.lua — Read-only BuffTile.GetBuffTile upvalue reader (28 buffs + 5 nectars).
local G = _G.BlueHiveSync
local U = G.Util
local D = G.Data
local Env = G.Env
local Stats = G.Readers.Stats

local B = {}

function B.read()
	local out = {}
	if not G.Mods.BuffTile or type(G.Mods.BuffTile.GetBuffTile) ~= "function" then
		G.Mods.BuffTile = Stats.req("Gui", "TileDisplay", "BuffTile")
	end
	local bt = G.Mods.BuffTile
	if not bt or type(bt.GetBuffTile) ~= "function" or type(Env.getUpval) ~= "function" then
		return out, false
	end

	local ok1, g1 = pcall(Env.getUpval, bt.GetBuffTile, 1)
	local ok2, g2 = pcall(Env.getUpval, bt.GetBuffTile, 2)
	local t1 = (ok1 and type(g1) == "table" and g1.TilesByTag) or nil
	local t2 = (ok2 and type(g2) == "table" and g2.TilesByTag) or nil
	if not t1 and not t2 then
		return out, false
	end

	local now = U.srvNow()

	local function tile(tag)
		if t1 and t1[tag] then
			return t1[tag]
		end
		if t2 and t2[tag] then
			return t2[tag]
		end
		return nil
	end

	local function scaled(tag, base, span, maxDur)
		local tl = tile(tag)
		if tl and type(tl.TimerStart) == "number" and type(tl.TimerDur) == "number" and tl.TimerDur > 0 then
			local rem = math.max(0, tl.TimerDur - (now - tl.TimerStart))
			local denom = maxDur or tl.TimerDur
			local frac = Env.clamp(rem / denom, 0, 1)
			return base + span * frac
		end
		return 0
	end

	for k, tag in pairs(D.combo) do
		local tl = tile(tag)
		if tl then
			out[k] = math.max(0, math.floor((tonumber(tl.Combo) or 1) + 0.5))
		else
			out[k] = 0
		end
	end

	for k, tag in pairs(D.bool) do
		if tile(tag) then
			out[k] = 1
		else
			out[k] = 0
		end
	end

	if tile("Guiding Star Aura") or tile("Guiding Star Aura+") then
		out.guiding = 1
	else
		out.guiding = 0
	end

	local bearOn = 0
	for i = 1, #D.bears do
		if tile(D.bears[i]) then
			bearOn = 1
			break
		end
	end
	out.bear = bearOn

	out.bloat = U.r2(scaled("Bubble Bloat", 1, 5))
	out.tideblessing = U.r2(scaled("Tide Blessing", 1.01, 0.19))

	for k, tag in pairs(D.nectars) do
		out[k] = Env.clamp(math.floor(scaled(tag, 0, 100, 86400) + 0.5), 0, 100)
	end

	return out, true
end

G.Readers = G.Readers or {}
G.Readers.Buffs = B
return B
