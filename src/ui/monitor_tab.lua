-- ui/monitor_tab.lua — Native Elerium Monitor tab for VIP private-server moderation.
local G = _G.BlueHiveSync
local Players = G.Services.Players
local LP = G.Account.LP
local U = G.Util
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
	local Logger = G.Monitor.Logger
	local Chat = G.Monitor.Chat
	local Hook = G.Monitor.Webhook
	local Lag = G.Monitor.Lag

	UI.monTab = win.mkTab("Monitor", ICO.Mon)

	-- ── Left Column: Live Status ─────────────────────────────────────────
	local fPlayers = UI.monTab.Folder("Live Players (0/" .. tostring(mcfg.maxPlayers or 6) .. ")", false, true)
	local statusLbl = fPlayers:Label("PAUSED · " .. Chat.GetPlatform() .. " · " .. (mcfg.useKick and "/kick" or "/ban"), C.Mut)
	local playerBox = fPlayers:Container()

	local fBanned = UI.monTab.Folder("Kicked / Banned", false, true)
	local bannedBox = fBanned:Container()

	local fLogs = UI.monTab.Folder("Recent Logs", false, false)
	local logBox = fLogs:Container()

	-- ── Right Column: Controls & Collapsible Settings ────────────────────
	local fCtrl = UI.monTab.Folder("Controls", true, true)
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

	fCtrl:Switch("Auto-Start on Load", mcfg.autoStart, function(v)
		mcfg.autoStart = v
		G.SaveConfig()
	end, "Starts monitoring automatically when HiveMind loads.")

	fCtrl:Switch("Dry Run (Log Only)", mcfg.dryRun, function(v)
		mcfg.dryRun = v
		G.SaveConfig()
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
	end, "Logs violations without sending /kick or /ban commands.")

	local manualBtn
	fCtrl:Switch("Use /kick (off = /ban)", mcfg.useKick, function(v)
		mcfg.useKick = v
		G.SaveConfig()
		if manualBtn then
			manualBtn.SetText(v and "Kick Player" or "Ban Player")
		end
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
	end, "Switches between /kick and /ban chat commands.")

	fCtrl:Switch("Ban on Rejoin", mcfg.banOnRejoin, function(v)
		mcfg.banOnRejoin = v
		G.SaveConfig()
	end, "Automatically /ban players who rejoin after being kicked.")

	local manualIn = fCtrl:TextBox("Player to kick/ban", "", nil, false)
	manualBtn = fCtrl:Button(mcfg.useKick and "Kick Player" or "Ban Player", function()
		local target = manualIn.Get()
		local ok, msg = Engine.ManualBan(target)
		if G.Notify then
			G.Notify("Manual Action", msg, ok and "warn" or "err")
		end
		if ok then
			manualIn.Set("")
		end
	end, C.Red)

	-- Collapsible: Lag Detector & Server Reset
	local fLag = UI.monTab.Folder("Lag & Reset (—)", true, false)
	local lagLbl = fLag:Label("Ping: — · PhysFPS: — · Up: —", C.Mut)
	fLag:Switch("Lag Detector (3x Ping)", mcfg.lagDetectEnabled, function(v)
		mcfg.lagDetectEnabled = v
		G.SaveConfig()
		if UI.UpdateMonitor then UI.UpdateMonitor() end
	end, "Pings Discord 3 separate times when server lag stays above threshold.")
	fLag:NumberInput("Max Ping (ms)", mcfg.lagPingThreshold, 100, 5000, false, function(n)
		mcfg.lagPingThreshold = n
		G.SaveConfig()
	end)
	fLag:NumberInput("Min PhysFPS (0=off)", mcfg.lagFpsThreshold, 0, 55, false, function(n)
		mcfg.lagFpsThreshold = n
		G.SaveConfig()
	end)
	fLag:NumberInput("Sustained Lag (s)", mcfg.lagDuration, 5, 120, false, function(n)
		mcfg.lagDuration = n
		G.SaveConfig()
	end)
	fLag:NumberInput("Alert Cooldown (s)", mcfg.lagCooldown, 60, 3600, false, function(n)
		mcfg.lagCooldown = n
		G.SaveConfig()
	end)
	fLag:Button("Test Lag Alert (3x)", function()
		local ok, msg = Lag.SendTestAlert()
		if G.Notify then
			G.Notify("Lag Alert Test", msg, ok and "ok" or "err")
		end
	end, C.Acc)

	local resetBtn
	local function defaultResetLabel()
		if mcfg.autoLeaveOnReset then
			return "Kick All & Reset Server"
		end
		return "Kick Everyone (No Leave)"
	end

	fLag:Switch("Auto-Leave After Kick All", mcfg.autoLeaveOnReset, function(v)
		mcfg.autoLeaveOnReset = v
		G.SaveConfig()
		if resetBtn then
			resetBtn.SetText(defaultResetLabel())
		end
	end, "Disconnects your client after kicking everyone so Roblox resets the VIP server.")
	fLag:Switch("Announce Reset in Chat", mcfg.announceResetInChat, function(v)
		mcfg.announceResetInChat = v
		G.SaveConfig()
	end, "Warns players in chat before kicking everyone to reset the server.")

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

	-- Collapsible: Requirements & Timing
	local fRules = UI.monTab.Folder("Requirements & Timing", true, false)
	fRules:NumberInput("Min Bee Level", mcfg.minimumLevel, 1, 23, false, function(n)
		mcfg.minimumLevel = n
		G.SaveConfig()
		if UI.UpdateMonitor then UI.UpdateMonitor() end
	end)
	fRules:NumberInput("Required %", math.floor((mcfg.requiredPercent or 0.80) * 100 + 0.5), 0, 100, false, function(n)
		mcfg.requiredPercent = n / 100
		G.SaveConfig()
		if UI.UpdateMonitor then UI.UpdateMonitor() end
	end)
	fRules:NumberInput("Min Bees", mcfg.minBeesRequired, 1, 50, false, function(n)
		mcfg.minBeesRequired = n
		G.SaveConfig()
		if UI.UpdateMonitor then UI.UpdateMonitor() end
	end)
	fRules:NumberInput("Max Players", mcfg.maxPlayers, 1, 6, false, function(n)
		mcfg.maxPlayers = n
		G.SaveConfig()
		if UI.UpdateMonitor then UI.UpdateMonitor() end
	end)
	fRules:NumberInput("Scan Interval (s)", mcfg.checkInterval, 1, 300, false, function(n)
		mcfg.checkInterval = n
		G.SaveConfig()
	end)
	fRules:NumberInput("Grace Period (s)", mcfg.gracePeriod, 0, 120, false, function(n)
		mcfg.gracePeriod = n
		G.SaveConfig()
		if UI.UpdateMonitor then UI.UpdateMonitor() end
	end)
	fRules:NumberInput("Scan Timeout (s)", mcfg.scanTimeout, 1, 300, false, function(n)
		mcfg.scanTimeout = n
		G.SaveConfig()
		if UI.UpdateMonitor then UI.UpdateMonitor() end
	end)
	fRules:NumberInput("Ban Cooldown (s)", mcfg.banCooldown, 1, 60, false, function(n)
		mcfg.banCooldown = n
		G.SaveConfig()
	end)

	-- Collapsible: Whitelist
	local fWl = UI.monTab.Folder("Whitelist", true, false)
	local wlIn = fWl:TextBox("Username", "", nil, false)
	local wlBox
	local function rebuildWhitelist()
		clearContainer(wlBox)
		local wl = mcfg.whitelist or {}
		if #wl == 0 then
			Th.txt(wlBox, "No whitelisted usernames.", 11, C.Mut, Enum.Font.Gotham, {
				Size = UDim2.new(1, 0, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Center,
			})
			return
		end
		for i = 1, #wl do
			local name = wl[i]
			local row = makeRow(wlBox, C.SkyBg, C.Sky, 22)
			Th.txt(row, name, 11, C.Txt, Enum.Font.GothamMedium, {
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.new(1, -34, 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			local rm = Th.mk("TextButton", {
				AutoButtonColor = false,
				BackgroundColor3 = C.Red,
				BorderSizePixel = 0,
				Font = Enum.Font.GothamBold,
				Text = "x",
				TextColor3 = Color3.new(1, 1, 1),
				TextSize = 11,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -4, 0.5, 0),
				Size = UDim2.fromOffset(18, 16),
			}, row)
			Th.cr(rm, 3)
			rm.Activated:Connect(function()
				G.RemoveFromWhitelist(name)
				rebuildWhitelist()
				if UI.UpdateMonitor then
					UI.UpdateMonitor()
				end
			end)
		end
	end

	fWl:Button("Add to Whitelist", function()
		local name = wlIn.Get()
		if G.AddToWhitelist(name) then
			wlIn.Set("")
			rebuildWhitelist()
			if UI.UpdateMonitor then
				UI.UpdateMonitor()
			end
			if G.Notify then
				G.Notify("Whitelist", "Added " .. name, "ok")
			end
		elseif G.Notify then
			G.Notify("Whitelist", "Enter a new username.", "warn")
		end
	end, C.Grn)
	wlBox = fWl:Container()
	rebuildWhitelist()

	-- Collapsible: Discord & Advanced
	local fDisc = UI.monTab.Folder("Discord & Advanced", true, false)
	fDisc:Switch("Monitor Notifications", mcfg.webhookEnabled, function(v)
		mcfg.webhookEnabled = v
		G.SaveConfig()
	end, "Sends join/leave/kick alerts to the separate Monitor webhook below.")

	local hookIn = fDisc:TextBox("Monitor Webhook URL", mcfg.webhookUrl, function(v)
		if v ~= "" and not string.match(v, "^https?://") then
			if G.Notify then
				G.Notify("Webhook URL", "URL must start with https://", "err")
			end
			return
		end
		mcfg.webhookUrl = v
		G.SaveConfig()
	end, true)

	local uidIn = fDisc:TextBox("Discord User ID", mcfg.discordUserId, function(v)
		if v ~= "" and not string.match(v, "^%d+$") then
			if G.Notify then
				G.Notify("Discord User ID", "Use numbers only for @mentions.", "err")
			end
			return
		end
		mcfg.discordUserId = v
		G.SaveConfig()
	end, false)

	fDisc:Button("Send Test Alert", function()
		mcfg.webhookUrl = U.trim(hookIn.Get())
		mcfg.discordUserId = U.trim(uidIn.Get())
		G.SaveConfig()
		local ok, msg = Hook.SendTestNotification()
		if G.Notify then
			G.Notify("Monitor Webhook", msg, ok and "ok" or "err")
		end
	end, C.Acc)

	fDisc:Button("Test Chat", function()
		local ok, msg = Chat.SendTestMessage()
		if G.Notify then
			G.Notify("Monitor Chat", ok and "Sent test message." or tostring(msg), ok and "ok" or "err")
		end
	end, C.ObjL)

	fDisc:CycleButton("Platform Mode", {
		{ display = "Auto", value = "auto" },
		{ display = "Mobile", value = "mobile" },
		{ display = "Desktop", value = "desktop" },
	}, mcfg.mobileMode, function(v)
		mcfg.mobileMode = v
		G.SaveConfig()
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
	end)

	fDisc:NumberInput("Mobile Re-Notify (s)", mcfg.mobileRenotifyInterval, 60, 3600, false, function(n)
		mcfg.mobileRenotifyInterval = n
		G.SaveConfig()
	end)

	fDisc:CycleButton("Log Level", {
		{ display = "DEBUG", value = "DEBUG" },
		{ display = "INFO", value = "INFO" },
		{ display = "WARN", value = "WARN" },
		{ display = "ERROR", value = "ERROR" },
		{ display = "CRITICAL", value = "CRITICAL" },
		{ display = "NONE", value = "NONE" },
	}, mcfg.logLevel, function(v)
		mcfg.logLevel = v
		Logger.SetLevel(v)
		G.SaveConfig()
	end)

	-- Clear logs button placed right under Recent Logs container
	fLogs:Button("Clear Logs", function()
		Logger.Clear()
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
	end, C.Obj)

	local function refreshLogs()
		clearContainer(logBox)
		local entries = Logger.GetRecent(8)
		if #entries == 0 then
			Th.txt(logBox, "No log entries yet.", 10.5, C.Mut, Enum.Font.Gotham, {
				Size = UDim2.new(1, 0, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Center,
			})
			return
		end
		for i = 1, #entries do
			local e = entries[i]
			local col = C.Mut
			if e.level >= 4 then
				col = C.Red
			elseif e.level == 3 then
				col = C.Gold
			elseif e.type == "Pass" or e.type == "Start" or e.type == "BanVerified" then
				col = C.Grn
			end
			Th.txt(logBox, string.format("[%s] %s", e.time, e.message), 10, col, Enum.Font.Gotham, {
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				Size = UDim2.new(1, 0, 0, 0),
			})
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
			local platTxt = Chat.GetPlatform()
			if running then
				statusLbl.Set(string.format("ACTIVE · %s · %s", platTxt, modeTxt), mcfg.dryRun and C.Gold or C.Grn)
				toggleBtn.SetText("Stop Monitor")
				toggleBtn.SetColor(C.Red, Color3.new(1, 1, 1))
				if win.SetPill then
					win.SetPill(string.format("Sync · MON %d/%d", total, maxP), mcfg.dryRun and C.Gold or C.Grn)
				end
			else
				statusLbl.Set(string.format("PAUSED · %s · %s", platTxt, modeTxt), C.Mut)
				toggleBtn.SetText("Start Monitor")
				toggleBtn.SetColor(C.Grn, Color3.fromRGB(16, 20, 28))
				if win.SetPill then
					win.SetPill("BSS Sync", C.Sky)
				end
			end

			refreshPlayers()
			refreshBanned()
			refreshLogs()

			if Lag then
				local snap = Lag.GetSnapshot()
				fLag:SetTitle(string.format("Lag & Reset (%dms)", snap.pingMs))
				local lagCol = C.Mut
				if snap.isLagging then
					lagCol = C.Red
				elseif snap.pingMs >= ((mcfg.lagPingThreshold or 500) * 0.75) then
					lagCol = C.Gold
				end
				local extra = snap.isResetting and " · RESETTING" or (snap.isLagging and (" · LAG " .. tostring(snap.sustainedSec) .. "s") or "")
				lagLbl.Set(string.format("Ping: %dms · PhysFPS: %d · Up: %s%s", snap.pingMs, snap.physFps, snap.uptimeStr, extra), lagCol)
			end
		end)
		updating = false
	end

	Logger.OnLog(function()
		Env.tSpawn(function()
			if UI.UpdateMonitor and G.State.alive then
				pcall(refreshLogs)
			end
		end)
	end)

	UI.UpdateMonitor()
end

G.UI.MonitorTab = MonitorTab
return MonitorTab
