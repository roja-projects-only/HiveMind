-- ui/tabs.lua — Builds Sync tab (hive-only send + live telemetry) and orchestrates all 5 tabs.
local G = _G.BlueHiveSync
local U = G.Util
local ST = G.State
local cfg = G.Config
local C = G.Theme.C
local ICO = G.Theme.ICO
local Net = G.Network

local Tabs = {}

function Tabs.build(win, buildMonitorTabFn, buildWebhooksTabFn, buildConfigTabFn, buildLogsTabFn)
	local UI = G.UI
	local needSet = (U.trim(cfg.url) == "" or G.GetKey() == "")

	-- ── Tab 1: Sync (Hive Snapshot + Live Telemetry) ─────────────────────
	UI.syncTab = win.mkTab("Sync", ICO.Sync)
	local fSt = UI.syncTab.Folder("Hive Sync", false)
	local initMsg = needSet and "Paste your API Key in Config" or "Ready to sync"
	local initCol = needSet and C.Gold or C.Grn
	UI.stat = fSt:Label(initMsg, initCol)
	UI.clk = fSt:Label("Last: " .. ST.lastSent .. "  ·  Next Graph: --:--:--", C.Mut)
	UI.gr = fSt:Label("Graph Buffer: 0m  ·  Waiting", C.Sky)
	UI.sendBtn = fSt:Button("Send Hive Snapshot", function()
		Net.doSync("manual")
	end, C.Gold)

	local fLv = UI.syncTab.Folder("Live Telemetry", true)
	UI.lF = fLv:Label("State: —", C.Txt)
	UI.lB = fLv:Label("Backpack: —", C.Txt)
	UI.lH = fLv:Label("Est. Honey/hr: —", C.Gold)
	UI.lBf = fLv:Label("Bless / Bloat / Tide: —", C.Sky)
	UI.lN = fLv:Label("Nectars: —", C.Mut)

	-- ── Tabs 2–5: Monitor · Webhooks · Config · Logs ─────────────────────
	if type(buildMonitorTabFn) == "function" then
		buildMonitorTabFn(win)
	end
	if type(buildWebhooksTabFn) == "function" then
		buildWebhooksTabFn(win)
	end
	if type(buildConfigTabFn) == "function" then
		buildConfigTabFn(win)
	end
	if type(buildLogsTabFn) == "function" then
		buildLogsTabFn(win)
	end

	if needSet then
		if UI.monTab and (G.IsMonitorWebhookConfigured() or (cfg.monitor and cfg.monitor.autoStart)) then
			UI.monTab.Select()
		elseif UI.cfgTab then
			UI.cfgTab.Select()
		end
	end

	UI.UpdateLabels = function()
		local nextStr = "Paused"
		if cfg.autoEnabled then
			nextStr = U.cd(ST.nextAt - os.time())
		end
		UI.clk.Set("Last: " .. ST.lastSent .. "  ·  Next Graph: " .. nextStr)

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

		UI.gr.Set(string.format("Graph Buffer: %dm  ·  %s  ·  %d%% bag", tm, tostring(Lv.field), Lv.bag))
		UI.lF.Set("State: " .. stTxt .. " (" .. tostring(Lv.field) .. ")")
		UI.lB.Set("Backpack: " .. tostring(Lv.bag) .. "%")
		local hphStr = "Collecting..."
		if Lv.estHph > 0 then
			hphStr = U.short(Lv.estHph)
		end
		UI.lH.Set("Est. Honey/hr: " .. hphStr)
		UI.lBf.Set(string.format("Bless x%d · Bloat x%.2f · Tide x%.2f", Lv.blessing, Lv.bloat, Lv.tide))
		UI.lN.Set(string.format("COM %d%% · MOT %d%% · SAT %d%% · REF %d%% · INV %d%%", Lv.n.com, Lv.n.mot, Lv.n.sat, Lv.n.ref, Lv.n.inv))

		if UI.UpdateDevInfo then
			pcall(UI.UpdateDevInfo)
		end
	end
end

return Tabs
