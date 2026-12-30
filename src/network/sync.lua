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
	local curUrl = U.trim(cfg.url)
	cfg.url = curUrl ~= "" and curUrl or G.Const.DEFAULT_URL
	if UI.keyIn then
		local nextKey = U.trim(UI.keyIn.Get())
		cfg.apiKey = nextKey
		cfg.keys[G.Account.UID] = nextKey
	end
	if UI.hookIn then
		cfg.webhooks[G.Account.UID] = U.trim(UI.hookIn.Get())
	end
	G.SaveConfig()
end

local function setSetupStatus(msg, col)
	if G.UI.setupStat then
		G.UI.setupStat.Set(msg, col or G.Theme.C.Txt)
	end
end

local function setSyncButtons(busy)
	local UI = G.UI
	if UI.sendBtn then
		UI.sendBtn.SetText(busy and "Sending Hive..." or "Send Hive Snapshot")
	end
	if UI.connectBtn then
		UI.connectBtn.SetText(busy and "Syncing..." or "Save & Sync Hive")
	end
end

local function logSync(actionType, msg)
	if G.Monitor and G.Monitor.Logger then
		pcall(G.Monitor.Logger.Log, actionType, msg)
	end
	if G.UI and type(G.UI.UpdateLogs) == "function" then
		pcall(G.UI.UpdateLogs)
	end
end

function N.setStatus(msg, col, toastKind)
	if G.UI.stat then
		G.UI.stat.Set(msg, col or G.Theme.C.Txt)
	end
	setSetupStatus(msg, col)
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
		N.setStatus("Paste your API Key in Config", C.Gold, "warn")
		local targetTab = UI.cfgTab or UI.setTab
		if targetTab then
			targetTab.Select()
		end
		return
	end
	if not Env.httpReq then
		N.setStatus("Executor lacks request() API", C.Red, "err")
		return
	end

	local isHourlyAuto = (reason == "auto")
	local reasonHeader = "hourly-auto-sync"
	if reason == "manual" then
		reasonHeader = "manual-hive"
	elseif reason == "boot" then
		reasonHeader = "boot-hive"
	end
	ST.sending = true
	setSyncButtons(true)
	if isHourlyAuto then
		N.setStatus("Auto-syncing hourly graph...", C.Sky)
	else
		N.setStatus("Sending hive snapshot...", C.Sky)
	end

	-- Strict separation:
	--   * "manual" and "boot" ALWAYS upload a full snapshot ONLY (never a partial graph,
	--     never resetting G.Buffer or pushing ST.nextAt).
	--   * Scheduled hourly "auto" attaches StatMonitor telemetry (requires >= MIN_GRAPH_SEC),
	--     and uploads a full snapshot only on first snap, every SNAP_SEC (4h), or structural change.
	local nowSec = os.time()
	local needFull = true
	local sig = ""
	if isHourlyAuto then
		needFull = (ST.lastSnapAt == 0) or ((nowSec - ST.lastSnapAt) >= (G.Const.SNAP_SEC or 14400))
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
	end

	local body, err
	local isTeleOnly = false
	if not isHourlyAuto then
		body, err, sig = T.buildPayload(false)
	elseif needFull then
		body, err, sig = T.buildPayload(true)
	else
		body, err = T.buildTelemetryOnlyPayload()
		if body then
			isTeleOnly = true
		else
			-- Fallback cleanly if telemetry buffer has < MIN_GRAPH_SEC samples
			body, err, sig = T.buildPayload(false)
			needFull = true
		end
	end
	if not body then
		ST.sending = false
		setSyncButtons(false)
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
				["X-BSS-Reason"] = reasonHeader,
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
				-- graphNumber = per-account sequential number; graphLogId = global row id fallback
				local gid = p and (p.graphNumber or p.graphLogId)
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
				if p and p.registeredAccount and G.Notify then
					G.Notify("Account Linked", "Linked " .. LP.Name .. " to your Blue Hive account!", "ok")
				end
				break
			elseif code == 401 then
				msg = "Invalid/regenerated API key (401)"
				ST.nextAt = os.time() + G.Const.SYNC_SEC
				break
			elseif code == 403 then
				msg = tostring((p and p.error) or "Account limit reached (403)"):sub(1, 44)
				ST.nextAt = os.time() + G.Const.SYNC_SEC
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
		local doneAt = os.time()
		ST.lastSentAt = doneAt
		ST.lastSent = os.date("%H:%M", doneAt)
		ST.failStreak = 0
		if needFull and not isTeleOnly then
			ST.lastSnapAt = doneAt
			if sig ~= "" then
				ST.lastSnapSig = sig
			end
		end
		local step = G.Const.SYNC_SEC
		if isHourlyAuto then
			local nextT = tonumber(ST.nextAt) or ((tonumber(ST.anchorAt) or doneAt) + step)
			while nextT <= doneAt do
				nextT = nextT + step
			end
			ST.nextAt = nextT
			if G.Buffer and (isTeleOnly or (doneAt - G.Buffer.windowStart) >= (G.Const.MIN_GRAPH_SEC or 2700)) then
				local endSnap = type(T.getLastEndSnap) == "function" and T.getLastEndSnap() or nil
				T.resetBuf(true, endSnap)
			end
		else
			if not ST.nextAt or ST.nextAt <= doneAt then
				local anchor = tonumber(ST.anchorAt) or doneAt
				ST.anchorAt = anchor
				local nextT = anchor + step
				while nextT <= doneAt do
					nextT = nextT + step
				end
				ST.nextAt = nextT
			end
		end
	elseif isHourlyAuto and msg ~= "Invalid/regenerated API key (401)" and ST.nextAt <= os.time() then
		ST.failStreak = (ST.failStreak or 0) + 1
		local backoff = 900 * (2 ^ math.min(ST.failStreak - 1, 2))
		if backoff > 3600 then
			backoff = 3600
		end
		ST.nextAt = os.time() + backoff
	end

	pcall(G.SaveRuntimeState)

	ST.sending = false
	setSyncButtons(false)
	logSync(ok and "Sync" or "Error", string.format("[%s] %s", reasonHeader, msg))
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
			UI.hStat.Set("Paste your API Key in Config first.", C.Gold)
		end
		if G.Notify then
			G.Notify("Config Required", "Paste your API Key in the Config tab.", "warn")
		end
		local targetTab = UI.cfgTab or UI.setTab
		if targetTab then
			targetTab.Select()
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
	local b, err = T.buildPayload(false)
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
