-- core/config.lua — Persistent per-account config stored in bss_sync_config.json.
local G = _G.BlueHiveSync
local U = G.Util
local UID = G.Account.UID
local CFG_FILE = G.Const.CFG_FILE

local cfg = {
	url = G.Const.DEFAULT_URL,
	keys = {},
	webhooks = {},
	autoEnabled = true,
	recordGraphs = true,
	sendDiscord = true,
	showMobileToggle = G.Env.isTouch,
}

local saved = U.readJson(CFG_FILE)
if saved then
	if type(saved.url) == "string" and U.trim(saved.url) ~= "" then
		cfg.url = U.trim(saved.url)
	end
	if type(saved.keys) == "table" then
		cfg.keys = saved.keys
	end
	if type(saved.webhooks) == "table" then
		cfg.webhooks = saved.webhooks
	end
	local boolKeys = { "autoEnabled", "recordGraphs", "sendDiscord", "showMobileToggle" }
	for i = 1, #boolKeys do
		local k = boolKeys[i]
		if type(saved[k]) == "boolean" then
			cfg[k] = saved[k]
		end
	end
end

G.Config = cfg

function G.SaveConfig()
	return U.writeJson(CFG_FILE, {
		url = U.trim(cfg.url),
		keys = cfg.keys,
		webhooks = cfg.webhooks,
		autoEnabled = cfg.autoEnabled == true,
		recordGraphs = cfg.recordGraphs == true,
		sendDiscord = cfg.sendDiscord == true,
		showMobileToggle = cfg.showMobileToggle == true,
	})
end

function G.GetKey()
	return U.trim((cfg.keys and cfg.keys[UID]) or "")
end

function G.GetWebhook()
	return U.trim((cfg.webhooks and cfg.webhooks[UID]) or "")
end

return cfg
