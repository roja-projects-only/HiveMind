-- HiveMind — Read-Only BSS Sync & StatMonitor Recorder (auto-built from src/)
-- Loader: loadstring(game:HttpGet("https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/main.lua"))()
-- 100% READ-ONLY · Universal Lua 5.1 / Delta / Roblox · Shared state in _G.BlueHiveSync

if _G.BlueHiveSync and type(_G.BlueHiveSync.Cleanup) == "function" then
	pcall(_G.BlueHiveSync.Cleanup)
end
if _G.__BssHiveSyncCleanup then
	pcall(_G.__BssHiveSyncCleanup)
	_G.__BssHiveSyncCleanup = nil
end

_G.BlueHiveSync = { _mods = {}, _cache = {} }
function _G.BlueHiveSync.Require(name)
	local G = _G.BlueHiveSync
	if G._cache[name] ~= nil then
		return G._cache[name]
	end
	local fn = G._mods[name]
	if type(fn) ~= "function" then
		error("[HiveMind] Missing module: " .. tostring(name))
	end
	local res = fn()
	if res == nil then
		res = true
	end
	G._cache[name] = res
	return res
end

-- >>> module: core/state.lua
_G.BlueHiveSync._mods["core/state"] = function()
	-- core/state.lua — Shared _G.BlueHiveSync state, services, executor shims, and BSS constants.
	local G = _G.BlueHiveSync

	local Players = game:GetService("Players")
	local RS = game:GetService("ReplicatedStorage")
	local Http = game:GetService("HttpService")
	local TS = game:GetService("TweenService")
	local UIS = game:GetService("UserInputService")
	local TextService = game:GetService("TextService")
	local CoreGui = game:GetService("CoreGui")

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
		TextService = TextService,
		CoreGui = CoreGui,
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
		DEFAULT_URL = "",
		CFG_FILE = "bss_sync_config.json",
		BUF_FILE = "bss_telemetry_buf_" .. UID .. ".json",
		SYNC_SEC = 3600,
		SNAP_SEC = 14400,
		BUFF_SEC = 6,
		HONEY_SEC = 60,
	}

	G.State = {
		alive = true,
		conns = {},
		sending = false,
		testing = false,
		nextAt = os.time() + G.Const.SYNC_SEC,
		lastSent = "Never",
		lastSnapAt = 0,
		lastSnapSig = "",
		failStreak = 0,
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
		zones = {},
	}

	return G
end

