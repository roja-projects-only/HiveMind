-- monitor/webhook.lua — Dedicated Discord webhook HTTP sender & zero-emoji embeds for VIP Server Monitor.
local G = _G.BlueHiveSync
local Env = G.Env
local U = G.Util
local LP = G.Account.LP

local Webhook = {}

-- Semantic palette aligned with Blue Hive / HiveMind DESIGN.md (keeps legacy aliases).
Webhook.COLORS = {
	RED = 0xED4245,
	ROSE = 0xF06870,
	GREEN = 0x3EC98F,
	AMBER = 0xF0A83A,
	ORANGE = 0xF0A83A,
	GOLD = 0xF5B942,
	YELLOW = 0xF5B942,
	SKY = 0x56B2FF,
	BLUE = 0x56B2FF,
	SLATE = 0x4B5563,
	DARK = 0x4B5563,
}

local function iconUrl(slug)
	local m = G.Config and G.Config.monitor
	local customBase = m and type(m.iconBaseUrl) == "string" and U.trim(m.iconBaseUrl) or ""
	local base = (customBase ~= "" and string.match(customBase, "^https://"))
		and customBase
		or ((G.Const and G.Const.ICON_BASE_URL) or "https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/assets/icons")
	base = string.gsub(base, "/+$", "")
	local ver = (G.Const and G.Const.ICON_VERSION) or "1"
	return base .. "/" .. slug .. ".png?v=" .. tostring(ver)
end

-- Uploaded custom Discord server emojis (always on, zero standard Unicode emojis).
local E = {
	players = "<:hm_players:1587730502897377433>",
	hive = "<:hm_hive:1587730486166560778>",
	req = "<:hm_req:1587730505590112257>",
	ping = "<:hm_ping:1587730500553015426>",
	fps = "<:hm_fps:1587730483201056828>",
	uptime = "<:hm_uptime:1587730514826236086>",
	mobile = "<:hm_mobile:1587730495737700423>",
	desktop = "<:hm_desktop:1587730524514942987>",
	link = "<:hm_link:1587730491191206049>",
	settings = "<:hm_settings:1587730509788745821>",
	check = "<:hm_check:1587730521482338395>",
}

local function emoji(key)
	local val = E[key]
	if val then
		return val .. " "
	end
	return ""
end

local function fieldTitle(label, emojiKey)
	return emoji(emojiKey) .. label
end

local function formatPlaytime(seconds)
	if not seconds then
		return "--"
	end
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	local s = seconds % 60
	if h > 0 then
		return string.format("%dh %dm %ds", h, m, s)
	elseif m > 0 then
		return string.format("%dm %ds", m, s)
	else
		return string.format("%ds", s)
	end
end

local function makeAuthor(label, iconSlug)
	return {
		name = label,
		icon_url = iconUrl(iconSlug),
	}
end

local function configureLinkField()
	local id = U.trim((G.Config and G.Config.monitor and G.Config.monitor.vipServerId) or "")
	if id ~= "" and string.match(id, "^%d+$") then
		return {
			name = fieldTitle("Private Server", "link"),
			value = "[Open Private Server Configure](https://www.roblox.com/private-server/configure/" .. id .. ")",
			inline = false,
		}
	end
	return nil
end

function Webhook.Send(embeds, content)
	if not G.IsMonitorWebhookConfigured() then
		return false, "Monitor webhook disabled or URL not set"
	end
	if not Env.httpReq then
		return false, "Executor lacks request() API"
	end

	local url = U.trim(G.Config.monitor.webhookUrl)
	local brandIcon = iconUrl("brand-hivemind")
	local data = {
		username = "HiveMind Monitor",
		avatar_url = brandIcon,
	}

	if embeds ~= nil then
		local list = embeds
		if type(embeds) == "table" and (embeds.title or embeds.description or embeds.author) then
			list = { embeds }
		end
		local version = (G.Const and G.Const.VERSION) or "2.2.3"
		local hostName = (LP and LP.Name) or "Host"
		for i = 1, #list do
			local embed = list[i]
			embed.timestamp = embed.timestamp or os.date("!%Y-%m-%dT%H:%M:%SZ")
			if not embed.footer then
				embed.footer = {
					text = "HiveMind Monitor v" .. version .. " · Host: " .. hostName,
					icon_url = brandIcon,
				}
			elseif embed.footer.icon_url == nil then
				embed.footer.icon_url = brandIcon
			end
		end
		data.embeds = U.arr(list)
	end
	if type(content) == "string" and content ~= "" then
		data.content = content
	end
	if data.embeds == nil and data.content == nil then
		return false, "Empty webhook payload"
	end

	local ok, res = pcall(Env.httpReq, {
		Url = url,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = U.enc(data),
	})

	if not ok then
		return false, tostring(res)
	end
	if type(res) == "table" then
		local code = tonumber(res.StatusCode or res.statusCode or res.Status or 0) or 0
		if code >= 400 then
			return false, "HTTP " .. tostring(code)
		end
	end
	return true, "Webhook sent"
