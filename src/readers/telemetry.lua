-- readers/telemetry.lua — Hourly rolling StatMonitor v2.0 buffer + crash/rejoin backup.
local G = _G.BlueHiveSync
local U = G.Util
local Env = G.Env
local Const = G.Const
local D = G.Data
local LP = G.Account.LP
local BADGE = G.Account.BADGE
local Stats = G.Readers.Stats
local World = G.Readers.World
local Buffs = G.Readers.Buffs

local T = {}
local lastEndSnap = nil

local function defaultQuality()
	return {
		buffSamplesActual = 0,
		buffReadFails = 0,
		cacheReadFails = 0,
		honeySamplesActual = 0,
		perfSamplesActual = 0,
		maxSampleGapSec = 0,
		duplicateDrops = 0,
		resumedFromDisk = false,
		rejoinedServer = false,
		gapBeforeWindowSec = 0,
		collectorErrors = {},
	}
end

local function recordCollectorError(buf, msg)
	if not buf or not buf.quality then
		return
	end
	local errs = buf.quality.collectorErrors
	if type(errs) ~= "table" then
		errs = {}
		buf.quality.collectorErrors = errs
	end
	if #errs < 10 then
		errs[#errs + 1] = tostring(msg):sub(1, 100)
	end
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

local function readHatName(st)
	if type(st) == "table" and type(st.EquippedAccessories) == "table" and st.EquippedAccessories.Hat then
		return tostring(st.EquippedAccessories.Hat)
	end
	return nil
end

local function readCollectorName(st)
	if type(st) == "table" and st.EquippedCollector then
		return tostring(st.EquippedCollector)
	end
	return nil
end

function T.newBuf(o12, ss, sl, seed)
	local now = os.time()
	local st = Stats.readCache()
	local ch = (seed and seed.ch) or (st and tonumber(st.Honey)) or 0
	local cl = (seed and seed.cl) or (st and st.Totals and tonumber(st.Totals.Honey)) or ch
	local wStart = (seed and seed.now) or now
	local startCounters = (seed and seed.counters) or Stats.totals(st)
	local startPollen = (seed and seed.pollen) or Stats.pollenSnap(st)
	local startCollectibles = (seed and seed.collectibles) or Stats.collectiblesSnap(st)
	local startHappenings = (seed and seed.happenings) or Stats.happeningsSnap(st)
	local startScalars = (seed and seed.scalars) or Stats.farmingScalars(st)
	local startAbilities = (seed and seed.abilities) or Stats.abilitiesSnap(st)
	local startBalloon = nil
	if seed and seed.hasBalloon then
		startBalloon = seed.balloon
	else
		startBalloon = Stats.balloon(st)
	end
	local q = defaultQuality()
	if seed and seed.now then
		q.gapBeforeWindowSec = math.max(0, now - seed.now)
	end
	return {
		windowStart = wStart,
		lastBuffTick = -1,
		lastBuffSampleAt = now,
		lastHoneyMin = 0,
		last12hIdx = -1,
		sessionStart = ss or wStart,
		sessionStartLifetimeHoney = sl or cl,
		startCounters = startCounters,
		startPollen = startPollen,
		startCollectibles = startCollectibles,
		startHappenings = startHappenings,
		startScalars = startScalars,
		startAbilities = startAbilities,
		startBalloon = startBalloon,
		balloonPeak = startBalloon and math.max(startBalloon.pollen or 0, startBalloon.pollenReached or 0) or 0,
		lastBalloonPollen = startBalloon and startBalloon.pollen or nil,
		balloon = {},
		perf = {},
		hiveChanges = {},
		rejoinEvents = {},
		lastHat = readHatName(st),
		lastCollector = readCollectorName(st),
		lastSigHash = "",
		buffRanges = {},
		honeyPerMin = { { m = 0, t = 0, h = ch, lh = cl } },
		honey12h = o12 or { { t = 0, h = ch } },
		backpack = {},
		statusChanges = {},
		fields = {},
		buffs = {},
		lastBuffVals = {},
		disconnects = 0,
		serverChanges = 0,
		lastJobId = tostring(game.JobId or ""),
		uptimeStart = readUptimeSec(),
		quality = q,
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
	local listKeys = {
		"lastBuffVals",
		"buffs",
		"backpack",
		"statusChanges",
		"fields",
		"honeyPerMin",
		"honey12h",
		"startCounters",
		"perf",
		"balloon",
		"hiveChanges",
		"rejoinEvents",
		"buffRanges",
	}
	for i = 1, #listKeys do
		local k = listKeys[i]
		restored[k] = restored[k] or {}
	end
	if type(restored.quality) ~= "table" then
		restored.quality = defaultQuality()
	else
		local def = defaultQuality()
		for k, v in pairs(def) do
			if restored.quality[k] == nil then
				restored.quality[k] = v
			end
		end
	end
	restored.quality.resumedFromDisk = true
	if G.State.rejoinedServer then
		restored.disconnects = (tonumber(restored.disconnects) or 0) + 1
		restored.serverChanges = (tonumber(restored.serverChanges) or 0) + 1
		restored.quality.rejoinedServer = true
	end
	-- Backward-compatible defaults for newly added baseline snapshots
	local stNow = Stats.readCache()
	restored.startPollen = restored.startPollen or Stats.pollenSnap(stNow)
	restored.startCollectibles = restored.startCollectibles or Stats.collectiblesSnap(stNow)
	restored.startHappenings = restored.startHappenings or Stats.happeningsSnap(stNow)
	restored.startScalars = restored.startScalars or Stats.farmingScalars(stNow)
	restored.startAbilities = restored.startAbilities or Stats.abilitiesSnap(stNow)
	restored.lastJobId = tostring(game.JobId or restored.lastJobId or "")
	restored.serverChanges = tonumber(restored.serverChanges) or 0
	restored.balloonPeak = tonumber(restored.balloonPeak) or 0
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

function T.recordRejoinEvent(ev)
	local buf = G.Buffer
	if not buf or type(ev) ~= "table" then
		return
	end
	if type(buf.rejoinEvents) ~= "table" then
		buf.rejoinEvents = {}
	end
	if #buf.rejoinEvents >= 12 then
		table.remove(buf.rejoinEvents, 1)
	end
	local now = os.time()
	local wStart = tonumber(buf.windowStart) or now
	local entry = {
		ts = now,
		sec = math.max(0, math.min(3600, now - wStart)),
		kind = tostring(ev.kind or "disconnect"),
		reason = tostring(ev.reason or ""):sub(1, 80),
	}
	if tonumber(ev.code) ~= nil then
		entry.code = tonumber(ev.code)
	end
	if ev.target ~= nil and tostring(ev.target) ~= "" then
		entry.target = tostring(ev.target):sub(1, 24)
	end
	if tonumber(ev.downtimeSec) ~= nil then
		entry.downtimeSec = math.max(0, math.floor(tonumber(ev.downtimeSec) or 0))
	end
	buf.rejoinEvents[#buf.rejoinEvents + 1] = entry
	saveBufNow()
end

function T.getLastEndSnap()
	return lastEndSnap
end

function T.resetBuf(keep, seed)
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
		local cl = (seed and seed.cl)
		if not cl then
			local st = Stats.readCache()
			cl = (st and st.Totals and tonumber(st.Totals.Honey)) or 0
		end
		if #old.honeyPerMin >= 2 then
			local f = old.honeyPerMin[1]
			pe = math.max(0, cl - (tonumber(f.lh) or tonumber(f.h) or 0))
		end
		pa = math.floor(math.max(0, cl - sl) / math.max(60, os.time() - ss) * 3600)
	end
	if G.Readers and G.Readers.Events and type(G.Readers.Events.reset) == "function" then
		pcall(G.Readers.Events.reset)
	end
	G.Buffer = T.newBuf(o12, ss, sl, seed)
	G.Buffer.prevHoneyEarned = pe
	G.Buffer.prevHourlyAvg = pa
	lastEndSnap = nil
	T.saveBuf()
end

local function updateBuffRanges(buf, snap)
	local keys = D.rangeBuffs
	if not keys then
		return
	end
	for i = 1, #keys do
		local k = keys[i]
		local v = tonumber(snap[k])
		if v ~= nil then
			local r = buf.buffRanges[k]
			if not r then
				buf.buffRanges[k] = { s = v, min = v, max = v, e = v }
			else
				if v < r.min then
					r.min = v
				end
				if v > r.max then
					r.max = v
				end
				r.e = v
			end
		end
	end
end

function T.sampleBuff()
	local buf = G.Buffer
	if not G.Config.recordGraphs or not buf then
		return
	end
	local now = os.time()
	local el = math.max(0, now - buf.windowStart)
	local sec = math.min(3600, el)
	local tick = Env.clamp(math.floor(el / Const.BUFF_SEC), 0, 600)

	if buf.lastBuffSampleAt then
		local gap = math.max(0, now - buf.lastBuffSampleAt)
		if gap > (buf.quality.maxSampleGapSec or 0) then
			buf.quality.maxSampleGapSec = gap
		end
	end
	buf.lastBuffSampleAt = now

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
		local okCall, snap, buffOk = pcall(Buffs.read)
		if not okCall then
			buf.quality.buffReadFails = (buf.quality.buffReadFails or 0) + 1
			recordCollectorError(buf, "Buffs.read: " .. tostring(snap))
		elseif buffOk == false then
			buf.quality.buffReadFails = (buf.quality.buffReadFails or 0) + 1
		elseif type(snap) == "table" then
			buf.quality.buffSamplesActual = (buf.quality.buffSamplesActual or 0) + 1
			for k, v in pairs(snap) do
				if buf.lastBuffVals[k] ~= v then
					buf.lastBuffVals[k] = v
					buf.buffs[k] = buf.buffs[k] or {}
					buf.buffs[k][#buf.buffs[k] + 1] = { tick, v }
				end
			end
			updateBuffRanges(buf, snap)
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

	if G.Readers and G.Readers.Events and type(G.Readers.Events.sweepExpired) == "function" then
		pcall(G.Readers.Events.sweepExpired)
	end
end

function T.samplePerf()
	local buf = G.Buffer
	if not G.Config.recordGraphs or not buf then
		return
	end
	local el = math.max(0, os.time() - buf.windowStart)
	local sec = math.min(3600, el)

	if G.Readers and G.Readers.Perf and type(G.Readers.Perf.sample) == "function" then
		local okP, ps = pcall(G.Readers.Perf.sample)
		if okP and type(ps) == "table" then
			if #buf.perf < 130 then
				buf.perf[#buf.perf + 1] = {
					sec,
					ps.pingMs ~= nil and ps.pingMs or -1,
					ps.fps ~= nil and ps.fps or -1,
					ps.physFps ~= nil and ps.physFps or -1,
					ps.maxFrameMs or 0,
					ps.drops or 0,
					ps.freezes or 0,
					ps.players or 0,
				}
			end
			buf.quality.perfSamplesActual = (buf.quality.perfSamplesActual or 0) + 1
			if ps.jobId and ps.jobId ~= "" and buf.lastJobId and buf.lastJobId ~= "" and ps.jobId ~= buf.lastJobId then
				buf.serverChanges = (tonumber(buf.serverChanges) or 0) + 1
				buf.lastJobId = ps.jobId
			elseif ps.jobId and ps.jobId ~= "" then
				buf.lastJobId = ps.jobId
			end
		elseif not okP then
			recordCollectorError(buf, "Perf.sample: " .. tostring(ps))
		end
	end

	local st = Stats.readCache()
	local b = Stats.balloon(st)
	if b then
		local pk = math.max(b.pollen or 0, b.pollenReached or 0)
		if pk > (buf.balloonPeak or 0) then
			buf.balloonPeak = pk
		end
		if #buf.balloon < 130 and (buf.lastBalloonPollen == nil or buf.lastBalloonPollen ~= b.pollen) then
			buf.lastBalloonPollen = b.pollen
			buf.balloon[#buf.balloon + 1] = { sec, b.pollen }
		end
	end
end

local function checkHiveChanges(buf, st, sec)
	if #buf.hiveChanges >= 25 then
		return
	end
	local curHat = readHatName(st)
	local prevHat = buf.lastHat
	if curHat and prevHat and curHat ~= prevHat then
		buf.hiveChanges[#buf.hiveChanges + 1] = { sec, "hat", prevHat .. " -> " .. curHat }
	end
	if curHat then
		buf.lastHat = curHat
	end

	local curCol = readCollectorName(st)
	local prevCol = buf.lastCollector
	if curCol and prevCol and curCol ~= prevCol then
		buf.hiveChanges[#buf.hiveChanges + 1] = { sec, "collector", prevCol .. " -> " .. curCol }
	end
	if curCol then
		buf.lastCollector = curCol
	end

	local curSig = T.computeStructuralSig(st)
	if curSig ~= "" and buf.lastSigHash and buf.lastSigHash ~= "" and curSig ~= buf.lastSigHash then
		if curHat == prevHat and curCol == prevCol then
			buf.hiveChanges[#buf.hiveChanges + 1] = { sec, "hive", "layout/stats changed" }
		end
	end
	if curSig ~= "" then
		buf.lastSigHash = curSig
	end
end

function T.sampleHoney()
	local buf = G.Buffer
	if not G.Config.recordGraphs or not buf then
		return
	end
	local st = Stats.readCache()
	if not st then
		buf.quality.cacheReadFails = (buf.quality.cacheReadFails or 0) + 1
		return
	end
	local el = math.max(0, os.time() - buf.windowStart)
	local m = Env.clamp(math.floor(el / 60), 0, 60)
	local ch = tonumber(st.Honey) or 0
	local cl = (st.Totals and tonumber(st.Totals.Honey)) or ch

	if m > (buf.lastHoneyMin or 0) then
		buf.lastHoneyMin = m
		buf.honeyPerMin[#buf.honeyPerMin + 1] = { m = m, t = el, h = ch, lh = cl }
		buf.quality.honeySamplesActual = (buf.quality.honeySamplesActual or 0) + 1
		local f = buf.honeyPerMin[1]
		if f and el >= 60 then
			local gain = math.max(0, cl - (tonumber(f.lh) or tonumber(f.h) or 0))
			G.Live.estHph = math.floor(gain / el * 3600)
		end
	elseif m < (buf.lastHoneyMin or 0) then
		buf.quality.duplicateDrops = (buf.quality.duplicateDrops or 0) + 1
	end

	local h12 = Env.clamp(math.floor(el / 240), 0, 15) + 165
	if h12 ~= buf.last12hIdx then
		buf.last12hIdx = h12
		buf.honey12h[#buf.honey12h + 1] = { t = h12, h = ch }
		if #buf.honey12h > 185 then
			table.remove(buf.honey12h, 1)
		end
	end

	pcall(checkHiveChanges, buf, st, math.min(3600, el))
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

	local endPollen = Stats.pollenSnap(st)
	local endCollectibles = Stats.collectiblesSnap(st)
	local endHappenings = Stats.happeningsSnap(st)
	local endScalars = Stats.farmingScalars(st)
	local endAbilities = Stats.abilitiesSnap(st)
	local endBalloon = Stats.balloon(st)
	local endHiveMeta = Stats.hiveMeta(st)

	if not isTest then
		lastEndSnap = {
			now = now,
			ch = ch,
			cl = cl,
			counters = cc,
			pollen = endPollen,
			collectibles = endCollectibles,
			happenings = endHappenings,
			scalars = endScalars,
			abilities = endAbilities,
			balloon = endBalloon,
			hasBalloon = true,
			hiveMeta = endHiveMeta,
		}
	end

	local hl = {}
	for i = 1, #buf.honeyPerMin do
		hl[i] = buf.honeyPerMin[i]
	end
	local el = math.max(0, now - buf.windowStart)
	local em = Env.clamp(math.floor(el / 60), 0, 60)
	if #hl == 0 then
		hl[1] = { m = em, t = el, h = ch, lh = cl }
	elseif em > (hl[#hl].m or 0) then
		hl[#hl + 1] = { m = em, t = el, h = ch, lh = cl }
	else
		-- Update latest point in place instead of creating a duplicate minute entry
		hl[#hl] = { m = hl[#hl].m, t = el, h = ch, lh = cl }
	end

	local buffsOut = {}
	if type(buf.buffs) == "table" then
		for k, v in pairs(buf.buffs) do
			if type(v) == "table" and #v > 0 then
				buffsOut[k] = asArr(v)
			end
		end
	end

	local evSnap = {
		tokenEfficiency = {},
		passiveUses = {},
		popStar = { peaks = U.arr({}), activePeak = 0, growEvents = 0, bloatCollects = 0 },
	}
	if G.Readers and G.Readers.Events and type(G.Readers.Events.snapshot) == "function" then
		local okE, resE = pcall(G.Readers.Events.snapshot)
		if okE and type(resE) == "table" then
			evSnap = resE
		end
	end

	local sp = buf.startPollen or { all = 0, converted = 0, convertedAtHive = 0, colors = {}, zones = {}, byTag = {} }
	local pollenOut = {
		all = math.max(0, endPollen.all - (sp.all or 0)),
		converted = math.max(0, endPollen.converted - (sp.converted or 0)),
		convertedAtHive = math.max(0, endPollen.convertedAtHive - (sp.convertedAtHive or 0)),
		colors = Stats.diffNumericMaps(sp.colors, endPollen.colors),
		zones = Stats.diffNumericMaps(sp.zones, endPollen.zones, 20),
		byTag = Stats.diffNumericMaps(sp.byTag, endPollen.byTag, 60),
	}

	local scalarDeltas = Stats.diffNumericMaps(buf.startScalars, endScalars)
	local triggerDeltas = Stats.diffNumericMaps(buf.startAbilities, endAbilities)

	local bPeak = buf.balloonPeak or 0
	if endBalloon and (endBalloon.pollenReached or 0) > bPeak then
		bPeak = endBalloon.pollenReached
	end

	local qualityOut = {}
	if type(buf.quality) == "table" then
		for k, v in pairs(buf.quality) do
			qualityOut[k] = v
		end
	end
	qualityOut.collectorErrors = asArr(qualityOut.collectorErrors)
	qualityOut.serverChanges = tonumber(buf.serverChanges) or 0
	qualityOut.uptimeStart = buf.uptimeStart
	qualityOut.uptimeEnd = readUptimeSec()

	return {
		version = Const.TELEMETRY_VERSION or "2.0",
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
			hiveMeta = endHiveMeta,
			buffRanges = buf.buffRanges,
			balloonStartPollen = buf.startBalloon and buf.startBalloon.pollen or nil,
			balloonEndPollen = endBalloon and endBalloon.pollen or nil,
			balloonPeakPollen = bPeak > 0 and bPeak or nil,
		},
		series = {
			honeyPerMin = asArr(hl),
			honey12h = asArr(buf.honey12h),
			backpack = asArr(buf.backpack),
			statusChanges = asArr(buf.statusChanges),
			fields = asArr(buf.fields),
			buffs = buffsOut,
			planters = asArr(World.planters()),
			perf = asArr(buf.perf),
			balloon = asArr(buf.balloon),
			hiveChanges = asArr(buf.hiveChanges),
			rejoinEvents = asArr(buf.rejoinEvents),
			pollen = pollenOut,
			abilities = {
				collectibles = Stats.diffNumericMaps(buf.startCollectibles, endCollectibles, 80),
				happenings = Stats.diffNumericMaps(buf.startHappenings, endHappenings),
				scalars = scalarDeltas,
				triggerDeltas = triggerDeltas,
				passiveUses = evSnap.passiveUses,
				tokenEfficiency = evSnap.tokenEfficiency,
				popStar = evSnap.popStar,
			},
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
		quality = qualityOut,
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
