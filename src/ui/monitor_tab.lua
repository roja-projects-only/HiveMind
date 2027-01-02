-- ui/monitor_tab.lua — Live VIP private-server moderation operations (Monitor tab).
local G = _G.BlueHiveSync
local Players = G.Services.Players
local LP = G.Account.LP
local Env = G.Env
local Th = G.Theme
local C = Th.C
local ICO = Th.ICO

local MonitorTab = {}

local function clearContainer(box)
	if not box then
		return
	end
	local kids = box:GetChildren()
	for i = 1, #kids do
		local ch = kids[i]
		if ch:IsA("Frame") or ch:IsA("TextLabel") or ch:IsA("TextButton") then
			ch:Destroy()
		end
	end
end

local function makeRow(parent, bg, accent, height)
	local row = Th.mk("Frame", {
		BackgroundColor3 = bg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, height or 24),
	}, parent)
	Th.cr(row, 4)
	Th.mk("Frame", {
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 3, 1, 0),
	}, row)
	return row
end

function MonitorTab.build(win)
	local UI = G.UI
	local mcfg = G.Config.monitor
	local Engine = G.Monitor.Engine
	local MonState = G.Monitor.State
	local Chat = G.Monitor.Chat
	local Lag = G.Monitor.Lag

	UI.monTab = win.mkTab("Monitor", ICO.Mon)

	-- ── Left Column: Live Players & Kicked/Banned ────────────────────────
	local fPlayers = UI.monTab.Folder("Live Players (0/" .. tostring(mcfg.maxPlayers or 6) .. ")", false, true)
	local statusLbl = fPlayers:Label("PAUSED · " .. (mcfg.useKick and "/kick" or "/ban"), C.Mut)
	local playerBox = fPlayers:Container()

	local fBanned = UI.monTab.Folder("Kicked / Banned", false, true)
	local bannedBox = fBanned:Container()

	-- ── Right Column: Live Controls & Server Health / Reset ──────────────
	local fCtrl = UI.monTab.Folder("Live Controls", true, true)
	local toggleBtn = fCtrl:Button("Start Monitor", function()
		Engine.Toggle()
	end, C.Grn)

	fCtrl:Button("Scan Now", function()
		if MonState.IsRunning then
			local res = Engine.RunCycle()
			if G.Notify then
				G.Notify("Monitor Scan", string.format("Checked %d (%d pass, %d fail).", res.checked, res.passed, res.failed), "info")
			end
		else
			Engine.ScanOnly()
			if G.Notify then
				G.Notify("Monitor Preview", "Updated live hive preview (paused).", "info")
			end
		end
	end, C.Acc)

	local manualIn = fCtrl:TextBox("Player to kick/ban", "", nil, false)
	local manualBtn = fCtrl:Button(mcfg.useKick and "Kick Player" or "Ban Player", function()
		local target = manualIn.Get()
		local ok, msg = Engine.ManualBan(target)
		if G.Notify then
			G.Notify("Manual Action", msg, ok and "warn" or "err")
		end
		if ok then
			manualIn.Set("")
		end
	end, C.Red)

	local lowestBtn
	local lowestArmed = false
	local lowestToken = 0
	local lowestTarget = nil
	lowestBtn = fCtrl:Button("Kick Lowest Stats", function()
		if not lowestArmed then
			local pick, _, skipped = Engine.GetLowestStatsPlayer(true)
			if not pick then
				if G.Notify then
					local msg = skipped > 0
						and string.format("No scanned non-whitelisted players (%d unscanned).", skipped)
						or "No eligible non-whitelisted players."
					G.Notify("Kick Lowest Stats", msg, "warn")
				end
				return
			end
			lowestArmed = true
			lowestTarget = pick.playerName
			lowestToken = lowestToken + 1
			local myToken = lowestToken
			lowestBtn.SetText(string.format("Confirm: %s (%.1f)", pick.playerName, pick.avgLevel))
			lowestBtn.SetColor(C.Gold, Color3.fromRGB(16, 20, 28))
			if G.Notify then
				G.Notify(
					"Confirm Lowest Stats Kick",
					string.format(
						"Tap again within 5s to /kick %s (Avg %.1f · %.0f%% · %d bees).",
						pick.playerName,
						pick.avgLevel,
						pick.percentAtLevel * 100,
						pick.totalBees
					),
					"warn"
				)
			end
			Env.tDelay(5, function()
				if lowestArmed and lowestToken == myToken then
					lowestArmed = false
					lowestTarget = nil
					lowestBtn.SetText("Kick Lowest Stats")
					lowestBtn.SetColor(C.ObjL, Color3.new(1, 1, 1))
				end
			end)
			return
		end

		local confirmed = lowestTarget
		lowestArmed = false
		lowestTarget = nil
		lowestToken = lowestToken + 1
		lowestBtn.SetText("Kick Lowest Stats")
		lowestBtn.SetColor(C.ObjL, Color3.new(1, 1, 1))
		local ok, msg = Engine.KickLowestStats(confirmed)
		if G.Notify then
			G.Notify("Kick Lowest Stats", msg, ok and "warn" or "err")
		end
	end, C.ObjL)

	local fLag = UI.monTab.Folder("Server Health & Reset (—)", true, true)
	local lagLbl = fLag:Label("Ping: — · PhysFPS: — · Up: —", C.Mut)
	local autoLbl = fLag:Label("Auto-Reset: Lag OFF · Uptime OFF", C.Mut)
	local rejoinLbl = fLag:Label("Rejoin: OFF", C.Mut)

	local function defaultResetLabel()
		if mcfg.autoLeaveOnReset then
			return "Kick All & Reset Server"
		end
		return "Kick Everyone (No Leave)"
	end

	local resetBtn
	local resetArmed = false
	local resetToken = 0
	resetBtn = fLag:Button(defaultResetLabel(), function()
		if not resetArmed then
			resetArmed = true
			resetToken = resetToken + 1
			local myToken = resetToken
			resetBtn.SetText("Tap Again to Confirm")
			resetBtn.SetColor(C.Gold, Color3.fromRGB(16, 20, 28))
			if G.Notify then
				G.Notify("Confirm Server Reset", "Tap again within 5s to kick everyone.", "warn")
			end
			Env.tDelay(5, function()
				if resetArmed and resetToken == myToken then
					resetArmed = false
					resetBtn.SetText(defaultResetLabel())
					resetBtn.SetColor(C.Red, Color3.new(1, 1, 1))
				end
			end)
			return
		end
		resetArmed = false
		resetToken = resetToken + 1
		resetBtn.SetText(defaultResetLabel())
		resetBtn.SetColor(C.Red, Color3.new(1, 1, 1))
		local ok, msg = Lag.ResetServer()
		if G.Notify then
			G.Notify("Server Reset", msg, ok and "warn" or "err")
		end
	end, C.Red)

	fLag:Button("Join Private Server", function()
		local Rejoin = G.Monitor and G.Monitor.Rejoin
		if Rejoin and type(Rejoin.JoinPrivateServer) == "function" then
			Rejoin.JoinPrivateServer()
		elseif G.Notify then
			G.Notify("Private Server", "Rejoin module unavailable.", "err")
		end
	end, C.Sky)

	UI.SyncMonitorLabels = function()
		if manualBtn then
			manualBtn.SetText(mcfg.useKick and "Kick Player" or "Ban Player")
		end
		if resetBtn and not resetArmed then
			resetBtn.SetText(defaultResetLabel())
		end
	end

	local function refreshPlayers()
		clearContainer(playerBox)
		local list = Players:GetPlayers()
		local otherCount = 0
		local now = os.clock()
		local grace = mcfg.gracePeriod or 20
		local scanTimeout = mcfg.scanTimeout or 100
		local minLvl = mcfg.minimumLevel or 17
		local reqPct = (mcfg.requiredPercent or 0.80) * 100
		local minBees = mcfg.minBeesRequired or 45

		for i = 1, #list do
			local p = list[i]
			if p ~= LP then
				otherCount = otherCount + 1
				local pName = p.Name
				local hiveData = MonState.LastScanResults[pName]
				local checkedData = MonState.CheckedPlayers[pName]
				local isWl = G.IsWhitelisted(pName)
				local jt = MonState.PlayerJoinTimes[pName]
				local inGrace = jt and ((now - jt) < grace)

				local bg = C.Fld
				local ac = C.Mut
				local txtCol = C.Txt
				local statTxt = "..."
				local statCol = C.Mut

				if isWl then
					bg = C.SkyBg
					ac = C.Sky
					txtCol = C.Sky
					statCol = C.Sky
					if hiveData then
						statTxt = string.format("LVL %.1f · WL", hiveData.avgLevel or 0)
					else
						statTxt = "whitelisted"
					end
				elseif inGrace then
					local rem = math.max(0, math.ceil(grace - (now - jt)))
					bg = C.GoldBg
					ac = C.Gold
					statCol = C.Gold
					statTxt = string.format("⏳ %ds", rem)
				elseif hiveData then
					local avg = hiveData.avgLevel or 0
					local total = hiveData.totalBees or 0
					local pct = 0
					if checkedData and checkedData.details and checkedData.details.percentAtLevel then
						pct = checkedData.details.percentAtLevel * 100
					elseif total > 0 then
						local okCount = 0
						for lvl, cnt in pairs(hiveData.levelCounts or {}) do
							if lvl >= minLvl then
								okCount = okCount + cnt
							end
						end
						pct = (okCount / total) * 100
					end
					statTxt = string.format("LVL %.1f · %.0f%%", avg, pct)
					if total < minBees then
						bg = C.GoldBg
						ac = C.Gold
						statCol = C.Gold
					elseif pct >= reqPct then
						bg = C.GrnBg
						ac = C.Grn
						statCol = C.Grn
					else
						bg = C.RedBg
						ac = C.Red
						statCol = C.Red
					end
				else
					local rem = 0
					if jt then
						rem = math.max(0, math.ceil((grace + scanTimeout) - (now - jt)))
					end
					bg = C.SkyBg
					ac = C.Sky
					statCol = C.Sky
					statTxt = string.format("SCAN (%ds)", rem)
				end

				local row = makeRow(playerBox, bg, ac, 24)
				Th.txt(row, pName, 11, txtCol, Enum.Font.GothamMedium, {
					Position = UDim2.fromOffset(8, 0),
					Size = UDim2.new(0.54, -8, 1, 0),
					TextTruncate = Enum.TextTruncate.AtEnd,
				})
				Th.txt(row, statTxt, 10, statCol, Enum.Font.GothamBold, {
					Position = UDim2.new(0.54, 0, 0, 0),
					Size = UDim2.new(0.46, -6, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Right,
				})

				if not isWl then
					local hit = Th.mk("TextButton", {
						BackgroundTransparency = 1,
						Text = "",
						Size = UDim2.fromScale(1, 1),
					}, row)
					hit.Activated:Connect(function()
						manualIn.Set(pName)
						if G.Notify then
							G.Notify("Monitor", "Selected " .. pName, "info")
						end
					end)
				end
			end
		end

		if otherCount == 0 then
			Th.txt(playerBox, "No other players in server", 11, C.Mut, Enum.Font.Gotham, {
				Size = UDim2.new(1, 0, 0, 20),
				TextXAlignment = Enum.TextXAlignment.Center,
			})
		end
	end

	local function refreshBanned()
		clearContainer(bannedBox)
		local count = 0
		for name, data in pairs(MonState.BannedPlayers) do
			count = count + 1
			local bg = C.GoldBg
			local ac = C.Gold
			local badge = "..."
			if data.dryRun then
				bg = C.GoldBg
				ac = C.Gold
				badge = "!"
			elseif data.verified then
				bg = C.GrnBg
				ac = C.Grn
				badge = "OK"
			elseif data.failed then
				bg = C.RedBg
				ac = C.Red
				badge = "F"
			end
			local row = makeRow(bannedBox, bg, ac, 22)
			local labelTxt = name .. (data.escalated and " [BAN]" or "")
			Th.txt(row, labelTxt, 10.5, ac, Enum.Font.GothamMedium, {
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.new(1, -34, 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			Th.txt(row, badge, 9.5, ac, Enum.Font.GothamBold, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -6, 0, 0),
				Size = UDim2.fromOffset(22, 22),
				TextXAlignment = Enum.TextXAlignment.Center,
			})
		end

		if count == 0 then
			Th.txt(bannedBox, "None", 11, C.Mut, Enum.Font.Gotham, {
				Size = UDim2.new(1, 0, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Center,
			})
		end
	end

	local updating = false
	UI.UpdateMonitor = function()
		if updating or not G.State.alive then
			return
		end
		updating = true
		pcall(function()
			local total = #Players:GetPlayers()
			local maxP = mcfg.maxPlayers or 6
			fPlayers:SetTitle(string.format("Live Players (%d/%d)", total, maxP))

			local running = MonState.IsRunning
			local modeTxt = mcfg.dryRun and "DRY RUN" or (mcfg.useKick and "/kick" or "/ban")
			if running then
				statusLbl.Set(string.format("ACTIVE · %s", modeTxt), mcfg.dryRun and C.Gold or C.Grn)
				toggleBtn.SetText("Stop Monitor")
				toggleBtn.SetColor(C.Red, Color3.new(1, 1, 1))
				if win.SetPill then
					win.SetPill(string.format("Sync · MON %d/%d", total, maxP), mcfg.dryRun and C.Gold or C.Grn)
				end
			else
				statusLbl.Set(string.format("PAUSED · %s", modeTxt), C.Mut)
				toggleBtn.SetText("Start Monitor")
				toggleBtn.SetColor(C.Grn, Color3.fromRGB(16, 20, 28))
				if win.SetPill then
					win.SetPill("BSS Sync", C.Sky)
				end
			end

			refreshPlayers()
			refreshBanned()

			if Lag then
				local snap = Lag.GetSnapshot()
				fLag:SetTitle(string.format("Server Health & Reset (%dms)", snap.pingMs))
				local lagCol = C.Mut
				if snap.isLagging then
					lagCol = C.Red
				elseif snap.pingMs >= ((mcfg.lagPingThreshold or 500) * 0.75) then
					lagCol = C.Gold
				end
				local extra = snap.isResetting and " · RESETTING" or (snap.isLagging and (" · LAG " .. tostring(snap.sustainedSec) .. "s") or "")
				lagLbl.Set(string.format("Ping: %dms · PhysFPS: %d · Up: %s%s", snap.pingMs, snap.physFps, snap.uptimeStr, extra), lagCol)
				local lagFlag = snap.autoResetOnLag and "ON" or "OFF"
				local upFlag = (snap.maxUptimeResetHours and snap.maxUptimeResetHours > 0) and (tostring(snap.maxUptimeResetHours) .. "h") or "OFF"
				autoLbl.Set(string.format("Auto-Reset: Lag %s · Uptime %s", lagFlag, upFlag), (snap.autoResetOnLag or (snap.maxUptimeResetHours and snap.maxUptimeResetHours > 0)) and C.Sky or C.Mut)
			end

			if G.Monitor and G.Monitor.Rejoin and type(G.Monitor.Rejoin.GetStatusLabel) == "function" then
				local rTxt = G.Monitor.Rejoin.GetStatusLabel()
				local rCol = mcfg.autoRejoin and C.Grn or C.Mut
				if G.Monitor.Rejoin.IsRejoining then
					rCol = C.Gold
				end
				rejoinLbl.Set(rTxt, rCol)
			end
		end)
		updating = false
	end

	UI.UpdateMonitor()
end

G.UI.MonitorTab = MonitorTab
return MonitorTab
