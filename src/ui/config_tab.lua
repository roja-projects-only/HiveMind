-- ui/config_tab.lua — Unified Config tab (API Key, Sync/UI toggles, Whitelist, Monitor & Lag rules).
local G = _G.BlueHiveSync
local U = G.Util
local ST = G.State
local cfg = G.Config
local UID = G.Account.UID
local Th = G.Theme
local C = Th.C
local ICO = Th.ICO
local Net = G.Network

local ConfigTab = {}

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
		Size = UDim2.new(1, 0, 0, height or 22),
	}, parent)
	Th.cr(row, 4)
	Th.mk("Frame", {
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 3, 1, 0),
	}, row)
	return row
end

function ConfigTab.build(win)
	local UI = G.UI
	local mcfg = cfg.monitor
	local needSet = (U.trim(cfg.url) == "" or G.GetKey() == "")

	UI.cfgTab = win.mkTab("Config", ICO.Set)
	UI.setTab = UI.cfgTab

	-- ── Left Column: Connection, Sync/UI Toggles, Whitelist ──────────────
	local fCn = UI.cfgTab.Folder("Dashboard Connection", false, true)
	UI.keyIn = fCn:TextBox("API Key (from Blue Hive)", G.GetKey(), function(v)
		local prev = G.GetKey()
		local clean = U.trim(v)
		cfg.apiKey = clean
		cfg.keys[UID] = clean
		G.SaveConfig()
		if clean ~= "" and clean ~= prev then
			if UI.stat then
				UI.stat.Set("API Key saved — click Send Hive Snapshot", C.Grn)
			end
			if UI.setupStat then
				UI.setupStat.Set("API Key saved — click Save & Sync Hive", C.Grn)
			end
			if G.Notify then
				G.Notify("API Key Saved", "Click Save & Sync Hive to link this account.", "ok")
			end
		end
	end, true)
	UI.connectBtn = fCn:Button("Save & Sync Hive", function()
		Net.doSync("manual")
	end, C.Gold)
	UI.setupStat = fCn:Label(needSet and "Paste your API Key above to connect." or "API Key saved — ready to sync.", needSet and C.Gold or C.Mut)

	local fSu = UI.cfgTab.Folder("Sync & UI", false, true)
	fSu:Switch("Auto Hourly Sync (1h)", cfg.autoEnabled, function(v)
		cfg.autoEnabled = v
		if v and ST.nextAt <= os.time() then
			ST.nextAt = os.time() + G.Const.SYNC_SEC
		end
		G.SaveConfig()
		pcall(G.SaveRuntimeState)
	end, "Sends hourly StatMonitor graph every 60m + hive snapshot every 4h or on change.")
	fSu:Switch("Record Hourly Graphs", cfg.recordGraphs, function(v)
		cfg.recordGraphs = v
		G.SaveConfig()
	end, "Samples honey, backpack %, 28 buffs & planters locally (read-only).")
	fSu:Switch("Show Mobile Toggle", cfg.showMobileToggle, function(v)
		cfg.showMobileToggle = v
		if win.MobileBtn then
			win.MobileBtn.Visible = v
		end
		G.SaveConfig()
	end, "Shows draggable floating toggle for Delta/mobile.")

	local fWl = UI.cfgTab.Folder("Whitelist", false, false)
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

	-- ── Right Column: Monitor Rules, Lag Settings & Platform ─────────────
	local fRules = UI.cfgTab.Folder("Monitor Rules", true, false)
	fRules:Switch("Auto-Start on Load", mcfg.autoStart, function(v)
		mcfg.autoStart = v
		G.SaveConfig()
	end, "Starts monitoring automatically when HiveMind loads.")
	fRules:Switch("Dry Run (Log Only)", mcfg.dryRun, function(v)
		mcfg.dryRun = v
		G.SaveConfig()
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
	end, "Logs violations without sending /kick or /ban commands.")
	fRules:Switch("Use /kick (off = /ban)", mcfg.useKick, function(v)
		mcfg.useKick = v
		G.SaveConfig()
		if UI.SyncMonitorLabels then
			UI.SyncMonitorLabels()
		end
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
	end, "Switches between /kick and /ban chat commands.")
	fRules:Switch("Ban on Rejoin", mcfg.banOnRejoin, function(v)
		mcfg.banOnRejoin = v
		G.SaveConfig()
	end, "Automatically /ban players who rejoin after being kicked.")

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

	local fLagCfg = UI.cfgTab.Folder("Lag & Reset Settings", true, false)
	fLagCfg:Switch("Lag Detector (3x Ping)", mcfg.lagDetectEnabled, function(v)
		mcfg.lagDetectEnabled = v
		G.SaveConfig()
		if UI.UpdateMonitor then UI.UpdateMonitor() end
	end, "Pings Discord 3 separate times when server lag stays above threshold.")
	fLagCfg:NumberInput("Max Ping (ms)", mcfg.lagPingThreshold, 100, 5000, false, function(n)
		mcfg.lagPingThreshold = n
		G.SaveConfig()
	end)
	fLagCfg:NumberInput("Min PhysFPS (0=off)", mcfg.lagFpsThreshold, 0, 55, false, function(n)
		mcfg.lagFpsThreshold = n
		G.SaveConfig()
	end)
	fLagCfg:NumberInput("Sustained Lag (s)", mcfg.lagDuration, 5, 120, false, function(n)
		mcfg.lagDuration = n
		G.SaveConfig()
	end)
	fLagCfg:NumberInput("Alert Cooldown (s)", mcfg.lagCooldown, 60, 3600, false, function(n)
		mcfg.lagCooldown = n
		G.SaveConfig()
	end)
	fLagCfg:Switch("Auto-Leave After Kick All", mcfg.autoLeaveOnReset, function(v)
		mcfg.autoLeaveOnReset = v
		G.SaveConfig()
		if UI.SyncMonitorLabels then
			UI.SyncMonitorLabels()
		end
	end, "Disconnects your client after kicking everyone so Roblox resets the VIP server.")
	fLagCfg:Switch("Announce Reset in Chat", mcfg.announceResetInChat, function(v)
		mcfg.announceResetInChat = v
		G.SaveConfig()
	end, "Warns players in chat before kicking everyone to reset the server.")
	fLagCfg:Switch("Auto-Reset on Sustained Lag", mcfg.autoResetOnLag, function(v)
		mcfg.autoResetOnLag = v
		G.SaveConfig()
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
	end, "Automatically runs Kick All & Reset 2s after the 3x lag alert burst.")
	fLagCfg:NumberInput("Max Uptime Reset (h, 0=off)", mcfg.maxUptimeResetHours, 0, 48, false, function(n)
		mcfg.maxUptimeResetHours = n
		G.SaveConfig()
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
	end)
	fLagCfg:TextBox("VIP Server ID (1-Tap Link)", mcfg.vipServerId, function(v)
		if v ~= "" and not string.match(v, "^%d+$") then
			if G.Notify then
				G.Notify("VIP Server ID", "Enter numbers only from the Configure URL.", "err")
			end
			return
		end
		mcfg.vipServerId = v
		G.SaveConfig()
	end, false)

	local fPlat = UI.cfgTab.Folder("Platform & Mobile", true, false)
	fPlat:CycleButton("Platform Mode", {
		{ display = "Auto", value = "auto" },
		{ display = "Mobile", value = "mobile" },
		{ display = "Desktop", value = "desktop" },
	}, mcfg.mobileMode, function(v)
		mcfg.mobileMode = v
		G.SaveConfig()
		if UI.UpdateMonitor then
			UI.UpdateMonitor()
		end
		if UI.UpdateDevInfo then
			pcall(UI.UpdateDevInfo)
		end
	end)
	fPlat:NumberInput("Mobile Re-Notify (s)", mcfg.mobileRenotifyInterval, 60, 3600, false, function(n)
		mcfg.mobileRenotifyInterval = n
		G.SaveConfig()
	end)
end

G.UI.ConfigTab = ConfigTab
return ConfigTab
