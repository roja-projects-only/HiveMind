-- monitor/antilag.lua — Safe, reversible mobile anti-lag preset (zero hooks, zero instance destruction).
local G = _G.BlueHiveSync
local Lighting = G.Services.Lighting

local AntiLag = {
	Enabled = false,
}

local function captureBaseline()
	if type(G._antiLagSnapshot) == "table" then
		return G._antiLagSnapshot
	end
	local snap = {}
	pcall(function()
		local r = settings().Rendering
		snap.qualityLevel = r.QualityLevel
	end)
	pcall(function()
		if Lighting then
			snap.globalShadows = Lighting.GlobalShadows
			snap.fogEnd = Lighting.FogEnd
		end
	end)
	pcall(function()
		local tr = workspace and workspace.Terrain
		if tr then
			snap.waterWaveSize = tr.WaterWaveSize
			snap.waterWaveSpeed = tr.WaterWaveSpeed
			snap.waterReflectance = tr.WaterReflectance
			snap.waterTransparency = tr.WaterTransparency
		end
	end)
	G._antiLagSnapshot = snap
	return snap
end

function AntiLag.Apply(enabled)
	local on = (enabled == true)
	if on then
		captureBaseline()
		pcall(function()
			settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		end)
		pcall(function()
			if Lighting then
				Lighting.GlobalShadows = false
				Lighting.FogEnd = 1000000000
			end
		end)
		pcall(function()
			local tr = workspace and workspace.Terrain
			if tr then
				tr.WaterWaveSize = 0
				tr.WaterWaveSpeed = 0
				tr.WaterReflectance = 0
				tr.WaterTransparency = 0
			end
		end)
		AntiLag.Enabled = true
		return true
	end
	return AntiLag.Restore()
end

function AntiLag.Restore()
	local snap = G._antiLagSnapshot
	if type(snap) == "table" then
		pcall(function()
			if snap.qualityLevel ~= nil then
				settings().Rendering.QualityLevel = snap.qualityLevel
			end
		end)
		pcall(function()
			if Lighting then
				if snap.globalShadows ~= nil then
					Lighting.GlobalShadows = snap.globalShadows
				end
				if snap.fogEnd ~= nil then
					Lighting.FogEnd = snap.fogEnd
				end
			end
		end)
		pcall(function()
			local tr = workspace and workspace.Terrain
			if tr then
				if snap.waterWaveSize ~= nil then
					tr.WaterWaveSize = snap.waterWaveSize
				end
				if snap.waterWaveSpeed ~= nil then
					tr.WaterWaveSpeed = snap.waterWaveSpeed
				end
				if snap.waterReflectance ~= nil then
					tr.WaterReflectance = snap.waterReflectance
				end
				if snap.waterTransparency ~= nil then
					tr.WaterTransparency = snap.waterTransparency
				end
			end
		end)
	end
	AntiLag.Enabled = false
	return true
end

G.Monitor.AntiLag = AntiLag
return AntiLag
