-- readers/perf.lua — Zero-allocation RenderStepped FPS/frame-time accumulator & ping/server reader.
local G = _G.BlueHiveSync
local Players = G.Services.Players
local LP = G.Account.LP
local ST = G.State

local P = {}

local RunService = nil
local StatsService = nil
pcall(function()
	RunService = game:GetService("RunService")
end)
pcall(function()
	StatsService = game:GetService("Stats")
end)

local frames = 0
local dtSum = 0
local maxDt = 0
local drops = 0
local freezes = 0
local hooked = false

local function round1(v)
	if type(v) ~= "number" or v ~= v then
		return nil
	end
	return math.floor(v * 10 + 0.5) / 10
end

function P.init()
	if hooked or not RunService then
		return
	end
	hooked = true
	local ok, conn = pcall(function()
		return RunService.RenderStepped:Connect(function(dt)
			frames = frames + 1
			dtSum = dtSum + dt
			if dt > maxDt then
				maxDt = dt
			end
			if dt > 0.05 then
				drops = drops + 1
			end
			if dt > 0.25 then
				freezes = freezes + 1
			end
		end)
	end)
	if ok and conn then
		ST.conns[#ST.conns + 1] = conn
	end
end

local function readPingMs()
	local ping = nil
	if StatsService then
		pcall(function()
			local net = StatsService:FindFirstChild("Network")
			local ssi = net and net:FindFirstChild("ServerStatsItem")
			local dp = ssi and ssi:FindFirstChild("Data Ping")
			if dp and type(dp.GetValue) == "function" then
				local v = tonumber(dp:GetValue())
				if type(v) == "number" and v == v and v >= 0 then
					ping = v
				end
			end
		end)
	end
	if ping == nil then
		pcall(function()
			local np = LP:GetNetworkPing()
			if type(np) == "number" and np == np and np >= 0 then
				ping = np * 1000
			end
		end)
	end
	if ping == nil then
		return nil
	end
	return math.floor(ping + 0.5)
end

local function readPhysFps()
	local fps = nil
	pcall(function()
		local v = workspace:GetRealPhysicsFPS()
		if type(v) == "number" and v == v and v >= 0 then
			fps = round1(v)
		end
	end)
	return fps
end

local function readUptimeSec()
	local sec = nil
	pcall(function()
		local v = workspace.DistributedGameTime
		if type(v) == "number" and v == v and v >= 0 then
			sec = math.floor(v)
		end
	end)
	return sec
end

function P.sample()
	local curFrames = frames
	local curDtSum = dtSum
	local curMaxDt = maxDt
	local curDrops = drops
	local curFreezes = freezes

	frames = 0
	dtSum = 0
	maxDt = 0
	drops = 0
	freezes = 0

	local fps = nil
	if curDtSum > 0 and curFrames > 0 then
		fps = round1(curFrames / curDtSum)
	end

	return {
		pingMs = readPingMs(),
		fps = fps,
		physFps = readPhysFps(),
		maxFrameMs = math.floor(curMaxDt * 1000 + 0.5),
		drops = curDrops,
		freezes = curFreezes,
		uptimeSec = readUptimeSec(),
		players = #Players:GetPlayers(),
		jobId = tostring(game.JobId or ""),
	}
end

P.init()

G.Readers = G.Readers or {}
G.Readers.Perf = P
return P
