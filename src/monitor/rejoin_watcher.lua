-- Post-teleport recovery watcher for HiveMind Auto-Rejoin (embedded by scripts/build.mjs).
-- Pure Lua 5.1; runs while the destination server is still loading.
local source, loader, hivemindLoader, retries, placeId, linkCode, publicFallback = ...

local okExp, ExperienceService = pcall(function()
	return game:GetService("ExperienceService")
end)
local okGui, GuiService = pcall(function()
	return game:GetService("GuiService")
end)
if not okExp or not ExperienceService or not okGui or not GuiService then
	return
end

local function waitSec(sec)
	if task and type(task.wait) == "function" then
		task.wait(sec)
	else
		wait(sec)
	end
end

local function findQueueFn()
	local env = (type(getgenv) == "function" and getgenv()) or nil
	local names = { "queue_on_teleport", "queueonteleport", "queueteleport" }
	for i = 1, #names do
		local n = names[i]
		if env and type(env[n]) == "function" then
			return env[n]
		end
		if type(_G[n]) == "function" then
			return _G[n]
		end
	end
	return nil
end

local queueFn = findQueueFn()
local attemptsLeft = tonumber(retries) or 0
local useFallback = (publicFallback == true)

while not game:IsLoaded() do
	waitSec(1)
	local okCode, codeVal = pcall(function()
		return GuiService:GetErrorCode().Value
	end)
	local code = (okCode and tonumber(codeVal)) or 0
	if code >= 512 and code < 768 then
		waitSec(5)
		if queueFn and type(hivemindLoader) == "string" and hivemindLoader ~= "" then
			pcall(queueFn, hivemindLoader)
		end

		local params = {
			placeId = placeId,
		}

		-- 524 = PlaceLaunchUnauthorized (expired/unauthorized VIP link)
		if attemptsLeft > 1 and code ~= 524 and type(linkCode) == "string" and linkCode ~= "" then
			params.linkCode = linkCode
			if queueFn and type(loader) == "string" and type(source) == "string" then
				local fbStr = useFallback and "true" or "false"
				local nextCmd = string.format(loader, source, loader, hivemindLoader, attemptsLeft - 1, placeId, linkCode, fbStr)
				pcall(queueFn, nextCmd)
			end
			pcall(function()
				ExperienceService:LaunchExperience(params)
			end)
			return
		end

		if useFallback then
			pcall(function()
				ExperienceService:LaunchExperience(params)
			end)
		end
		return
	end
end
