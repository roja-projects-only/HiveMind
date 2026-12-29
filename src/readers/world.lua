-- readers/world.lua — Read-only FlowerZones lookup, Hive Phase state, and LocalPlanters reader.
local G = _G.BlueHiveSync
local LP = G.Account.LP
local D = G.Data
local Env = G.Env

local W = {}

function W.loadZones()
	Env.tClear(D.zones)
	local fz = workspace:FindFirstChild("FlowerZones")
	if not fz then
		return
	end
	local kids = fz:GetChildren()
	for i = 1, #kids do
		local z = kids[i]
		if z:IsA("BasePart") then
			local p = z.Position
			local h = z.Size * 0.5
			D.zones[#D.zones + 1] = {
				z.Name,
				p.X - h.X - 4,
				p.X + h.X + 4,
				p.Y - 12,
				p.Y + 45,
				p.Z - h.Z - 4,
				p.Z + h.Z + 4,
			}
		end
	end
end

function W.findField(pos)
	if not pos then
		return nil
	end
	if #D.zones == 0 then
		W.loadZones()
	end
	local x = pos.X
	local y = pos.Y
	local z = pos.Z
	for i = 1, #D.zones do
		local q = D.zones[i]
		if x >= q[2] and x <= q[3] and y >= q[4] and y <= q[5] and z >= q[6] and z <= q[7] then
			return q[1]
		end
	end
	return nil
end

function W.nectarOf(field)
	if not field then
		return "Unknown"
	end
	for nectar, list in pairs(D.nFields) do
		for i = 1, #list do
			if list[i] == field then
				return nectar
			end
		end
	end
	return "Unknown"
end

function W.state()
	-- 2 = Converting, 1 = Gathering (inside FlowerZone), 0 = Other
	local hv = LP:FindFirstChild("Honeycomb")
	local hive = hv and hv.Value or nil
	if hive then
		local ph = hive:FindFirstChild("Phase")
		if ph and tostring(ph.Value) ~= "Idle" then
			return 2, nil
		end
	end
	local ch = LP.Character
	local rt = ch and ch:FindFirstChild("HumanoidRootPart") or nil
	if rt then
		local f = W.findField(rt.Position)
		if f then
			return 1, f
		end
	end
	return 0, nil
end

function W.planters()
	local out = {}
	local plMod = G.Mods and G.Mods.Planters
	if plMod and type(plMod.CheckForNearbyHarvestablePlanters) == "function" and type(Env.getUpval) == "function" then
		local ok, ps = pcall(Env.getUpval, plMod.CheckForNearbyHarvestablePlanters, 1)
		if ok and type(ps) == "table" then
			for _, p in pairs(ps) do
				if type(p) == "table" and p.Type then
					local f = W.findField(p.Pos) or "Unknown"
					local gp = tonumber(p.GrowthPercent) or 0
					if gp <= 1.01 then
						gp = gp * 100
					end
					out[#out + 1] = {
						name = tostring(p.Type) .. " Planter",
						field = f,
						nectar = W.nectarOf(f),
						growthPct = Env.clamp(math.floor(gp + 0.5), 0, 100),
						puffshroom = p.Puffshroom == true,
					}
					if #out >= 5 then
						break
					end
				end
			end
		end
	end
	return out
end

G.Readers = G.Readers or {}
G.Readers.World = W
return W
