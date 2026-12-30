-- ui/logs_tab.lua — Unified Logs & Dev Diagnostics tab (Sync + Monitor logs + dev tools).
local G = _G.BlueHiveSync
local LP = G.Account.LP
local UID = G.Account.UID
local U = G.Util
local Env = G.Env
local Th = G.Theme
local C = Th.C
local ICO = Th.ICO
local Net = G.Network
local Tele = G.Telemetry

local LogsTab = {}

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

function LogsTab.build(win)
	local UI = G.UI
	local mcfg = G.Config.monitor
	local Logger = G.Monitor.Logger
	local Chat = G.Monitor.Chat

	UI.logsTab = win.mkTab("Logs", ICO.Log)

	-- ── Left Column: Unified Activity Logs ───────────────────────────────
	local fLogs = UI.logsTab.Folder("Activity Logs", false, true)
	fLogs:CycleButton("Log Level", {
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
	fLogs:Button("Clear Logs", function()
		Logger.Clear()
		if UI.UpdateLogs then
			UI.UpdateLogs()
		end
	end, C.Obj)
	local logBox = fLogs:Container()

	-- ── Right Column: Dev & Diagnostics ──────────────────────────────────
	local fDev = UI.logsTab.Folder("Dev & Diagnostics", true, true)
	local dVer = fDev:Label(string.format("v%s · %s (%s)", tostring(G.Const.VERSION), LP.Name, tostring(UID)), C.Txt)
	local _, initChat = Chat.IsAvailable()
	local dEnv = fDev:Label(string.format("%s · %s", U.exec(), tostring(initChat)), C.Mut)
	local dBuf = fDev:Label("Buffer: 0m · Next: --:--:--", C.Sky)

	fDev:Button("Save Local Hive .json", function()
		Net.doLocal()
	end, C.ObjL)
	fDev:Button("Reset Hour Buffer", function()
		Tele.resetBuf(false)
		if G.Notify then
			G.Notify("Hour Buffer Reset", "Started a fresh 60m window.", "info")
		end
		if UI.UpdateLabels then
			pcall(UI.UpdateLabels)
		end
	end, C.Obj)
	fDev:Button("Test Chat", function()
		local ok, msg = Chat.SendTestMessage()
		if G.Notify then
			G.Notify("Monitor Chat", ok and ("Sent via " .. tostring(msg)) or tostring(msg), ok and "ok" or "err")
		end
	end, C.ObjL)

	UI.UpdateLogs = function()
		clearContainer(logBox)
		local entries = Logger.GetRecent(14)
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
			elseif e.type == "Sync" then
				col = C.Sky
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

	UI.UpdateDevInfo = function()
		pcall(function()
			dVer.Set(string.format("v%s · %s (%s)", tostring(G.Const.VERSION), LP.Name, tostring(UID)))
			local _, chatMode = Chat.IsAvailable()
			dEnv.Set(string.format("%s · %s", U.exec(), tostring(chatMode)))
			local tm = 0
			if G.Buffer and G.Buffer.windowStart then
				tm = math.floor(math.max(0, os.time() - G.Buffer.windowStart) / 60)
			end
			local nextStr = G.Config.autoEnabled and U.cd(G.State.nextAt - os.time()) or "Paused"
			dBuf.Set(string.format("Buffer: %dm · Next: %s", tm, nextStr))
		end)
	end

	Logger.OnLog(function()
		Env.tSpawn(function()
			if UI.UpdateLogs and G.State.alive then
				pcall(UI.UpdateLogs)
			end
		end)
	end)

	UI.UpdateLogs()
	UI.UpdateDevInfo()
end

G.UI.LogsTab = LogsTab
return LogsTab
