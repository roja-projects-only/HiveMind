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

function Tabs.build(win, buildMonitorTabFn)
	local UI = G.UI
	local needSet = (U.trim(cfg.url) == "" or G.GetKey() == "")

	UI.syncTab = win.mkTab("Sync", ICO.Sync)
	local fSt = UI.syncTab.Folder("Status", false)
	local initMsg = needSet and "Paste your API Key in Setup" or "Ready to sync"
	local initCol = needSet and C.Gold or C.Grn
	UI.stat = fSt:Label(initMsg, initCol)
	UI.clk = fSt:Label("Last: " .. ST.lastSent .. "  ·  Next: --:--:--", C.Mut)
	UI.gr = fSt:Label("Graph: 0m  ·  Waiting", C.Sky)

	local fAc = UI.syncTab.Folder("Actions", true)
	UI.sendBtn = fAc:Button("Send Now", function()
		Net.doSync("manual")
	end, C.Gold)
	fAc:Switch("Auto Sync (1h)", cfg.autoEnabled, function(v)
		cfg.autoEnabled = v
		if v and ST.nextAt <= os.time() then
			ST.nextAt = os.time() + G.Const.SYNC_SEC
		end
		G.SaveConfig()
		pcall(G.SaveRuntimeState)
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
	UI.hStat = fHk:Label("Optional: saves locally per account on this device.", C.Mut)

	local fLv = UI.hookTab.Folder("Live Telemetry", true)
	UI.lF = fLv:Label("State: —", C.Txt)
	UI.lB = fLv:Label("Backpack: —", C.Txt)
	UI.lH = fLv:Label("Est. Honey/hr: —", C.Gold)
	UI.lBf = fLv:Label("Bless / Bloat / Tide: —", C.Sky)
	UI.lN = fLv:Label("Nectars: —", C.Mut)

	if type(buildMonitorTabFn) == "function" then
		buildMonitorTabFn(win)
	end

	UI.setTab = win.mkTab("Setup", ICO.Set)
	local fCn = UI.setTab.Folder("Dashboard Connection", false)
	UI.keyIn = fCn:TextBox("API Key (from Blue Hive)", G.GetKey(), function(v)
		local prev = G.GetKey()
		local clean = U.trim(v)
		cfg.apiKey = clean
		cfg.keys[UID] = clean
		G.SaveConfig()
		if clean ~= "" and clean ~= prev then
			if UI.stat then
				UI.stat.Set("API Key saved — click Send Now", C.Grn)
			end
			if UI.setupStat then
				UI.setupStat.Set("API Key saved — click Connect & Sync Now", C.Grn)
			end
			if G.Notify then
				G.Notify("API Key Saved", "Click Connect & Sync Now to link this account.", "ok")
			end
		end
	end, true)
	UI.connectBtn = fCn:Button("Connect & Sync Now", function()
		Net.doSync("manual")
	end, C.Gold)
	UI.setupStat = fCn:Label(needSet and "Paste your API Key above to connect." or "API Key saved — ready to sync.", needSet and C.Gold or C.Mut)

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
		if UI.monTab and (G.IsMonitorWebhookConfigured() or (cfg.monitor and cfg.monitor.autoStart)) then
			UI.monTab.Select()
		else
			UI.setTab.Select()
		end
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
