-- monitor/logger.lua — Centralized level-filtered Monitor logger with 100-entry ring buffer.
local G = _G.BlueHiveSync

local Logger = {}

Logger.LEVELS = {
	DEBUG = 1,
	INFO = 2,
	WARN = 3,
	ERROR = 4,
	CRITICAL = 5,
	NONE = 6,
}

local LEVEL_NAMES = {}
for name, num in pairs(Logger.LEVELS) do
	LEVEL_NAMES[num] = name
end

local ACTION_LEVEL = {
	Scan = 1,
	Start = 2,
	Stop = 2,
	Info = 2,
	Sync = 2,
	Pass = 2,
	Skip = 2,
	PlayerJoin = 2,
	PlayerLeave = 2,
	Ban = 3,
	BanVerified = 3,
	Mobile = 3,
	BanFailed = 4,
	Error = 4,
}

Logger.ConsoleLevel = Logger.LEVELS.WARN
Logger.Buffer = {}
Logger.MaxBuffer = 100
Logger.Listeners = {}

function Logger.Init()
	local m = G.Config and G.Config.monitor
	if m and type(m.logLevel) == "string" then
		local lvl = Logger.LEVELS[string.upper(m.logLevel)]
		if lvl then
			Logger.ConsoleLevel = lvl
		end
	end
	return Logger
end

function Logger.SetLevel(levelNameOrNum)
	if type(levelNameOrNum) == "string" then
		local lvl = Logger.LEVELS[string.upper(levelNameOrNum)]
		if lvl then
			Logger.ConsoleLevel = lvl
		end
	elseif type(levelNameOrNum) == "number" then
		Logger.ConsoleLevel = levelNameOrNum
	end
end

function Logger.OnLog(callback)
	if type(callback) == "function" then
		Logger.Listeners[#Logger.Listeners + 1] = callback
	end
end

function Logger.Log(actionType, message)
	local level = ACTION_LEVEL[actionType] or Logger.LEVELS.INFO
	local msg = tostring(message or "")

	local entry = {
		time = os.date("%H:%M:%S"),
		type = tostring(actionType or "Info"),
		level = level,
		levelName = LEVEL_NAMES[level] or "INFO",
		message = msg,
	}

	table.insert(Logger.Buffer, 1, entry)
	while #Logger.Buffer > Logger.MaxBuffer do
		table.remove(Logger.Buffer)
	end

	if level >= Logger.ConsoleLevel then
		local prefix = (actionType == "Sync") and "[HiveMind]" or "[HiveMind Monitor]"
		if level >= Logger.LEVELS.ERROR then
			warn(prefix, "✗", msg)
		elseif level >= Logger.LEVELS.WARN then
			warn(prefix, msg)
		else
			print(prefix, msg)
		end
	end

	for i = 1, #Logger.Listeners do
		pcall(Logger.Listeners[i], entry)
	end
end

function Logger.Debug(message)
	Logger.Log("Scan", message)
end

function Logger.Info(message)
	Logger.Log("Info", message)
end

function Logger.Warn(message)
	Logger.Log("Ban", message)
end

function Logger.Error(message)
	Logger.Log("Error", message)
end

function Logger.GetAll()
	return Logger.Buffer
end

function Logger.GetByLevel(minLevel)
	if type(minLevel) == "string" then
		minLevel = Logger.LEVELS[string.upper(minLevel)] or 1
	end
	local filtered = {}
	for i = 1, #Logger.Buffer do
		local entry = Logger.Buffer[i]
		if entry.level >= minLevel then
			filtered[#filtered + 1] = entry
		end
	end
	return filtered
end

function Logger.GetRecent(count)
	local n = math.min(count or 20, #Logger.Buffer)
	local recent = {}
	for i = 1, n do
		recent[i] = Logger.Buffer[i]
	end
	return recent
end

function Logger.Clear()
	Logger.Buffer = {}
end

G.Monitor.Logger = Logger
return Logger