-- >>> module: core/json.lua
_G.BlueHiveSync._mods["core/json"] = function()
	-- core/json.lua — Formatting helpers & Roblox-safe JSON encoder/decoder on _G.BlueHiveSync.Util.
	local G = _G.BlueHiveSync
	local Http = G.Services.Http

	local U = {}

	function U.num(v)
		if type(v) ~= "number" then
			return tostring(v)
		end
		if v ~= v then
			return "NaN"
		end
		if v == math.huge then
			return "inf"
		end
		if v == -math.huge then
			return "-inf"
		end
		if v == math.floor(v) and math.abs(v) < 1e16 then
			return string.format("%d", v)
		end
		return string.format("%.10g", v)
	end

	function U.short(n)
		n = tonumber(n) or 0
		local a = math.abs(n)
		if a >= 1e15 then
			return string.format("%.2fQa", n / 1e15)
		end
		if a >= 1e12 then
			return string.format("%.2fT", n / 1e12)
		end
		if a >= 1e9 then
			return string.format("%.2fB", n / 1e9)
		end
		if a >= 1e6 then
			return string.format("%.2fM", n / 1e6)
		end
		if a >= 1e3 then
			return string.format("%.1fK", n / 1e3)
		end
		return string.format("%d", math.floor(n + 0.5))
	end

	function U.cd(sec)
		sec = math.max(0, math.floor(sec or 0))
		local h = math.floor(sec / 3600)
		local m = math.floor((sec % 3600) / 60)
		local s = sec % 60
		return string.format("%02d:%02d:%02d", h, m, s)
	end

	function U.trim(s)
		return tostring(s or ""):match("^%s*(.-)%s*$") or ""
	end

	function U.r2(v)
		return math.floor((tonumber(v) or 0) * 100 + 0.5) / 100
	end

	function U.mask(s)
		s = U.trim(s)
		if s == "" then
			return ""
		end
		if #s <= 8 then
			return string.rep("*", #s)
		end
		return "..." .. string.sub(s, -8)
	end

	function U.exec()
		if type(identifyexecutor) == "function" then
			local ok, n = pcall(identifyexecutor)
			if ok and n then
				return tostring(n)
			end
		end
		return "Roblox"
	end

	function U.srvNow()
		local ok, n = pcall(function()
			return workspace:GetServerTimeNow()
		end)
		if ok and type(n) == "number" then
			return n
		end
		return os.time()
	end

	function U.esc(s)
		return (s:gsub('[%z\1-\31\\"]', function(c)
			if c == '"' then
				return '\\"'
			elseif c == "\\" then
				return "\\\\"
			elseif c == "\n" then
				return "\\n"
			elseif c == "\r" then
				return "\\r"
			elseif c == "\t" then
				return "\\t"
			end
			return string.format("\\u%04x", string.byte(c))
		end))
	end

	local ARR_MT = {}

	function U.arr(t)
		local out = {}
		if type(t) == "table" then
			for i = 1, #t do
				out[i] = t[i]
			end
		end
		return setmetatable(out, ARR_MT)
	end

	function U.isArr(t)
		if getmetatable(t) == ARR_MT then
			return true
		end
		local n = 0
		local m = 0
		for k in pairs(t) do
			if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
				return false
			end
			if k > m then
				m = k
			end
			n = n + 1
		end
		if n == 0 or n ~= m then
			return false
		end
		for i = 1, m do
			if t[i] == nil then
				return false
			end
		end
		return true
	end

	function U.enc(v, dp, seen)
		dp = dp or 0
		seen = seen or {}
		if v == nil then
			return "null"
		end
		local t = typeof(v)
		if t == "boolean" then
			return tostring(v)
		end
		if t == "number" then
			if v ~= v or v == math.huge or v == -math.huge then
				return '"' .. tostring(v) .. '"'
			end
			return U.num(v)
		end
		if t == "string" then
			return '"' .. U.esc(v) .. '"'
		end
		if t == "Instance" then
			return '"' .. U.esc(v:GetFullName()) .. '"'
		end
		if t ~= "table" then
			return '"' .. U.esc(tostring(v)) .. '"'
		end
		if seen[v] then
			return '"<cycle>"'
		end
		if dp > 14 then
			return '"<max depth>"'
		end
		seen[v] = true
		local out
		if U.isArr(v) then
			local p = {}
			for i = 1, #v do
				p[i] = U.enc(v[i], dp + 1, seen)
			end
			out = "[" .. table.concat(p, ",") .. "]"
		else
			local ks = {}
			local p = {}
			for k in pairs(v) do
				ks[#ks + 1] = k
			end
			table.sort(ks, function(a, b)
				return tostring(a) < tostring(b)
			end)
			for i = 1, #ks do
				local k = ks[i]
				p[i] = '"' .. U.esc(tostring(k)) .. '":' .. U.enc(v[k], dp + 1, seen)
			end
			out = "{" .. table.concat(p, ",") .. "}"
		end
		seen[v] = nil
		return out
	end

	function U.dec(b)
		if type(b) ~= "string" or b == "" then
			return nil
		end
		local ok, d = pcall(function()
			return Http:JSONDecode(b)
		end)
		if ok and type(d) == "table" then
			return d
		end
		return nil
	end

	function U.readJson(p)
		if type(readfile) ~= "function" or type(isfile) ~= "function" then
			return nil
		end
		local okE, ex = pcall(isfile, p)
		if not (okE and ex) then
			return nil
		end
		local okR, raw = pcall(readfile, p)
		if okR and type(raw) == "string" then
			return U.dec(raw)
		end
		return nil
	end

	function U.writeJson(p, data)
		if type(writefile) ~= "function" then
			return false
		end
		local ok = pcall(writefile, p, U.enc(data))
		return ok
	end

	G.Util = U
	return U
end

-- >>> module: core/config.lua
_G.BlueHiveSync._mods["core/config"] = function()
	-- core/config.lua — Persistent per-account config stored in bss_sync_config.json.
	local G = _G.BlueHiveSync
	local U = G.Util
	local UID = G.Account.UID
	local CFG_FILE = G.Const.CFG_FILE

	local cfg = {
		url = G.Const.DEFAULT_URL,
		keys = {},
		webhooks = {},
		autoEnabled = true,
		recordGraphs = true,
		sendDiscord = true,
		showMobileToggle = G.Env.isTouch,
	}

	local saved = U.readJson(CFG_FILE)
	if saved then
		if type(saved.url) == "string" and U.trim(saved.url) ~= "" then
			cfg.url = U.trim(saved.url)
		end
		if type(saved.keys) == "table" then
			cfg.keys = saved.keys
		end
		if type(saved.webhooks) == "table" then
			cfg.webhooks = saved.webhooks
		end
		local boolKeys = { "autoEnabled", "recordGraphs", "sendDiscord", "showMobileToggle" }
		for i = 1, #boolKeys do
			local k = boolKeys[i]
			if type(saved[k]) == "boolean" then
				cfg[k] = saved[k]
			end
		end
	end

	G.Config = cfg

	function G.SaveConfig()
		return U.writeJson(CFG_FILE, {
			url = U.trim(cfg.url),
			keys = cfg.keys,
			webhooks = cfg.webhooks,
			autoEnabled = cfg.autoEnabled == true,
			recordGraphs = cfg.recordGraphs == true,
			sendDiscord = cfg.sendDiscord == true,
			showMobileToggle = cfg.showMobileToggle == true,
		})
	end

	function G.GetKey()
		return U.trim((cfg.keys and cfg.keys[UID]) or "")
	end

	function G.GetWebhook()
		return U.trim((cfg.webhooks and cfg.webhooks[UID]) or "")
	end

	return cfg
end

-- >>> module: readers/stats.lua
_G.BlueHiveSync._mods["readers/stats"] = function()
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
end

-- >>> module: readers/world.lua
_G.BlueHiveSync._mods["readers/world"] = function()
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
end

-- >>> module: readers/buffs.lua
_G.BlueHiveSync._mods["readers/buffs"] = function()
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
			return out
		end

		local ok1, g1 = pcall(Env.getUpval, bt.GetBuffTile, 1)
		local ok2, g2 = pcall(Env.getUpval, bt.GetBuffTile, 2)
		local t1 = (ok1 and type(g1) == "table" and g1.TilesByTag) or nil
		local t2 = (ok2 and type(g2) == "table" and g2.TilesByTag) or nil
		if not t1 and not t2 then
			return out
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

		return out
	end

	G.Readers = G.Readers or {}
	G.Readers.Buffs = B
	return B
end

-- >>> module: readers/telemetry.lua
_G.BlueHiveSync._mods["readers/telemetry"] = function()
	-- readers/telemetry.lua — Hourly rolling StatMonitor buffer + crash/rejoin backup.
	local G = _G.BlueHiveSync
	local U = G.Util
	local Env = G.Env
	local Const = G.Const
	local LP = G.Account.LP
	local BADGE = G.Account.BADGE
	local Stats = G.Readers.Stats
	local World = G.Readers.World
	local Buffs = G.Readers.Buffs

	local T = {}

	function T.newBuf(o12, ss, sl)
		local now = os.time()
		local st = Stats.readCache()
		local ch = (st and tonumber(st.Honey)) or 0
		local cl = (st and st.Totals and tonumber(st.Totals.Honey)) or ch
		return {
			windowStart = now,
			lastBuffTick = -1,
			lastHoneyMin = -1,
			last12hIdx = -1,
			sessionStart = ss or now,
			sessionStartLifetimeHoney = sl or cl,
			startCounters = Stats.totals(st),
			honeyPerMin = { { m = 0, h = ch, lh = cl } },
			honey12h = o12 or { { t = 0, h = ch } },
			backpack = {},
			statusChanges = {},
			fields = {},
			buffs = {},
			lastBuffVals = {},
			disconnects = 0,
		}
	end

	local restored = U.readJson(Const.BUF_FILE)
	if restored and type(restored.windowStart) == "number" and (os.time() - restored.windowStart <= 4500) then
		local listKeys = { "lastBuffVals", "buffs", "backpack", "statusChanges", "fields", "honeyPerMin", "honey12h", "startCounters" }
		for i = 1, #listKeys do
			local k = listKeys[i]
			restored[k] = restored[k] or {}
		end
		G.Buffer = restored
	else
		G.Buffer = T.newBuf()
	end

	function T.saveBuf()
		if G.Buffer then
			U.writeJson(Const.BUF_FILE, G.Buffer)
		end
	end

	function T.resetBuf(keep)
		local o12, ss, sl, pe, pa
		local old = G.Buffer
		if keep and old then
			o12 = {}
			for i = 1, #old.honey12h do
				local pt = old.honey12h[i]
				local nt = (tonumber(pt.t) or 0) - 15
				if nt >= 0 then
					o12[#o12 + 1] = { t = nt, h = pt.h }
				end
			end
			ss = old.sessionStart
			sl = old.sessionStartLifetimeHoney
			local st = Stats.readCache()
			local cl = (st and st.Totals and tonumber(st.Totals.Honey)) or 0
			if #old.honeyPerMin >= 2 then
				local f = old.honeyPerMin[1]
				pe = math.max(0, cl - (tonumber(f.lh) or tonumber(f.h) or 0))
			end
			pa = math.floor(math.max(0, cl - sl) / math.max(60, os.time() - ss) * 3600)
		end
		G.Buffer = T.newBuf(o12, ss, sl)
		G.Buffer.prevHoneyEarned = pe
		G.Buffer.prevHourlyAvg = pa
		T.saveBuf()
	end

	function T.sampleBuff()
		local buf = G.Buffer
		if not G.Config.recordGraphs or not buf then
			return
		end
		local el = math.max(0, os.time() - buf.windowStart)
		local sec = math.min(3600, el)
		local tick = Env.clamp(math.floor(el / Const.BUFF_SEC), 0, 600)

		local st, f = World.state()
		G.Live.state = st
		if f then
			G.Live.field = f
		elseif st == 2 then
			G.Live.field = "At Hive"
		else
			G.Live.field = "Other"
		end

		if buf.lastStatus ~= st then
			buf.lastStatus = st
			buf.statusChanges[#buf.statusChanges + 1] = { sec, st }
		end
		if f and buf.lastField ~= f then
			buf.lastField = f
			buf.fields[#buf.fields + 1] = { sec, f }
		end

		local bp = Stats.bagPct()
		if bp ~= nil then
			G.Live.bag = bp
			if buf.lastBag == nil or math.abs(bp - buf.lastBag) >= 1 or tick % 5 == 0 then
				buf.lastBag = bp
				buf.backpack[#buf.backpack + 1] = { sec, bp }
			end
		end

		if tick ~= buf.lastBuffTick then
			buf.lastBuffTick = tick
			local snap = Buffs.read()
			for k, v in pairs(snap) do
				if buf.lastBuffVals[k] ~= v then
					buf.lastBuffVals[k] = v
					buf.buffs[k] = buf.buffs[k] or {}
					buf.buffs[k][#buf.buffs[k] + 1] = { tick, v }
				end
			end
			G.Live.blessing = snap.blessing or 0
			G.Live.bloat = snap.bloat or 0
			G.Live.tide = snap.tideblessing or 0
			G.Live.n = {
				com = snap.comforting or 0,
				mot = snap.motivating or 0,
				sat = snap.satisfying or 0,
				ref = snap.refreshing or 0,
				inv = snap.invigorating or 0,
			}
		end
	end

	function T.sampleHoney()
		local buf = G.Buffer
		if not G.Config.recordGraphs or not buf then
			return
		end
		local st = Stats.readCache()
		if not st then
			return
		end
		local el = math.max(0, os.time() - buf.windowStart)
		local m = Env.clamp(math.floor(el / 60), 0, 60)
		local ch = tonumber(st.Honey) or 0
		local cl = (st.Totals and tonumber(st.Totals.Honey)) or ch

		if m ~= buf.lastHoneyMin then
			buf.lastHoneyMin = m
			buf.honeyPerMin[#buf.honeyPerMin + 1] = { m = m, h = ch, lh = cl }
			local f = buf.honeyPerMin[1]
			if f and el >= 60 then
				local gain = math.max(0, cl - (tonumber(f.lh) or tonumber(f.h) or 0))
				G.Live.estHph = math.floor(gain / el * 3600)
			end
		end

		local h12 = Env.clamp(math.floor(el / 240), 0, 15) + 165
		if h12 ~= buf.last12hIdx then
			buf.last12hIdx = h12
			buf.honey12h[#buf.honey12h + 1] = { t = h12, h = ch }
			if #buf.honey12h > 185 then
				table.remove(buf.honey12h, 1)
			end
		end

		T.saveBuf()
	end

	local function asArr(list)
		local out = {}
		if type(list) == "table" then
			for i = 1, #list do
				out[i] = list[i]
			end
		end
		return U.arr(out)
	end

	function T.buildTelemetry(isTest)
		local buf = G.Buffer
		if not buf then
			return nil
		end
		local now = os.time()
		local st = Stats.readCache()
		local ch = (st and tonumber(st.Honey)) or 0
		local cl = (st and st.Totals and tonumber(st.Totals.Honey)) or ch
		local cc = Stats.totals(st)
		local sc = buf.startCounters or {}

		local hl = {}
		for i = 1, #buf.honeyPerMin do
			hl[i] = buf.honeyPerMin[i]
		end
		local em = Env.clamp(math.floor(math.max(0, now - buf.windowStart) / 60), 0, 60)
		if #hl == 0 or hl[#hl].m ~= em then
			hl[#hl + 1] = { m = em, h = ch, lh = cl }
		end

		local buffsOut = {}
		if type(buf.buffs) == "table" then
			for k, v in pairs(buf.buffs) do
				if type(v) == "table" and #v > 0 then
					buffsOut[k] = asArr(v)
				end
			end
		end

		return {
			version = "1.0",
			windowStart = buf.windowStart,
			windowEnd = now,
			sessionStart = buf.sessionStart,
			accountLabel = BADGE,
			username = LP.Name,
			executor = U.exec(),
			isTest = isTest == true,
			summary = {
				prevHoneyEarned = buf.prevHoneyEarned,
				prevHourlyAvg = buf.prevHourlyAvg,
				currentHoney = ch,
				sessionTotal = math.max(0, cl - (buf.sessionStartLifetimeHoney or cl)),
				sessionSeconds = math.max(60, now - (buf.sessionStart or now)),
				blessing = G.Live.blessing,
				bloat = G.Live.bloat,
				tide = G.Live.tide,
				clock = buf.lastBuffVals.clock or 0,
				mondo = buf.lastBuffVals.mondo or 0,
				nectars = {
					com = G.Live.n.com,
					mot = G.Live.n.mot,
					sat = G.Live.n.sat,
					ref = G.Live.n.ref,
					inv = G.Live.n.inv,
				},
				isBoosted = false,
			},
			series = {
				honeyPerMin = asArr(hl),
				honey12h = asArr(buf.honey12h),
				backpack = asArr(buf.backpack),
				statusChanges = asArr(buf.statusChanges),
				fields = asArr(buf.fields),
				buffs = buffsOut,
				planters = asArr(World.planters()),
				statDeltas = {
					bossKills = math.max(0, cc.bossKills - (sc.bossKills or 0)),
					vicKills = math.max(0, cc.vicKills - (sc.vicKills or 0)),
					bugKills = math.max(0, cc.bugKills - (sc.bugKills or 0)),
					planters = math.max(0, cc.planters - (sc.planters or 0)),
					questsDone = math.max(0, cc.questsDone - (sc.questsDone or 0)),
					balloonsCreated = math.max(0, cc.balloonsCreated - (sc.balloonsCreated or 0)),
					disconnects = buf.disconnects or 0,
				},
			},
		}
	end

	-- Lightweight structural signature to detect meaningful hive/gear/amulet/beequip changes
	-- between 4-hour full snapshot uploads while keeping hourly StatMonitor telemetry active.
	function T.computeStructuralSig(stats)
		if type(stats) ~= "table" then
			return ""
		end
		local parts = {}
		parts[#parts + 1] = tostring(stats.EquippedCollector or "")
		parts[#parts + 1] = tostring(stats.EquippedSprinkler or "")
		if type(stats.EquippedAccessories) == "table" then
			local accKeys = {}
			for k in pairs(stats.EquippedAccessories) do
				accKeys[#accKeys + 1] = tostring(k)
			end
			table.sort(accKeys)
			for i = 1, #accKeys do
				local k = accKeys[i]
				parts[#parts + 1] = k .. "=" .. tostring(stats.EquippedAccessories[k] or "")
			end
		end
		-- Polar Power
		local pp = ""
		local mods = stats.Modifiers and stats.Modifiers.MaxBeeEnergy and stats.Modifiers.MaxBeeEnergy._ and stats.Modifiers.MaxBeeEnergy._.Mods
		if type(mods) == "table" then
			for i = 1, #mods do
				local m = mods[i]
				if type(m) == "table" and m.Src == "Polar Power" and type(m.Combo) == "number" then
					pp = tostring(math.floor(m.Combo + 0.5))
					break
				end
			end
		end
		parts[#parts + 1] = "pp:" .. pp
		-- Active Hive Combos
		local comboKeys = {}
		if type(stats.HiveCombos) == "table" and type(stats.HiveCombos.Active) == "table" then
			for k, v in pairs(stats.HiveCombos.Active) do
				if v then
					comboKeys[#comboKeys + 1] = tostring(type(v) == "string" and v or k)
				end
			end
			table.sort(comboKeys)
		end
		parts[#parts + 1] = "hc:" .. table.concat(comboKeys, ",")
		-- Beequip Case occupancy count
		local caseCnt = 0
		if type(stats.Beequips) == "table" and type(stats.Beequips.Case) == "table" then
			for _ in pairs(stats.Beequips.Case) do
				caseCnt = caseCnt + 1
			end
		end
		parts[#parts + 1] = "bq:" .. tostring(caseCnt)
		-- Amulets keys + mod count
		local amKeys = {}
		if type(stats.Amulets) == "table" then
			for k, v in pairs(stats.Amulets) do
				local mc = 0
				if type(v) == "table" and type(v.Mods) == "table" then
					mc = #v.Mods
				end
				amKeys[#amKeys + 1] = tostring(k) .. ":" .. tostring(mc)
			end
			table.sort(amKeys)
		end
		parts[#parts + 1] = "am:" .. table.concat(amKeys, ",")
		-- All 50 honeycomb cells
		local hc = stats.Honeycomb
		if type(hc) == "table" then
			for x = 1, 5 do
				local col = hc["x" .. tostring(x)]
				if type(col) == "table" then
					for y = 1, 10 do
						local c = col["y" .. tostring(y)]
						if type(c) == "table" and c.Type then
							local g = "0"
							if type(c.Traits) == "table" then
								for ti = 1, #c.Traits do
									if c.Traits[ti] == "Gifted" then
										g = "1"
										break
									end
								end
							end
							local mt = ""
							if type(c.Mutas) == "table" then
								for mk, mv in pairs(c.Mutas) do
									mt = tostring(mk) .. "=" .. tostring(mv)
									break
								end
							end
							local eqNames = {}
							if type(c.Equips) == "table" then
								for _, ev in pairs(c.Equips) do
									if type(ev) == "table" and ev.T then
										eqNames[#eqNames + 1] = tostring(ev.T)
									end
								end
								table.sort(eqNames)
							end
							parts[#parts + 1] = tostring(x) .. "," .. tostring(y) .. ":" .. tostring(c.Type) .. ":" .. tostring(c.Lvl or 0) .. ":" .. g .. ":" .. mt .. ":" .. table.concat(eqNames, "+")
						end
					end
				end
			end
		end
		return table.concat(parts, "|")
	end

	function T.buildTelemetryOnlyPayload()
		if not (G.Config.recordGraphs and G.Buffer) then
			return nil, "Telemetry recording disabled"
		end
		if (os.time() - G.Buffer.windowStart < 60) and #G.Buffer.backpack < 2 then
			return nil, "Waiting for telemetry samples"
		end
		local env = {
			action = "telemetry",
			accountUserId = LP.UserId,
			username = LP.Name,
			accountLabel = BADGE,
			executor = U.exec(),
			sendDiscord = G.Config.sendDiscord == true,
			hourlyTelemetry = T.buildTelemetry(false),
		}
		local h = G.GetWebhook()
		if h ~= "" then
			env.discordWebhook = h
		end
		return U.enc(env), nil
	end

	function T.buildPayload(withTele)
		local s = Stats.getStats(20)
		if not s then
			return nil, "ClientStatCache unavailable"
		end
		local sig = T.computeStructuralSig(s)
		local env = {
			snapshot = {
				exporterVersion = "2.4",
				timestamp = os.time(),
				user = {
					Name = LP.Name,
					DisplayName = LP.DisplayName,
					UserId = LP.UserId,
				},
				stats = s,
			},
			sendDiscord = G.Config.sendDiscord == true,
		}
		local h = G.GetWebhook()
		if h ~= "" then
			env.discordWebhook = h
		end
		if withTele and G.Config.recordGraphs and G.Buffer then
			if (os.time() - G.Buffer.windowStart >= 60) or #G.Buffer.backpack >= 2 then
				env.hourlyTelemetry = T.buildTelemetry(false)
			end
		end
		return U.enc(env), nil, sig
	end

	G.Telemetry = T
	return T
end

-- >>> module: network/sync.lua
_G.BlueHiveSync._mods["network/sync"] = function()
	-- network/sync.lua — POST /api/ingest, Send Test Graph, and Save Local .json.
	local G = _G.BlueHiveSync
	local U = G.Util
	local Env = G.Env
	local ST = G.State
	local cfg = G.Config
	local LP = G.Account.LP
	local BADGE = G.Account.BADGE
	local T = G.Telemetry

	local N = {}

	local function syncInputs()
		local UI = G.UI
		if UI.urlIn then
			cfg.url = U.trim(UI.urlIn.Get())
		end
		if UI.keyIn then
			cfg.keys[G.Account.UID] = U.trim(UI.keyIn.Get())
		end
		if UI.hookIn then
			cfg.webhooks[G.Account.UID] = U.trim(UI.hookIn.Get())
		end
		G.SaveConfig()
	end

	function N.setStatus(msg, col, toastKind)
		if G.UI.stat then
			G.UI.stat.Set(msg, col or G.Theme.C.Txt)
		end
		if toastKind and G.Notify then
			G.Notify("Blue Hive Sync", msg, toastKind)
		end
	end

	function N.doSync(reason)
		if ST.sending or not ST.alive then
			return
		end
		syncInputs()

		local C = G.Theme.C
		local UI = G.UI
		local url = U.trim(cfg.url)
		local key = G.GetKey()
		if url == "" or key == "" then
			N.setStatus("Set URL & X-BSS-Key in Setup", C.Gold, "warn")
			if UI.setTab then
				UI.setTab.Select()
			end
			return
		end
		if not Env.httpReq then
			N.setStatus("Executor lacks request() API", C.Red, "err")
			return
		end

		ST.sending = true
		if UI.sendBtn then
			UI.sendBtn.SetText("Sending...")
		end
		if reason == "auto" then
			N.setStatus("Auto-syncing snapshot + graph...", C.Sky)
		else
			N.setStatus("Reading live hive...", C.Sky)
		end

		-- Change-aware sync: upload full ~160 KB snapshot on manual trigger, first boot, every
		-- SNAP_SEC (4h), or when hive/gear/polar/beequips structure changes. Otherwise send a
		-- lightweight hourly StatMonitor telemetry-only POST (~15-25 KB).
		local nowSec = os.time()
		local needFull = (reason ~= "auto") or (ST.lastSnapAt == 0) or ((nowSec - ST.lastSnapAt) >= (G.Const.SNAP_SEC or 14400))
		local sig = ""
		if not needFull then
			local cached = G.Readers.Stats.readCache()
			if cached then
				sig = T.computeStructuralSig(cached)
				if sig ~= ST.lastSnapSig then
					needFull = true
				end
			else
				needFull = true
			end
		end

		local body, err
		local isTeleOnly = false
		if needFull then
			body, err, sig = T.buildPayload(true)
		else
			body, err = T.buildTelemetryOnlyPayload()
			if body then
				isTeleOnly = true
			else
				-- Fallback cleanly if telemetry buffer is too small (e.g. just reset)
				body, err, sig = T.buildPayload(false)
				needFull = true
			end
		end
		if not body then
			ST.sending = false
			if UI.sendBtn then
				UI.sendBtn.SetText("Send Now")
			end
			N.setStatus("Read failed: " .. tostring(err), C.Red, "err")
			return
		end

		local ok = false
		local msg = "Network error"
		local col = C.Red
		local kind = "err"
		local waits = { 0, 5, 15 }

		for i = 1, #waits do
			if not ST.alive then
				break
			end
			local w = waits[i]
			if w > 0 then
				local jitter = math.random(0, 3)
				local delaySec = w + jitter
				N.setStatus("Retry " .. i .. "/3 in " .. delaySec .. "s...", C.Gold)
				Env.tWait(delaySec)
			end

			local okC, res = pcall(Env.httpReq, {
				Url = url,
				Method = "POST",
				Headers = {
					["Content-Type"] = "application/json",
					["X-BSS-Key"] = key,
				},
				Body = body,
			})

			if not okC or type(res) ~= "table" then
				msg = "Network/request failed"
			else
				local code = tonumber(res.StatusCode or res.statusCode or res.Status or 0) or 0
				local p = U.dec(res.Body or res.body or "")
				if code == 200 or code == 208 then
					ok = true
					local gid = p and p.graphLogId
					local dok = p and p.discordSent
					local dcSuffix = dok and " -> DC" or ""
					if isTeleOnly then
						msg = (code == 208 and "Graph up to date" or ("Graph #" .. tostring(gid or "?") .. " saved")) .. dcSuffix
						col = code == 208 and C.Sky or C.Grn
						kind = code == 208 and "info" or "ok"
					elseif code == 208 then
						if gid then
							msg = "Up to date · G#" .. tostring(gid) .. dcSuffix
						else
							msg = "Up to date (208)"
						end
						col = C.Sky
						kind = "info"
					else
						local ch = (p and tonumber(p.changes)) or 0
						local gSuffix = gid and (" · G#" .. tostring(gid)) or ""
						msg = string.format("Synced · %d chg%s%s", ch, gSuffix, dcSuffix)
						col = C.Grn
						kind = "ok"
					end
					if UI.hStat then
						if p and p.discordError then
							UI.hStat.Set("Discord err: " .. tostring(p.discordError):sub(1, 56), C.Red)
						elseif dok then
							UI.hStat.Set("Last graph posted to Discord!", C.Grn)
						end
					end
					break
				elseif code == 401 then
					msg = "Bad X-BSS-Key (401)"
					break
				elseif code == 403 then
					msg = "Wrong key for account (403)"
					break
				elseif code == 413 or code == 422 then
					msg = tostring((p and p.error) or ("HTTP " .. code)):sub(1, 44)
					break
				elseif code >= 500 then
					msg = "Server error (" .. code .. ")"
				else
					msg = "HTTP " .. code
					break
				end
			end
		end

		if ok then
			ST.lastSent = os.date("%H:%M")
			ST.failStreak = 0
			if needFull and not isTeleOnly then
				ST.lastSnapAt = os.time()
				if sig ~= "" then
					ST.lastSnapSig = sig
				end
			end
			ST.nextAt = os.time() + G.Const.SYNC_SEC
			if G.Buffer and (reason == "auto" or (os.time() - G.Buffer.windowStart >= 3300)) then
				T.resetBuf(true)
			end
		elseif reason == "auto" then
			ST.failStreak = (ST.failStreak or 0) + 1
			local backoff = 900 * (2 ^ math.min(ST.failStreak - 1, 2))
			if backoff > 3600 then
				backoff = 3600
			end
			ST.nextAt = os.time() + backoff
		end

		ST.sending = false
		if UI.sendBtn then
			UI.sendBtn.SetText("Send Now")
		end
		local showToast = (reason == "manual" or not ok)
		N.setStatus(msg, col, showToast and kind or nil)
		if G.UI.UpdateLabels then
			G.UI.UpdateLabels()
		end
	end

	function N.doTest()
		if ST.testing or not ST.alive then
			return
		end
		syncInputs()

		local C = G.Theme.C
		local UI = G.UI
		local url = U.trim(cfg.url)
		local key = G.GetKey()
		if url == "" or key == "" then
			if UI.hStat then
				UI.hStat.Set("Set URL & Key in Setup first.", C.Gold)
			end
			if G.Notify then
				G.Notify("Setup Required", "Enter URL & X-BSS-Key in Setup.", "warn")
			end
			if UI.setTab then
				UI.setTab.Select()
			end
			return
		end
		if not Env.httpReq then
			if UI.hStat then
				UI.hStat.Set("Executor lacks request() API.", C.Red)
			end
			return
		end

		ST.testing = true
		if UI.testBtn then
			UI.testBtn.SetText("Rendering & Sending...")
		end
		if UI.hStat then
			UI.hStat.Set("Rendering StatMonitor PNG...", C.Sky)
		end

		local pl = {
			action = "test_graph",
			accountUserId = LP.UserId,
			username = LP.Name,
			accountLabel = BADGE,
			executor = U.exec(),
		}
		local h = G.GetWebhook()
		if h ~= "" then
			pl.discordWebhook = h
		end
		if G.Buffer and (os.time() - G.Buffer.windowStart >= 120) then
			pl.hourlyTelemetry = T.buildTelemetry(true)
		end

		local okC, res = pcall(Env.httpReq, {
			Url = url,
			Method = "POST",
			Headers = {
				["Content-Type"] = "application/json",
				["X-BSS-Key"] = key,
			},
			Body = U.enc(pl),
		})

		ST.testing = false
		if UI.testBtn then
			UI.testBtn.SetText("Send Test Graph")
		end

		if not okC or type(res) ~= "table" then
			if UI.hStat then
				UI.hStat.Set("Request failed.", C.Red)
			end
			if G.Notify then
				G.Notify("Test Graph Failed", "Network error.", "err")
			end
			return
		end

		local code = tonumber(res.StatusCode or res.statusCode or res.Status or 0) or 0
		local p = U.dec(res.Body or res.body or "")
		if code == 200 and p and p.discordSent then
			local mode = p.usedSample and "sample" or "live"
			local sizeStr = ""
			if p.imageBytes then
				sizeStr = string.format(" (%d KB)", math.floor(p.imageBytes / 1024))
			end
			local label = mode .. sizeStr
			if UI.hStat then
				UI.hStat.Set("Sent " .. label .. " to Discord!", C.Grn)
			end
			if G.Notify then
				G.Notify("Test Graph Sent", "Check Discord for the " .. label .. " PNG.", "ok")
			end
		else
			local e = tostring((p and p.error) or ("HTTP " .. code))
			if UI.hStat then
				UI.hStat.Set("Failed: " .. e:sub(1, 58), C.Red)
			end
			if G.Notify then
				G.Notify("Test Graph Failed", e, "err")
			end
		end
	end

	function N.doLocal()
		local C = G.Theme.C
		if type(writefile) ~= "function" then
			N.setStatus("Executor lacks writefile()", C.Red, "err")
			return
		end
		local b, err = T.buildPayload(true)
		if not b then
			N.setStatus("Save failed: " .. tostring(err), C.Red, "err")
			return
		end
		local name = "atlas_snapshot_" .. os.date("%Y%m%d-%H%M%S") .. ".json"
		local ok = pcall(writefile, name, b)
		if ok then
			N.setStatus("Saved " .. name, C.Grn, "ok")
		else
			N.setStatus("writefile failed", C.Red, "err")
		end
	end

	G.Network = N
	return N
end

-- >>> module: ui/theme.lua
_G.BlueHiveSync._mods["ui/theme"] = function()
	-- ui/theme.lua — Elerium palette, verified Lucide icons, and safe Mouse+Touch UI helpers.
	local G = _G.BlueHiveSync
	local UIS = G.Services.UIS
	local ST = G.State

	local Theme = {
		C = {
			Acc = Color3.fromRGB(41, 74, 122),
			Bg = Color3.fromRGB(21, 22, 23),
			Tab = Color3.fromRGB(30, 30, 30),
			Fld = Color3.fromRGB(42, 42, 42),
			Obj = Color3.fromRGB(52, 53, 56),
			ObjL = Color3.fromRGB(65, 67, 71),
			Txt = Color3.fromRGB(237, 237, 237),
			Mut = Color3.fromRGB(185, 190, 198),
			Gold = Color3.fromRGB(245, 185, 66),
			Grn = Color3.fromRGB(62, 201, 143),
			Red = Color3.fromRGB(240, 104, 112),
			Sky = Color3.fromRGB(86, 178, 255),
		},
		ICO = {
			Ind = "https://www.roblox.com/Thumbs/Asset.ashx?width=420&height=420&assetId=4731371541",
			Sync = "rbxassetid://10723415903",
			Hook = "rbxassetid://10723426722",
			Set = "rbxassetid://10734950309",
			Rip = "rbxassetid://266543268",
			MBase = "rbxasset://textures/ui/TopBar/iconBase.png",
		},
		TW = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	}

	function Theme.mk(cls, props, parent)
		local o = Instance.new(cls)
		if props then
			for k, v in pairs(props) do
				o[k] = v
			end
		end
		if parent then
			o.Parent = parent
		end
		return o
	end

	function Theme.cr(p, r)
		return Theme.mk("UICorner", { CornerRadius = UDim.new(0, r) }, p)
	end

	function Theme.pd(p, t, b, l, r)
		return Theme.mk("UIPadding", {
			PaddingTop = UDim.new(0, t or 0),
			PaddingBottom = UDim.new(0, b or 0),
			PaddingLeft = UDim.new(0, l or 0),
			PaddingRight = UDim.new(0, r or 0),
		}, p)
	end

	function Theme.ls(p, gap, dir)
		return Theme.mk("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, gap or 4),
			FillDirection = dir or Enum.FillDirection.Vertical,
		}, p)
	end

	function Theme.txt(par, t, sz, col, font, props)
		local p = {
			BackgroundTransparency = 1,
			Font = font or Enum.Font.GothamMedium,
			Text = t,
			TextColor3 = col or Theme.C.Txt,
			TextSize = sz or 12,
			TextXAlignment = Enum.TextXAlignment.Left,
		}
		if props then
			for k, v in pairs(props) do
				p[k] = v
			end
		end
		return Theme.mk("TextLabel", p, par)
	end

	function Theme.drag(handle, target, onTap)
		local on = false
		local dIn = nil
		local sPos = nil
		local fPos = nil
		local moved = false

		handle.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				on = true
				moved = false
				dIn = i
				sPos = i.Position
				fPos = target.Position
				i.Changed:Connect(function()
					if i.UserInputState == Enum.UserInputState.End then
						if on and not moved and onTap then
							onTap()
						end
						on = false
					end
				end)
			end
		end)

		local conn = UIS.InputChanged:Connect(function(i)
			if on and (i.UserInputType == Enum.UserInputType.MouseMovement or i == dIn) then
				local d = i.Position - sPos
				if d.Magnitude > 5 then
					moved = true
				end
				if moved then
					target.Position = UDim2.new(
						fPos.X.Scale,
						fPos.X.Offset + d.X,
						fPos.Y.Scale,
						fPos.Y.Offset + d.Y
					)
				end
			end
		end)
		ST.conns[#ST.conns + 1] = conn
	end

	G.Theme = Theme
	return Theme
end

-- >>> module: ui/notify.lua
_G.BlueHiveSync._mods["ui/notify"] = function()
	-- ui/notify.lua — Bottom-right Elerium toast notification stack with countdown bar.
	local G = _G.BlueHiveSync
	local TS = G.Services.TS
	local Env = G.Env
	local ST = G.State
	local Th = G.Theme
	local C = Th.C

	local N = {}

	function N.attach(screen)
		local box = Th.mk("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			BackgroundTransparency = 1,
			Position = UDim2.new(1, -12, 1, -12),
			Size = UDim2.fromOffset(265, 220),
		}, screen)
		local lay = Th.ls(box, 6)
		lay.VerticalAlignment = Enum.VerticalAlignment.Bottom

		local function notify(title, desc, kind)
			if not ST.alive then
				return
			end
			local palette = { ok = C.Grn, warn = C.Gold, err = C.Red, info = C.Sky }
			local ac = palette[kind] or C.Acc

			local card = Th.mk("Frame", {
				Active = true,
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = C.Bg,
				BackgroundTransparency = 0.04,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 0),
			}, box)
			Th.cr(card, 8)
			Th.pd(card, 10, 10, 12, 12)
			Th.ls(card, 4)
			Th.mk("UIStroke", { Color = ac, Thickness = 1, Transparency = 0.45 }, card)

			local hdr = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16) }, card)
			Th.txt(hdr, tostring(title or "Blue Hive Sync"), 12, Color3.new(1, 1, 1), Enum.Font.GothamBold, {
				Size = UDim2.new(1, -20, 1, 0),
			})
			local cls = Th.mk("TextButton", {
				BackgroundTransparency = 1,
				Font = Enum.Font.GothamBold,
				Text = "x",
				TextColor3 = C.Mut,
				TextSize = 13,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(16, 16),
			}, hdr)

			Th.txt(card, tostring(desc or ""), 11, C.Mut, Enum.Font.Gotham, {
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				Size = UDim2.new(1, 0, 0, 0),
			})

			local bg = Th.mk("Frame", { BackgroundColor3 = C.Obj, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3) }, card)
			Th.cr(bg, 2)
			local fl = Th.mk("Frame", { BackgroundColor3 = ac, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, bg)
			Th.cr(fl, 2)

			local gone = false
			local function bye()
				if gone then
					return
				end
				gone = true
				pcall(function()
					card:Destroy()
				end)
			end
			cls.Activated:Connect(bye)
			TS:Create(fl, TweenInfo.new(3.8, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
			Env.tDelay(3.9, bye)
		end

		G.Notify = notify
		return notify
	end

	return N
end

-- >>> module: ui/window.lua
_G.BlueHiveSync._mods["ui/window"] = function()
	-- ui/window.lua — Elerium window frame, Lucide rail, mobile toggle, folders & controls.
	local G = _G.BlueHiveSync
	local TS = G.Services.TS
	local UIS = G.Services.UIS
	local TextService = G.Services.TextService
	local LP = G.Account.LP
	local BADGE = G.Account.BADGE
	local U = G.Util
	local Env = G.Env
	local ST = G.State
	local Th = G.Theme
	local C = Th.C
	local ICO = Th.ICO
	local NotifyMod = G.Require("ui/notify")

	local Win = {}

	local function resolveGuiParent()
		if type(gethui) == "function" then
			local ok, h = pcall(gethui)
			if ok and h then
				return h
			end
		end
		local okCore, core = pcall(function()
			return G.Services.CoreGui
		end)
		if okCore and core then
			return core
		end
		return LP:WaitForChild("PlayerGui")
	end

	function Win.create()
		local gPar = resolveGuiParent()
		local scr = Th.mk("ScreenGui", {
			Name = "BlueHiveSyncElerium",
			DisplayOrder = 10,
			ResetOnSpawn = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		}, gPar)
		pcall(function()
			scr.ScreenInsets = Enum.ScreenInsets.None
		end)

		local vp = scr.AbsoluteSize
		if vp.X < 100 then
			vp = Vector2.new(1280, 720)
		end
		local isDesk = vp.X >= 800 and vp.Y >= 480 and not Env.isTouch
		local W = isDesk and 560 or math.min(430, math.max(320, vp.X - 24))
		local H = isDesk and 330 or math.min(285, math.max(240, vp.Y - 60))

		local main = Th.mk("Frame", {
			Active = true,
			BackgroundColor3 = C.Bg,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Size = UDim2.fromOffset(W, H),
			Position = UDim2.fromOffset(math.max(8, (vp.X - W) / 2), math.max(12, (vp.Y - H) / 2)),
		}, scr)
		Th.cr(main, 6)
		Th.mk("UIStroke", { Color = Color3.fromRGB(58, 62, 70), Thickness = 1, Transparency = 0.25 }, main)

		-- Title bar
		local tBar = Th.mk("Frame", { Active = true, BackgroundColor3 = C.Acc, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 26) }, main)
		Th.cr(tBar, 6)
		local tFix = Th.mk("Frame", { BackgroundColor3 = C.Acc, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -6), Size = UDim2.new(1, 0, 0, 6) }, tBar)
		Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Hook, ImageColor3 = C.Gold, Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(16, 16) }, tBar)
		Th.txt(tBar, "HiveMind  ·  " .. LP.Name, 13, Color3.new(1, 1, 1), Enum.Font.GothamBold, {
			Position = UDim2.fromOffset(29, 0),
			Size = UDim2.new(1, -92, 1, 0),
		})

		local pillText = "BSS Sync"
		local pw = Env.clamp(TextService:GetTextSize(pillText, 10, Enum.Font.GothamBold, Vector2.new(140, 20)).X + 12, 48, 100)
		Th.cr(Th.txt(tBar, pillText, 10, Color3.fromRGB(16, 20, 28), Enum.Font.GothamBold, {
			BackgroundTransparency = 0.2,
			BackgroundColor3 = C.Sky,
			BorderSizePixel = 0,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -30, 0.5, 0),
			Size = UDim2.fromOffset(pw, 16),
		}), 4)

		local colBtn = Th.mk("ImageButton", {
			BackgroundTransparency = 1,
			Image = ICO.Ind,
			Rotation = 90,
			Position = UDim2.new(1, -24, 0, 3),
			Size = UDim2.fromOffset(20, 20),
		}, tBar)
		Th.drag(tBar, main)

		local collapsed = false
		colBtn.Activated:Connect(function()
			collapsed = not collapsed
			local rot = 90
			local targetH = H
			if collapsed then
				rot = 180
				targetH = 26
			end
			TS:Create(colBtn, Th.TW, { Rotation = rot }):Play()
			TS:Create(main, Th.TW, { Size = UDim2.fromOffset(W, targetH) }):Play()
			tFix.Visible = not collapsed
		end)

		-- Tab rail
		local rail = Th.mk("Frame", { BackgroundColor3 = C.Tab, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 26), Size = UDim2.new(0, 90, 1, -26) }, main)
		local tabList = Th.mk("ScrollingFrame", {
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			ScrollBarThickness = 0,
			Position = UDim2.fromOffset(5, 6),
			Size = UDim2.new(1, -10, 1, -12),
		}, rail)
		Th.ls(tabList, 4)

		-- Draggable floating mobile toggle
		local mBtn = Th.mk("ImageButton", {
			BackgroundTransparency = 1,
			Image = ICO.MBase,
			Position = UDim2.new(0.5, -22, 0, 14),
			Size = UDim2.fromOffset(44, 44),
			Visible = G.Config.showMobileToggle == true,
		}, scr)
		Th.cr(mBtn, 8)
		Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Hook, ImageColor3 = C.Sky, Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(26, 26) }, mBtn)
		Th.drag(mBtn, mBtn, function()
			main.Visible = not main.Visible
		end)

		NotifyMod.attach(scr)

		-- PC hotkey: `;` (Semicolon)
		ST.conns[#ST.conns + 1] = UIS.InputBegan:Connect(function(i)
			if ST.alive and i.KeyCode == Enum.KeyCode.Semicolon and not UIS:GetFocusedTextBox() then
				main.Visible = not main.Visible
			end
		end)

		local tabRecords = {}
		local function selTab(rec)
			for idx = 1, #tabRecords do
				local x = tabRecords[idx]
				local on = (x == rec)
				x.p.Visible = on
				if on then
					x.b.BackgroundTransparency = 0.08
					x.b.BackgroundColor3 = C.Acc
				else
					x.b.BackgroundTransparency = 0.94
					x.b.BackgroundColor3 = Color3.new(1, 1, 1)
				end
			end
		end

		local function mkTab(nm, ico)
			local b = Th.mk("TextButton", {
				AutoButtonColor = false,
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0.94,
				BorderSizePixel = 0,
				Text = "",
				Size = UDim2.new(1, 0, 0, 26),
			}, tabList)
			Th.cr(b, 4)
			Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ico, ImageColor3 = C.Txt, Position = UDim2.fromOffset(7, 6), Size = UDim2.fromOffset(14, 14) }, b)
			Th.txt(b, nm, 11.5, C.Txt, Enum.Font.GothamBold, { Position = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -28, 1, 0) })

			local pg = Th.mk("ScrollingFrame", {
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				CanvasSize = UDim2.new(),
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = C.ObjL,
				Position = UDim2.fromOffset(96, 32),
				Size = UDim2.new(1, -102, 1, -38),
				Visible = false,
			}, main)
			Th.pd(pg, 0, 8, 0, 4)

			local rc = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0) }, pg)
			local lc = rc
			local rCol = rc
			if isDesk then
				Th.ls(rc, 6, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Top
				lc = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(0.5, -3, 0, 0) }, rc)
				Th.ls(lc, 6)
				rCol = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(0.5, -3, 0, 0) }, rc)
				Th.ls(rCol, 6)
			else
				Th.ls(rc, 6)
			end

			local rec = { b = b, p = pg }
			tabRecords[#tabRecords + 1] = rec
			b.Activated:Connect(function()
				selTab(rec)
			end)
			if #tabRecords == 1 then
				selTab(rec)
			end

			return {
				Select = function()
					selTab(rec)
				end,
				Folder = function(ft, right)
					local par = (right and isDesk) and rCol or lc
					local fl = Th.mk("Frame", {
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundColor3 = C.Tab,
						BorderSizePixel = 0,
						ClipsDescendants = true,
						Size = UDim2.new(1, 0, 0, 24),
					}, par)
					Th.cr(fl, 5)
					local hd = Th.mk("TextButton", {
						AutoButtonColor = false,
						BackgroundColor3 = C.Fld,
						BorderSizePixel = 0,
						Text = "",
						Size = UDim2.new(1, 0, 0, 24),
					}, fl)
					Th.cr(hd, 5)
					Th.txt(hd, ft, 12, C.Txt, Enum.Font.GothamBold, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -30, 1, 0) })
					local ind = Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Ind, Rotation = 90, Position = UDim2.new(1, -22, 0, 3), Size = UDim2.fromOffset(18, 18) }, hd)
					local bx = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 0) }, fl)
					Th.pd(bx, 8, 8, 9, 9)
					Th.ls(bx, 6)

					local open = true
					hd.Activated:Connect(function()
						open = not open
						bx.Visible = open
						local rot = 180
						if open then
							rot = 90
						end
						TS:Create(ind, Th.TW, { Rotation = rot }):Play()
					end)

					local api = {}

					function api:Label(t, col)
						local l = Th.txt(bx, tostring(t or ""), 11.5, col or C.Mut, Enum.Font.GothamMedium, {
							AutomaticSize = Enum.AutomaticSize.Y,
							TextWrapped = true,
							Size = UDim2.new(1, 0, 0, 0),
						})
						return {
							Set = function(nt, nc)
								pcall(function()
									l.Text = tostring(nt or "")
									if nc then
										l.TextColor3 = nc
									end
								end)
							end,
						}
					end

					function api:Button(lb, cb, col)
						local bg = col or C.Acc
						local fg = Color3.new(1, 1, 1)
						if col == C.Gold then
							fg = Color3.fromRGB(16, 20, 28)
						end
						local bt = Th.mk("TextButton", {
							AutoButtonColor = false,
							BackgroundColor3 = bg,
							BorderSizePixel = 0,
							ClipsDescendants = true,
							Font = Enum.Font.GothamBold,
							Text = lb,
							TextColor3 = fg,
							TextSize = 12,
							Size = UDim2.new(1, 0, 0, 24),
						}, bx)
						Th.cr(bt, 4)
						bt.Activated:Connect(function()
							local rp = Th.mk("ImageLabel", {
								BackgroundTransparency = 1,
								ImageTransparency = 0.55,
								Image = ICO.Rip,
								AnchorPoint = Vector2.new(0.5, 0.5),
								Position = UDim2.fromScale(0.5, 0.5),
								Size = UDim2.fromOffset(10, 10),
							}, bt)
							local sz = math.max(bt.AbsoluteSize.X, 80) * 1.4
							local tw = TS:Create(rp, TweenInfo.new(0.16), { Size = UDim2.fromOffset(sz, sz), ImageTransparency = 1 })
							tw.Completed:Once(function()
								rp:Destroy()
							end)
							tw:Play()
							if cb then
								Env.tSpawn(cb)
							end
						end)
						return {
							SetText = function(nt)
								pcall(function()
									bt.Text = nt
								end)
							end,
						}
					end

					function api:Switch(lb, val, chg, tip)
						local s = (val == true)
						local rw = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20) }, bx)
						local ck = Th.mk("TextButton", {
							AutoButtonColor = false,
							BackgroundColor3 = s and C.Acc or C.Obj,
							BorderSizePixel = 0,
							Font = Enum.Font.GothamBold,
							Text = s and "✓" or "",
							TextColor3 = Color3.new(1, 1, 1),
							TextSize = 12,
							Size = UDim2.fromOffset(18, 18),
							Position = UDim2.fromOffset(0, 1),
						}, rw)
						Th.cr(ck, 4)
						local rPad = tip and -45 or -25
						local tx = Th.mk("TextButton", {
							AutoButtonColor = false,
							BackgroundTransparency = 1,
							Font = Enum.Font.GothamMedium,
							Text = lb,
							TextColor3 = C.Txt,
							TextSize = 12,
							TextXAlignment = Enum.TextXAlignment.Left,
							Position = UDim2.fromOffset(25, 0),
							Size = UDim2.new(1, rPad, 1, 0),
						}, rw)
						if tip then
							local ib = Th.mk("ImageButton", {
								BackgroundTransparency = 1,
								Image = ICO.Sync,
								ImageTransparency = 0.4,
								Position = UDim2.new(1, -16, 0, 2),
								Size = UDim2.fromOffset(15, 15),
							}, rw)
							ib.Activated:Connect(function()
								if G.Notify then
									G.Notify(lb, tip, "info")
								end
							end)
						end
						local function tg()
							s = not s
							if s then
								ck.Text = "✓"
								TS:Create(ck, Th.TW, { BackgroundColor3 = C.Acc }):Play()
							else
								ck.Text = ""
								TS:Create(ck, Th.TW, { BackgroundColor3 = C.Obj }):Play()
							end
							if chg then
								chg(s)
							end
						end
						ck.Activated:Connect(tg)
						tx.Activated:Connect(tg)
					end

					function api:TextBox(ph, val, onSet, sec)
						local fr = Th.mk("Frame", { BackgroundColor3 = C.Obj, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 24) }, bx)
						Th.cr(fr, 4)
						local tb = Th.mk("TextBox", {
							BackgroundTransparency = 1,
							ClearTextOnFocus = false,
							Font = Enum.Font.GothamMedium,
							MultiLine = false,
							PlaceholderColor3 = C.Mut,
							PlaceholderText = ph,
							TextColor3 = C.Txt,
							TextSize = 11.5,
							TextTruncate = Enum.TextTruncate.AtEnd,
							TextXAlignment = Enum.TextXAlignment.Left,
							Position = UDim2.fromOffset(8, 0),
							Size = UDim2.new(1, -16, 1, 0),
						}, fr)
						local sv = U.trim(val or "")
						local function rn(ed)
							if ed then
								tb.Text = sv
							elseif sv == "" then
								tb.Text = ""
							elseif sec then
								tb.Text = ph .. ": " .. U.mask(sv)
							else
								tb.Text = ph .. ": " .. sv
							end
						end
						rn(false)
						tb.Focused:Connect(function()
							rn(true)
						end)
						tb.FocusLost:Connect(function()
							sv = U.trim(tb.Text)
							rn(false)
							if onSet then
								onSet(sv)
							end
						end)
						return {
							Get = function()
								return sv
							end,
						}
					end

					return api
				end,
			}
		end

		G.UI.Screen = scr
		G.UI.Main = main
		G.UI.MobileBtn = mBtn
		return { Screen = scr, MobileBtn = mBtn, mkTab = mkTab }
	end

	return Win
