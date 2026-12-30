-- ui/webhooks_tab.lua — Unified Discord webhooks tab (StatMonitor Graph + VIP Monitor & Lag).
local G = _G.BlueHiveSync
local U = G.Util
local cfg = G.Config
local UID = G.Account.UID
local C = G.Theme.C
local ICO = G.Theme.ICO
local Net = G.Network

local WebhooksTab = {}

function WebhooksTab.build(win)
	local UI = G.UI
	local mcfg = cfg.monitor
	local Hook = G.Monitor.Webhook
	local Lag = G.Monitor.Lag

	UI.hookTab = win.mkTab("Webhooks", ICO.Hook)

	-- ── Left Column: StatMonitor Graph Webhook ───────────────────────────
	local fSm = UI.hookTab.Folder("StatMonitor Graph", false, true)
	fSm:Switch("Send Graph to Discord", cfg.sendDiscord, function(v)
		cfg.sendDiscord = v
		G.SaveConfig()
	end, "Posts StatMonitor PNG to your Discord webhook on each hourly sync.")
	UI.hookIn = fSm:TextBox("StatMonitor Webhook URL", G.GetWebhook(), function(v)
		if v ~= "" and not string.match(v, "^https?://") then
			if G.Notify then
				G.Notify("Webhook URL", "URL must start with https://", "err")
			end
			return
		end
		cfg.webhooks[UID] = v
		G.SaveConfig()
	end, true)
	UI.testBtn = fSm:Button("Send Test Graph", function()
		Net.doTest()
	end, C.Acc)
	UI.hStat = fSm:Label("Optional: saves locally per account on this device.", C.Mut)

	-- ── Right Column: VIP Monitor & Lag Webhook ──────────────────────────
	local fMn = UI.hookTab.Folder("VIP Monitor & Lag", true, true)
	fMn:Switch("Monitor Alerts", mcfg.webhookEnabled, function(v)
		mcfg.webhookEnabled = v
		G.SaveConfig()
	end, "Sends join/leave/kick and lag alerts to the Monitor webhook below.")

	local monHookIn = fMn:TextBox("Monitor Webhook URL", mcfg.webhookUrl, function(v)
		if v ~= "" and not string.match(v, "^https?://") then
			if G.Notify then
				G.Notify("Webhook URL", "URL must start with https://", "err")
			end
			return
		end
		mcfg.webhookUrl = v
		G.SaveConfig()
	end, true)

	local uidIn = fMn:TextBox("Discord User ID (@mention)", mcfg.discordUserId, function(v)
		if v ~= "" and not string.match(v, "^%d+$") then
			if G.Notify then
				G.Notify("Discord User ID", "Use numbers only for @mentions.", "err")
			end
			return
		end
		mcfg.discordUserId = v
		G.SaveConfig()
	end, false)

	fMn:Button("Send Test Alert", function()
		mcfg.webhookUrl = U.trim(monHookIn.Get())
		mcfg.discordUserId = U.trim(uidIn.Get())
		G.SaveConfig()
		local ok, msg = Hook.SendTestNotification()
		if G.Notify then
			G.Notify("Monitor Webhook", msg, ok and "ok" or "err")
		end
	end, C.Acc)

	fMn:Button("Test Lag Alert (3x)", function()
		mcfg.webhookUrl = U.trim(monHookIn.Get())
		mcfg.discordUserId = U.trim(uidIn.Get())
		G.SaveConfig()
		local ok, msg = Lag.SendTestAlert()
		if G.Notify then
			G.Notify("Lag Alert Test", msg, ok and "ok" or "err")
		end
	end, C.ObjL)
end

G.UI.WebhooksTab = WebhooksTab
return WebhooksTab
