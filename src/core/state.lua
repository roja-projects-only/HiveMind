-- core/state.lua — Shared _G.BlueHiveSync state, services, executor shims, and BSS constants.
local G = _G.BlueHiveSync

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local TS = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local LP = Players.LocalPlayer
local UID = tostring(LP.UserId)
local BADGE = "HiveMind"

local httpReq = request
	or http_request
	or (http and http.request)
	or (syn and syn.request)
	or (fluxus and fluxus.request)

local getUpval = (debug and debug.getupvalue) or getupvalue

local function fallbackClamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

local function fallbackClear(t)
	for k in pairs(t) do
		t[k] = nil
	end
end

local function fallbackWait(s)
	return wait(s or 0)
end

local function fallbackSpawn(fn, ...)
	local args = { ... }
	local co = coroutine.create(function()
		fn(unpack(args))
	end)
	local ok, err = coroutine.resume(co)
	if not ok then
		warn("[Blue Hive Sync] spawn error: " .. tostring(err))
	end
end

local function fallbackDelay(sec, fn)
	if type(delay) == "function" then
		delay(sec, fn)
	else
		fallbackSpawn(function()
			fallbackWait(sec)
			fn()
		end)
	end
end

G.Services = {
	Players = Players,
	RS = RS,
	Http = Http,
	TS = TS,
	UIS = UIS,
	GuiService = GuiService,
	TextService = TextService,
	CoreGui = CoreGui,
	RunService = RunService,
	Lighting = Lighting,
}

G.Env = {
	httpReq = httpReq,
	getUpval = getUpval,
	clamp = math.clamp or fallbackClamp,
	tClear = (table and table.clear) or fallbackClear,
	tWait = (task and task.wait) or fallbackWait,
	tSpawn = (task and task.spawn) or fallbackSpawn,
	tDelay = (task and task.delay) or fallbackDelay,
	isTouch = UIS.TouchEnabled and not UIS.KeyboardEnabled,
}

G.Account = {
	LP = LP,
	UID = UID,
	BADGE = BADGE,
}

G.Const = {
	VERSION = "2.4.0",
	TELEMETRY_VERSION = "2.0",
	DEFAULT_URL = "https://private-bss.vercel.app/api/ingest",
	LOADER_URL = "https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/main.lua",
	ICON_BASE_URL = "https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/assets/icons",
	ICON_VERSION = "1",
	CFG_FILE = "bss_sync_config.json",
	STATE_FILE = "bss_sync_state_" .. UID .. ".json",
	LEGACY_MONITOR_CFG = "BSS-Monitor/config.json",
	BUF_FILE = "bss_telemetry_buf_" .. UID .. ".json",
	SYNC_SEC = 3600,
	MIN_GRAPH_SEC = 2700,
	SNAP_SEC = 14400,
	INACTIVITY_RESET_SEC = 1800,
	MAX_BUFFER_AGE_SEC = 7200,
	BUFF_SEC = 6,
	HONEY_SEC = 60,
	PERF_SEC = 30,
}

G.State = {
	alive = true,
	conns = {},
	sending = false,
	testing = false,
	anchorAt = os.time(),
	nextAt = os.time() + G.Const.SYNC_SEC,
	lastSent = "Never",
	lastSentAt = 0,
	lastSnapAt = 0,
	lastSnapSig = "",
	failStreak = 0,
	resumedSession = false,
	rejoinedServer = false,
	rejoinStartedAt = 0,
	rejoinTarget = "",
	wasMonitorRunning = false,
	rejoinedFromHiveMind = false,
	rejoinDowntimeSec = 0,
	cleaned = false,
}

G.Live = {
	state = 0,
	field = "—",
	bag = 0,
	blessing = 0,
	bloat = 0,
	tide = 0,
	estHph = 0,
	n = { com = 0, mot = 0, sat = 0, ref = 0, inv = 0 },
}

G.UI = {}
G.Monitor = {}

G.Data = {
	combo = {
		haste = "Haste",
		redboost = "Red Boost",
		blueboost = "Blue Boost",
		whiteboost = "White Boost",
		focus = "Focus",
		bombcombo = "Bomb Combo",
		balloonaura = "Balloon Aura",
		clock = "Wealth Clock",
		inspire = "Inspire",
		pollenmark = "Pollen Mark",
		honeymark = "Honey Mark",
		reindeerfetch = "Reindeer Guidance",
		blessing = "Balloon Blessing",
		mondo = "Mondo Chick Blessing",
	},
	bool = {
		melody = "Melody",
		jbshare = "Jelly Bean Sharing Bonus",
		babylove = "Baby Love",
		festivemark = "Festive Mark",
		popstar = "Pop Star Aura",
	},
	bears = {
		"Brown Bear Morph",
		"Black Bear Morph",
		"Polar Bear Morph",
		"Panda Bear Morph",
		"Gummy Bear Morph",
		"Mother Bear Morph",
		"Science Bear Morph",
	},
	nectars = {
		comforting = "Comforting Nectar",
		motivating = "Motivating Nectar",
		satisfying = "Satisfying Nectar",
		refreshing = "Refreshing Nectar",
		invigorating = "Invigorating Nectar",
	},
	nFields = {
		Comforting = { "Dandelion Field", "Bamboo Field", "Pine Tree Forest" },
		Motivating = { "Mushroom Field", "Spider Field", "Strawberry Field", "Rose Field", "Stump Field" },
		Satisfying = { "Sunflower Field", "Pineapple Patch", "Pumpkin Patch" },
		Refreshing = { "Blue Flower Field", "Strawberry Field", "Coconut Field" },
		Invigorating = { "Clover Field", "Cactus Field", "Mountain Top Field", "Pepper Patch" },
	},
	boss = {
		["King Beetle"] = true,
		["Tunnel Bear"] = true,
		["Coconut Crab"] = true,
		["Stump Snail"] = true,
		["Mondo Chick"] = true,
		["Stick Bug"] = true,
		["Commando Chick"] = true,
	},
	vic = {
		["Vicious Bee"] = true,
		["Gifted Vicious Bee"] = true,
	},
	tokenIcons = {
		["1442863423"] = "Blue Boost",
		["1442859163"] = "Red Boost",
		["1629649299"] = "Focus",
		["65867881"] = "Haste",
		["253828517"] = "Melody",
		["1472256444"] = "Baby Love",
		["1629547638"] = "Token Link",
		["8083436978"] = "Inflate Balloons",
		["8083943936"] = "Surprise Party",
		["4528414666"] = "Summon Frog",
		["4889322534"] = "Fuzz Bombs",
		["4889470194"] = "Pollen Haze",
		["2000457501"] = "Inspire",
		["2499514197"] = "Honey Mark",
		["2499540966"] = "Pollen Mark",
		["6077288982"] = "Festive Mark",
		["1104415222"] = "Scratch",
		["4528379338"] = "Mark Surge",
	},
	rangeBuffs = {
		"blessing",
		"bloat",
		"tideblessing",
		"clock",
		"mondo",
		"comforting",
		"motivating",
		"satisfying",
		"refreshing",
		"invigorating",
	},
	zones = {},
}

return G