end

-- >>> module: ui/tabs.lua
_G.BlueHiveSync._mods["ui/tabs"] = function()
	-- ui/tabs.lua — Builds Sync, Webhook (with Send Test Graph), and Setup tabs on _G.BlueHiveSync.UI.
	local G = _G.BlueHiveSync
	local U = G.Util
	local ST = G.State
	local cfg = G.Config
	local UID = G.Account.UID
	local BADGE = G.Account.BADGE
	local C = G.Theme.C
	local ICO = G.Theme.ICO
	local Net = G.Network
	local Tele = G.Telemetry

	local Tabs = {}

	function Tabs.build(win)
		local UI = G.UI
		local needSet = (U.trim(cfg.url) == "" or G.GetKey() == "")

		UI.syncTab = win.mkTab("Sync", ICO.Sync)
		local fSt = UI.syncTab.Folder("Status", false)
		local initMsg = needSet and "Set URL & Key in Setup" or "Ready to sync"
		local initCol = needSet and C.Gold or C.Grn
		UI.stat = fSt:Label(initMsg, initCol)
		UI.clk = fSt:Label("Last: Never  ·  Next: --:--:--", C.Mut)
		UI.gr = fSt:Label("Graph: 0m  ·  Waiting", C.Sky)

		local fAc = UI.syncTab.Folder("Actions", true)
		UI.sendBtn = fAc:Button("Send Now", function()
			Net.doSync("manual")
		end, C.Gold)
		fAc:Switch("Auto Sync (1h)", cfg.autoEnabled, function(v)
			cfg.autoEnabled = v
			if v then
				ST.nextAt = os.time() + G.Const.SYNC_SEC
			end
			G.SaveConfig()
		end, "Pushes hive snapshot + hourly StatMonitor graph every 60 min.")
		fAc:Switch("Record Graphs", cfg.recordGraphs, function(v)
			cfg.recordGraphs = v
			G.SaveConfig()
		end, "Samples honey, backpack %, 28 buffs & planters locally (read-only).")

		UI.hookTab = win.mkTab("Webhook", ICO.Hook)
		local fHk = UI.hookTab.Folder("Discord StatMonitor", false)
		fHk:Switch("Send Graph to Discord", cfg.sendDiscord, function(v)
			cfg.sendDiscord = v
			G.SaveConfig()
		end, "Posts StatMonitor PNG to your Discord webhook on each hourly sync.")
		UI.hookIn = fHk:TextBox("Webhook URL", G.GetWebhook(), function(v)
			cfg.webhooks[UID] = v
			G.SaveConfig()
		end, true)
		UI.testBtn = fHk:Button("Send Test Graph", function()
			Net.doTest()
		end, C.Acc)
		UI.hStat = fHk:Label("Uses saved URL or Vercel env var.", C.Mut)

		local fLv = UI.hookTab.Folder("Live Telemetry", true)
		UI.lF = fLv:Label("State: —", C.Txt)
		UI.lB = fLv:Label("Backpack: —", C.Txt)
		UI.lH = fLv:Label("Est. Honey/hr: —", C.Gold)
		UI.lBf = fLv:Label("Bless / Bloat / Tide: —", C.Sky)
		UI.lN = fLv:Label("Nectars: —", C.Mut)

		UI.setTab = win.mkTab("Setup", ICO.Set)
		local fCn = UI.setTab.Folder("Dashboard Connection", false)
		UI.urlIn = fCn:TextBox("Ingest URL", cfg.url, function(v)
			cfg.url = v
			G.SaveConfig()
		end, false)
		UI.keyIn = fCn:TextBox("X-BSS-Key (" .. BADGE .. ")", G.GetKey(), function(v)
			cfg.keys[UID] = v
			G.SaveConfig()
		end, true)

		local fTl = UI.setTab.Folder("Tools", true)
		fTl:Button("Save Local .json", function()
			Net.doLocal()
		end, C.ObjL)
		fTl:Button("Reset Hour Buffer", function()
			Tele.resetBuf(false)
			if G.Notify then
				G.Notify("Hour Buffer Reset", "Started a fresh 60m window.", "info")
			end
		end, C.Obj)
		fTl:Switch("Show Mobile Toggle", cfg.showMobileToggle, function(v)
			cfg.showMobileToggle = v
			if win.MobileBtn then
				win.MobileBtn.Visible = v
			end
			G.SaveConfig()
		end, "Shows draggable floating toggle for Delta/mobile.")

		if needSet then
			UI.setTab.Select()
		end

		UI.UpdateLabels = function()
			local nextStr = "Paused"
			if cfg.autoEnabled then
				nextStr = U.cd(ST.nextAt - os.time())
			end
			UI.clk.Set("Last: " .. ST.lastSent .. "  ·  Next: " .. nextStr)

			local buf = G.Buffer
			local tm = 0
			if buf and buf.windowStart then
				tm = math.floor(math.max(0, os.time() - buf.windowStart) / 60)
			end
			local Lv = G.Live
			local stTxt = "Other"
			if Lv.state == 1 then
				stTxt = "Gather"
			elseif Lv.state == 2 then
				stTxt = "Convert"
			end

			UI.gr.Set(string.format("Graph: %dm  ·  %s  ·  %d%% bag", tm, tostring(Lv.field), Lv.bag))
			UI.lF.Set("State: " .. stTxt .. " (" .. tostring(Lv.field) .. ")")
			UI.lB.Set("Backpack: " .. tostring(Lv.bag) .. "%")
			local hphStr = "Collecting..."
			if Lv.estHph > 0 then
				hphStr = U.short(Lv.estHph)
			end
			UI.lH.Set("Est. Honey/hr: " .. hphStr)
			UI.lBf.Set(string.format("Bless x%d · Bloat x%.2f · Tide x%.2f", Lv.blessing, Lv.bloat, Lv.tide))
			UI.lN.Set(string.format("COM %d%% · MOT %d%% · SAT %d%% · REF %d%% · INV %d%%", Lv.n.com, Lv.n.mot, Lv.n.sat, Lv.n.ref, Lv.n.inv))
		end
	end

	return Tabs
end

-- >>> module: init.lua
_G.BlueHiveSync._mods["init"] = function()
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
end

_G.BlueHiveSync.Require("init")