end

function Webhook.SendPlayerJoinNotification(playerName, playerCount, maxPlayers)
	local m = G.Config.monitor
	local embed = {
		author = makeAuthor("PLAYER JOINED", "mon-join"),
		title = tostring(playerName),
		color = Webhook.COLORS.SKY,
		description = "Entered the VIP server and entered hive scan grace period.",
		fields = U.arr({
			{
				name = fieldTitle("Server", "players"),
				value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6),
				inline = true,
			},
			{
				name = fieldTitle("Grace Period", "uptime"),
				value = string.format("`%ds`", m.gracePeriod or 20),
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendPlayerLeaveNotification(playerName, playerCount, maxPlayers, playtimeSeconds)
	local embed = {
		author = makeAuthor("PLAYER LEFT", "mon-leave"),
		title = tostring(playerName),
		color = Webhook.COLORS.SLATE,
		description = "Disconnected from the VIP server.",
		fields = U.arr({
			{
				name = fieldTitle("Server", "players"),
				value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6),
				inline = true,
			},
			{
				name = fieldTitle("Session", "uptime"),
				value = "`" .. formatPlaytime(playtimeSeconds) .. "`",
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendBanNotification(playerName, hiveData, checkResult, useBan, escalated)
	local m = G.Config.monitor
	local isBan = (useBan == true) or (not m.useKick)
	local isEsc = (escalated == true)

	local authorLabel
	local authorIcon
	local color
	local description
	if m.dryRun then
		authorLabel = isBan and "DRY RUN · WOULD BAN" or "DRY RUN · WOULD KICK"
		authorIcon = "mon-dryrun"
		color = Webhook.COLORS.GOLD
		description = string.format(
			"Would **%s** this player for failing hive requirements. Dry Run is active — no command was sent.",
			isBan and "ban" or "kick"
		)
	elseif isEsc then
		authorLabel = "REJOIN BAN · ESCALATED"
		authorIcon = "mon-ban"
		color = Webhook.COLORS.RED
		description = "Rejoined after a previous kick and was escalated to `/ban`."
	elseif isBan then
		authorLabel = "PLAYER BANNED"
		authorIcon = "mon-ban"
		color = Webhook.COLORS.RED
		description = "Banned for not meeting VIP server hive requirements."
	else
		authorLabel = "PLAYER KICKED"
		authorIcon = "mon-kick"
		color = Webhook.COLORS.AMBER
		local suffix = m.banOnRejoin and " Rejoining will escalate to `/ban`." or ""
		description = "Kicked for not meeting VIP server hive requirements." .. suffix
	end

	local fields = {}
	if hiveData then
		fields[#fields + 1] = {
			name = fieldTitle("Bees", "hive"),
			value = string.format("`%d`", hiveData.totalBees or 0),
			inline = true,
		}
		fields[#fields + 1] = {
			name = "Gifted",
			value = string.format("`%d`", hiveData.giftedCount or 0),
			inline = true,
		}
		fields[#fields + 1] = {
			name = "Avg Level",
			value = string.format("`%.1f`", hiveData.avgLevel or 0),
			inline = true,
		}
	end
	if checkResult then
		local pct = (checkResult.percentAtLevel or 0) * 100
		local reqPct = (m.requiredPercent or 0.80) * 100
		fields[#fields + 1] = {
			name = fieldTitle("Requirement Check", "req"),
			value = string.format("`%.0f%%` at LVL %d+ — required `%.0f%%`", pct, m.minimumLevel or 17, reqPct),
			inline = false,
		}
	end

	local embed = {
		author = makeAuthor(authorLabel, authorIcon),
		title = tostring(playerName),
		color = color,
		description = description,
	}
	if #fields > 0 then
		embed.fields = U.arr(fields)
	end
	return Webhook.Send(embed)
end

function Webhook.SendLowestStatsKickNotification(playerName, hiveData, checkResult)
	local m = G.Config.monitor
	local fields = {}
	if hiveData then
		fields[#fields + 1] = {
			name = fieldTitle("Avg Level", "hive"),
			value = string.format("`%.1f`", hiveData.avgLevel or 0),
			inline = true,
		}
		fields[#fields + 1] = {
			name = "Bees",
			value = string.format("`%d`", hiveData.totalBees or 0),
			inline = true,
		}
		fields[#fields + 1] = {
			name = "Gifted",
			value = string.format("`%d`", hiveData.giftedCount or 0),
			inline = true,
		}
	end
	if checkResult then
		local pct = (checkResult.percentAtLevel or 0) * 100
		fields[#fields + 1] = {
			name = fieldTitle("Requirement Check", "req"),
			value = string.format("`%.0f%%` at LVL %d+", pct, m.minimumLevel or 17),
			inline = false,
		}
	end

	local embed = {
		author = makeAuthor("KICKED · LOWEST STATS", "mon-kick"),
		title = tostring(playerName),
		color = Webhook.COLORS.AMBER,
		description = "Removed via **Kick Lowest Stats** (no rejoin ban recorded).",
	}
	if #fields > 0 then
		embed.fields = U.arr(fields)
	end
	return Webhook.Send(embed)
end

function Webhook.SendMobileBanNotification(playerName, hiveData, checkResult, forceBan)
	local m = G.Config.monitor
	local useBan = (forceBan == true) or (not m.useKick)
	local command = (useBan and "/ban " or "/kick ") .. tostring(playerName)
	local isEsc = (forceBan == true)

	local desc = isEsc
		and string.format("**%s** rejoined after a kick and auto-ban failed. Run the command below manually.", tostring(playerName))
		or string.format("Auto-removal failed for **%s**. Run the command below manually.", tostring(playerName))

	local fields = {
		{
			name = fieldTitle("Mobile (Tap to Copy)", "mobile"),
			value = "`" .. command .. "`",
			inline = false,
		},
		{
			name = fieldTitle("Desktop (Copy Block)", "desktop"),
			value = "```\n" .. command .. "\n```",
			inline = false,
		},
	}

	if hiveData then
		fields[#fields + 1] = {
			name = fieldTitle("Hive Overview", "hive"),
			value = string.format(
				"`%d bees` · `%d gifted` · `Avg %.1f`",
				hiveData.totalBees or 0,
				hiveData.giftedCount or 0,
				hiveData.avgLevel or 0
			),
			inline = true,
		}
	end
	if checkResult then
		local pct = (checkResult.percentAtLevel or 0) * 100
		local reqPct = (m.requiredPercent or 0.80) * 100
		fields[#fields + 1] = {
			name = fieldTitle("Requirement", "req"),
			value = string.format("`%.0f%%` at LVL %d+ (need `%.0f%%`)", pct, m.minimumLevel or 17, reqPct),
			inline = true,
		}
	end

	local embed = {
		author = m.dryRun
			and makeAuthor("DRY RUN · MANUAL ACTION", "mon-dryrun")
			or makeAuthor("ACTION REQUIRED · MANUAL REMOVAL", "mon-alert"),
		title = isEsc
			and ("Ban " .. tostring(playerName) .. " (Rejoined)")
			or ("Remove " .. tostring(playerName)),
		color = m.dryRun and Webhook.COLORS.GOLD or Webhook.COLORS.RED,
		description = desc,
		fields = U.arr(fields),
	}

	local content = nil
	local uid = U.trim(m.discordUserId)
	if uid ~= "" then
		content = "<@" .. uid .. ">"
	end

	return Webhook.Send(embed, content)
end

function Webhook.SendStartNotification()
	local m = G.Config.monitor
	local embed = {
		author = makeAuthor("MONITOR ACTIVE", "mon-start"),
		title = "VIP Server Monitor Started",
		color = Webhook.COLORS.GREEN,
		description = "HiveMind is now scanning players against your configured hive rules.",
		fields = U.arr({
			{
				name = fieldTitle("Requirement", "req"),
				value = string.format("`LVL %d+` · `%.0f%% min`", m.minimumLevel or 17, (m.requiredPercent or 0.80) * 100),
				inline = true,
			},
			{
				name = fieldTitle("Enforcement", "settings"),
				value = string.format(
					"`%s` · Rejoin Ban: `%s`\nDry Run: `%s`",
					m.useKick and "/kick" or "/ban",
					m.banOnRejoin and "On" or "Off",
					m.dryRun and "On" or "Off"
				),
				inline = true,
			},
			{
				name = fieldTitle("Timing", "uptime"),
				value = string.format(
					"Scan `%ds` · Grace `%ds`\nTimeout `%ds`",
					m.checkInterval or 30,
					m.gracePeriod or 20,
					m.scanTimeout or 100
				),
				inline = true,
			},
			{
				name = fieldTitle("Whitelist", "players"),
				value = string.format("`%d player(s)`", #(m.whitelist or {})),
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendStopNotification()
	local embed = {
		author = makeAuthor("MONITOR PAUSED", "mon-stop"),
		title = "VIP Server Monitor Stopped",
		color = Webhook.COLORS.ROSE,
		description = "Automatic hive scans and enforcement have been paused.",
	}
	return Webhook.Send(embed)
end

function Webhook.SendPlayerPassedNotification(playerName, hiveData, checkResult)
	local m = G.Config.monitor
	local embed = {
		author = makeAuthor("HIVE VERIFIED", "mon-pass"),
		title = tostring(playerName),
		color = Webhook.COLORS.GREEN,
		description = emoji("check") .. "Meets all configured VIP server hive requirements.",
		fields = U.arr({
			{
				name = fieldTitle("Compliance", "req"),
				value = string.format("`%.0f%%` at LVL %d+", (checkResult and checkResult.percentAtLevel or 0) * 100, m.minimumLevel or 17),
				inline = true,
			},
			{
				name = fieldTitle("Avg Level", "hive"),
				value = string.format("`%.1f`", hiveData and hiveData.avgLevel or 0),
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendScanTimeoutNotification(playerName, elapsedSeconds)
	local embed = {
		author = makeAuthor("SCAN TIMEOUT", "mon-timeout"),
		title = tostring(playerName) .. " — Kicked",
		color = Webhook.COLORS.AMBER,
		description = "Removed because no hive data could be detected within the timeout window.",
		fields = U.arr({
			{
				name = "Reason",
				value = "`No hive data detected`",
				inline = true,
			},
			{
				name = "Missing For",
				value = string.format("`%ds`", elapsedSeconds or 0),
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendKickConfirmedNotification(playerName, elapsedSeconds, wasBan)
	local embed = {
		author = makeAuthor(
			"TIMEOUT REMOVAL CONFIRMED",
			wasBan and "mon-ban" or "mon-timeout"
		),
		title = tostring(playerName) .. " — Left Server",
		color = wasBan and Webhook.COLORS.RED or Webhook.COLORS.AMBER,
		description = wasBan
			and "Banned after repeated scan timeouts and confirmed disconnected."
			or "Kicked for scan timeout and confirmed disconnected.",
		fields = U.arr({
			{
				name = "Action",
				value = wasBan and "`/ban`" or "`/kick`",
				inline = true,
			},
			{
				name = "Reason",
				value = "`No hive data detected`",
				inline = true,
			},
			{
				name = "Missing For",
				value = elapsedSeconds and string.format("`%ds`", elapsedSeconds) or "`unknown`",
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendBanFailedNotification(playerName, reason, attempts)
	local count = attempts or 1
	local embed = {
		author = makeAuthor("REMOVAL FAILED", "mon-alert"),
		title = tostring(playerName) .. " — Still In Server",
		color = Webhook.COLORS.AMBER,
		description = string.format(
			"Could not remove player after **%d** attempt%s. Manual check recommended.",
			count,
			count > 1 and "s" or ""
		),
		fields = U.arr({
			{
				name = "Reason",
				value = "`" .. tostring(reason or "Unknown") .. "`",
				inline = true,
			},
			{
				name = "Attempts",
				value = "`" .. tostring(count) .. "`",
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendBanVerifiedNotification(playerName, reason, attempts)
	local embed = {
		author = makeAuthor("REMOVAL CONFIRMED", "mon-pass"),
		title = tostring(playerName) .. " — Left Server",
		color = Webhook.COLORS.GREEN,
		description = emoji("check") .. "Confirmed that the player is no longer in the server.",
		fields = U.arr({
			{
				name = "Reason",
				value = "`" .. tostring(reason or "Unknown") .. "`",
				inline = true,
			},
			{
				name = "Attempts",
				value = "`" .. tostring(attempts or 1) .. "`",
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendTestNotification()
	local embed = {
		author = makeAuthor("WEBHOOK TEST", "mon-test"),
		title = "Connection Verified",
		color = Webhook.COLORS.GREEN,
		description = emoji("check") .. "HiveMind VIP Server Monitor webhook delivery and custom icon rendering are active.",
	}
	local linkField = configureLinkField()
	if linkField then
		embed.fields = U.arr({ linkField })
	end
	return Webhook.Send(embed)
end

function Webhook.SendLagAlertBurst(pingMs, physFps, uptimeStr, sustainedSec, playerCount, maxPlayers, isTest)
	if not G.IsMonitorWebhookConfigured() then
		return false, "Monitor webhook not configured"
	end

	local uid = U.trim(G.Config.monitor.discordUserId)
	local mention = (uid ~= "") and ("<@" .. uid .. "> ") or ""
	local tag = isTest and "TEST · LAG ALERT" or "LAG ALERT"
	local autoOn = (G.Config.monitor.autoResetOnLag == true)

	local desc = "Sustained server lag detected. Open **HiveMind > Monitor > Server Health & Reset** to kick everyone and refresh the VIP server."
	if isTest then
		desc = "Manual test of the 3-ping server lag alert burst. No players were kicked."
	elseif autoOn then
		desc = "Sustained server lag detected — **Auto-Reset is ON** and will kick everyone to refresh the VIP server."
	end

	local fields = {
		{ name = fieldTitle("Ping", "ping"), value = string.format("`%d ms`", pingMs or 0), inline = true },
		{ name = fieldTitle("Physics FPS", "fps"), value = string.format("`%d`", physFps or 0), inline = true },
		{ name = fieldTitle("Server Uptime", "uptime"), value = "`" .. tostring(uptimeStr or "--") .. "`", inline = true },
		{ name = fieldTitle("Players", "players"), value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6), inline = true },
		{ name = "Sustained", value = isTest and "`Manual test`" or string.format("`%ds`", sustainedSec or 0), inline = true },
		{ name = "Auto-Reset", value = autoOn and "`Enabled`" or "`Off`", inline = true },
	}
	local linkField = configureLinkField()
	if linkField then
		fields[#fields + 1] = linkField
	end

	local embed = {
		author = makeAuthor(isTest and "TEST · SERVER LAG ALERT" or "SERVER LAG DETECTED", "mon-lag"),
		title = isTest
			and "Lag Alert Burst Preview"
			or (autoOn and "Auto-Reset Triggering" or "VIP Server Reset Recommended"),
		color = isTest and Webhook.COLORS.AMBER or Webhook.COLORS.RED,
		description = desc,
		fields = U.arr(fields),
	}

	local ok1, msg1 = Webhook.Send(
		embed,
		mention .. string.format("[%s 1/3] Sustained server lag — Ping: %dms (PhysFPS: %d)", tag, pingMs or 0, physFps or 0)
	)
	Env.tWait(1.5)
	Webhook.Send(
		nil,
		mention .. string.format("[%s 2/3] Server still lagging — Ping: %dms · Uptime: %s", tag, pingMs or 0, tostring(uptimeStr or "--"))
	)
	Env.tWait(1.5)
	Webhook.Send(
		nil,
		mention .. string.format("[%s 3/3] Open HiveMind > Monitor to Kick All & Reset VIP server.", tag)
	)
	return ok1, msg1
end

function Webhook.SendServerResetNotification(targetCount, autoLeave, reasonText)
	local fields = {
		{
			name = fieldTitle("Targets", "players"),
			value = string.format("`%d player(s)`", targetCount or 0),
			inline = true,
		},
		{
			name = "Host Action",
			value = autoLeave and "`Leave after sweep`" or "`Stay in server`",
			inline = true,
		},
	}
	if type(reasonText) == "string" and reasonText ~= "" then
		fields[#fields + 1] = {
			name = "Reason",
			value = "`" .. reasonText .. "`",
			inline = true,
		}
	end
	local linkField = configureLinkField()
	if linkField then
		fields[#fields + 1] = linkField
	end

	local embed = {
		author = makeAuthor("VIP SERVER RESET", "mon-reset"),
		title = "Kick Sweep Started",
		color = Webhook.COLORS.AMBER,
		description = "Temporarily removing non-host players to refresh the VIP server instance.",
		fields = U.arr(fields),
	}
	return Webhook.Send(embed)
end

function Webhook.SendServerResetCompleteNotification(remainingCount, autoLeave)
	local rem = remainingCount or 0
	local clean = (rem == 0)
	local embed = {
		author = makeAuthor("VIP SERVER RESET", clean and "mon-pass" or "mon-reset"),
		title = autoLeave and "Sweep Complete — Leaving" or "Sweep Complete",
		color = clean and Webhook.COLORS.GREEN or Webhook.COLORS.AMBER,
		description = autoLeave
			and "Kick sweep finished. Host is disconnecting now to complete the VIP server reset."
			or "Kick sweep finished. Host remains in the server.",
		fields = U.arr({
			{
				name = "Remaining",
				value = string.format("`%d other player(s)`", rem),
				inline = true,
			},
			{
				name = "Host Action",
				value = autoLeave and "`Disconnecting`" or "`Staying`",
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendDisconnectNotification(errText, errCode, willRejoin, fieldName, blessing)
	local codeNum = tonumber(errCode) or 0
	local isRejoin = (willRejoin == true)
	local authorLabel = isRejoin and "DISCONNECTED · REJOINING" or "DISCONNECTED"
	local authorIcon = isRejoin and "mon-reset" or "mon-alert"
	local color = isRejoin and Webhook.COLORS.AMBER or Webhook.COLORS.RED
	local uid = U.trim(G.Config.monitor.discordUserId)
	local mention = (not isRejoin and uid ~= "") and ("<@" .. uid .. "> ") or nil

	local fields = {
		{
			name = "Error",
			value = "`" .. tostring(errText or "Disconnected"):sub(1, 180) .. "`",
			inline = false,
		},
		{
			name = "Code",
			value = codeNum > 0 and string.format("`%d`", codeNum) or "`—`",
			inline = true,
		},
		{
			name = "Field",
			value = "`" .. tostring(fieldName or "Unknown") .. "`",
			inline = true,
		},
		{
			name = "Blessing",
			value = string.format("`x%d`", tonumber(blessing) or 0),
			inline = true,
		},
	}

	local embed = {
		author = makeAuthor(authorLabel, authorIcon),
		title = (LP and LP.Name) or "Host",
		color = color,
		description = isRejoin
			and "Connection lost. HiveMind is attempting to rejoin automatically."
			or "Connection lost. Auto-rejoin is paused or disabled.",
		fields = U.arr(fields),
	}
	return Webhook.Send(embed, mention)
end

function Webhook.SendRejoinSuccessNotification(downtimeSec, isPrivate, playerCount, maxPlayers)
	local targetLbl = isPrivate and "Private (VIP)" or "Public / Same"
	local embed = {
		author = makeAuthor("REJOIN COMPLETE", "mon-pass"),
		title = (LP and LP.Name) or "Host",
		color = Webhook.COLORS.GREEN,
		description = emoji("check") .. "Back in Bee Swarm Simulator with HiveMind active.",
		fields = U.arr({
			{
				name = "Server Type",
				value = "`" .. targetLbl .. "`",
				inline = true,
			},
			{
				name = fieldTitle("Downtime", "uptime"),
				value = "`" .. formatPlaytime(tonumber(downtimeSec) or 0) .. "`",
				inline = true,
			},
			{
				name = fieldTitle("Players", "players"),
				value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6),
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

G.Monitor.Webhook = Webhook
return Webhook
