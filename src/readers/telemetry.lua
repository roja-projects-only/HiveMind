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

local function saveBufNow()
	if G.Buffer then
		U.writeJson(Const.BUF_FILE, G.Buffer)
	end
end

local restored = U.readJson(Const.BUF_FILE)
local maxBufAge = Const.MAX_BUFFER_AGE_SEC or 7200
if G.State.resumedSession and restored and type(restored.windowStart) == "number" and (os.time() - restored.windowStart <= maxBufAge) then
	local listKeys = { "lastBuffVals", "buffs", "backpack", "statusChanges", "fields", "honeyPerMin", "honey12h", "startCounters" }
	for i = 1, #listKeys do
		local k = listKeys[i]
		restored[k] = restored[k] or {}
	end
	if G.State.rejoinedServer then
		restored.disconnects = (tonumber(restored.disconnects) or 0) + 1
	end
	G.Buffer = restored
	saveBufNow()
else
	G.Buffer = T.newBuf()
	G.State.anchorAt = G.Buffer.windowStart
	G.State.nextAt = G.Buffer.windowStart + Const.SYNC_SEC
	saveBufNow()
end

function T.saveBuf()
	saveBufNow()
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
	if (os.time() - G.Buffer.windowStart) < (Const.MIN_GRAPH_SEC or 2700) then
		return nil, "Waiting for hourly telemetry window"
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
			exporterVersion = "2.5",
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
	if G.Readers and G.Readers.Beequips and type(G.Readers.Beequips.resolveAll) == "function" then
		local okBq, resolvedBq = pcall(G.Readers.Beequips.resolveAll, s)
		if okBq and type(resolvedBq) == "table" then
			env.snapshot.resolvedBeequips = resolvedBq
		end
	end
	local h = G.GetWebhook()
	if h ~= "" then
		env.discordWebhook = h
	end
	if withTele and G.Config.recordGraphs and G.Buffer then
		if (os.time() - G.Buffer.windowStart) >= (Const.MIN_GRAPH_SEC or 2700) then
			env.hourlyTelemetry = T.buildTelemetry(false)
		end
	end
	return U.enc(env), nil, sig
end

G.Telemetry = T
return T
