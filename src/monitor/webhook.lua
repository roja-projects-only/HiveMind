-- monitor/webhook.lua — Dedicated Discord webhook HTTP sender & embeds for VIP Server Monitor.
local G = _G.BlueHiveSync
local Env = G.Env
local U = G.Util

local Webhook = {}

Webhook.COLORS = {
	RED = 0xED4245,
	GREEN = 0x57F287,
	YELLOW = 0xFEE75C,
	ORANGE = 0xE67E22,
	BLUE = 0x5865F2,
	GOLD = 0xF1C40F,
	DARK = 0x2F3136,
}

local E = {
	alert = "🚨",
	ban = "🔨",
	banfail = "❌",
	banok = "✅",
	bee = "🐝",
	config = "⚙️",
	desktop = "🖥️",
	dryrun = "🧪",
	fail = "⛔",
	gifted = "⭐",
	hive = "🍯",
	join = "📥",
	leave = "📤",
	level = "📊",
	mobile = "📱",
	pass = "✅",
	players = "👥",
	start = "▶️",
	stop = "⏹️",
	timeout = "⏱️",
}

local function formatPlaytime(seconds)
	if not seconds then
		return "—"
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

function Webhook.Send(embeds, content)
	if not G.IsMonitorWebhookConfigured() then
		return false, "Monitor webhook disabled or URL not set"
	end
	if not Env.httpReq then
		return false, "Executor lacks request() API"
	end

	local url = U.trim(G.Config.monitor.webhookUrl)
	local data = {}
	if embeds ~= nil then
		local list = embeds
		if type(embeds) == "table" and (embeds.title or embeds.description) then
			list = { embeds }
		end
		local version = (G.Const and G.Const.VERSION) or "2.0.0"
		for i = 1, #list do
			local embed = list[i]
			embed.timestamp = embed.timestamp or os.date("!%Y-%m-%dT%H:%M:%SZ")
			if not embed.footer then
				embed.footer = { text = "HiveMind Monitor v" .. version .. " 🐝" }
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
	local embed = {
		title = E.join .. "  Player Joined",
		color = Webhook.COLORS.BLUE,
		description = string.format("**%s** joined the server.", playerName),
		fields = U.arr({
			{
				name = E.players .. " Players",
				value = string.format("`%d / %d`", playerCount, maxPlayers),
				inline = true,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendPlayerLeaveNotification(playerName, playerCount, maxPlayers, playtimeSeconds)
	local embed = {
		title = E.leave .. "  Player Left",
		color = Webhook.COLORS.DARK,
		description = string.format("**%s** left the server.", playerName),
		fields = U.arr({
			{
				name = E.players .. " Players",
				value = string.format("`%d / %d`", playerCount, maxPlayers),
				inline = true,
			},
			{
				name = "⏱️ Playtime",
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

	local title
	if m.dryRun then
		title = E.dryrun .. (isBan and "  DRY RUN — Would Ban" or "  DRY RUN — Would Kick")
	elseif isEsc then
		title = E.ban .. "  Player Banned (Rejoined)"
	elseif isBan then
		title = E.ban .. "  Player Banned"
	else
		title = E.ban .. "  Player Kicked"
	end

	local description
	if m.dryRun then
		description = string.format(
			">>> **%s** would be %s — DRY RUN active, no action taken.",
			playerName,
			isBan and "banned" or "kicked"
		)
	elseif isEsc then
		description = string.format(">>> **%s** rejoined after being kicked and was banned.", playerName)
	elseif isBan then
		description = string.format(">>> **%s** was banned for not meeting requirements.", playerName)
	else
		local suffix = m.banOnRejoin and " Next rejoin will `/ban`." or ""
		description = string.format(">>> **%s** was kicked for not meeting requirements.%s", playerName, suffix)
	end

	local fields = {}
	if hiveData then
		fields[#fields + 1] = {
			name = E.hive .. " Hive Stats",
			value = string.format(
				"```\n🐝 Bees: %d   ⭐ Gifted: %d\n📈 Avg Level: %.1f\n```",
				hiveData.totalBees or 0,
				hiveData.giftedCount or 0,
				hiveData.avgLevel or 0
			),
			inline = false,
		}
	end
	if checkResult then
		local pct = (checkResult.percentAtLevel or 0) * 100
		local reqPct = (m.requiredPercent or 0.80) * 100
		fields[#fields + 1] = {
			name = E.fail .. " Requirement",
			value = string.format("`%.0f%%` at LVL %d+ — needed `%.0f%%`", pct, m.minimumLevel or 17, reqPct),
			inline = false,
		}
	end

	local embed = {
		title = title,
		color = m.dryRun and Webhook.COLORS.YELLOW or Webhook.COLORS.RED,
		description = description,
	}
	if #fields > 0 then
		embed.fields = U.arr(fields)
	end
	return Webhook.Send(embed)
end

function Webhook.SendMobileBanNotification(playerName, hiveData, checkResult, forceBan)
	local m = G.Config.monitor
	local useBan = (forceBan == true) or (not m.useKick)
	local command = (useBan and "/ban " or "/kick ") .. playerName
	local isEsc = (forceBan == true)

	local desc = isEsc
		and string.format(">>> **%s** rejoined after kick, and auto-ban failed. Use the command below to ban manually.", playerName)
		or string.format(">>> Auto-removal failed for **%s**. Use the command below to remove manually.", playerName)

	local fields = {
		{
			name = E.mobile .. " Mobile — Tap to Copy",
			value = "`" .. command .. "`",
			inline = false,
		},
		{
			name = E.desktop .. " Desktop",
			value = "```\n" .. command .. "\n```",
			inline = false,
		},
	}

	if hiveData then
		fields[#fields + 1] = {
			name = E.hive .. " Hive Stats",
			value = string.format(
				"🐝 %d bees · ⭐ %d gifted · 📈 Avg LVL %.1f",
				hiveData.totalBees or 0,
				hiveData.giftedCount or 0,
				hiveData.avgLevel or 0
			),
			inline = false,
		}
	end
	if checkResult then
		local pct = (checkResult.percentAtLevel or 0) * 100
		local reqPct = (m.requiredPercent or 0.80) * 100
		fields[#fields + 1] = {
			name = E.fail .. " Requirement",
			value = string.format("`%.0f%%` at LVL %d+ — needed `%.0f%%`", pct, m.minimumLevel or 17, reqPct),
			inline = false,
		}
	end

	local embed = {
		title = m.dryRun and (E.dryrun .. "  DRY RUN — Would Need Manual Action") or (E.alert .. (isEsc and "  Action Required — Ban Player (Rejoined)" or "  Action Required — Remove Player")),
		color = m.dryRun and Webhook.COLORS.YELLOW or Webhook.COLORS.RED,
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
		title = E.start .. "  Monitor Started",
		color = Webhook.COLORS.GREEN,
		description = "HiveMind Monitor is now watching this server.",
		fields = U.arr({
			{
				name = E.config .. " Settings",
				value = string.format(
					"```\nMin Level    : LVL %d\nRequired     : %.0f%%\nInterval     : %ds\nGrace Period : %ds\nCommand      : %s\nBan Rejoin   : %s\nDry Run      : %s\nWhitelisted  : %d players\n```",
					m.minimumLevel or 17,
					(m.requiredPercent or 0.80) * 100,
					m.checkInterval or 30,
					m.gracePeriod or 20,
					m.useKick and "/kick" or "/ban",
					m.banOnRejoin and "Yes" or "No",
					m.dryRun and "Yes" or "No",
					#(m.whitelist or {})
				),
				inline = false,
			},
		}),
	}
	return Webhook.Send(embed)
end

function Webhook.SendStopNotification()
	local embed = {
		title = E.stop .. "  Monitor Stopped",
		color = Webhook.COLORS.RED,
		description = "Server monitoring has been stopped.",
	}
	return Webhook.Send(embed)
end

function Webhook.SendPlayerPassedNotification(playerName, hiveData, checkResult)
	local m = G.Config.monitor
	local embed = {
		title = E.pass .. "  Player OK",
		color = Webhook.COLORS.GREEN,
		description = string.format(
			"**%s** meets hive requirements.\n`%.0f%%` at LVL %d+ · `Avg LVL %.1f`",
			playerName,
			(checkResult and checkResult.percentAtLevel or 0) * 100,
			m.minimumLevel or 17,
			hiveData.avgLevel or 0
		),
	}
	return Webhook.Send(embed)
end

function Webhook.SendScanTimeoutNotification(playerName, elapsedSeconds)
	local embed = {
		title = E.timeout .. "  Scan Timeout — Player Kicked",
		color = Webhook.COLORS.ORANGE,
		description = string.format(
			"**%s** was kicked for having no hive data after %d seconds.",
			playerName,
			elapsedSeconds or 0
		),
	}
	return Webhook.Send(embed)
end

function Webhook.SendKickConfirmedNotification(playerName, elapsedSeconds, wasBan)
	local title = wasBan and (E.ban .. "  Scan Timeout — Player Banned") or (E.timeout .. "  Scan Timeout — Player Kicked")
	local desc = wasBan
		and string.format("**%s** was banned after repeated scan timeouts and has left the server.", playerName)
		or string.format("**%s** was kicked and has left the server.", playerName)
	local embed = {
		title = title,
		color = wasBan and Webhook.COLORS.RED or Webhook.COLORS.ORANGE,
		description = desc,
		fields = U.arr({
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
		title = E.banfail .. "  Ban Failed",
		color = Webhook.COLORS.ORANGE,
		description = string.format(
			">>> Could not remove **%s** after **%d** attempt%s.\nPlayer is still in the server.",
			playerName,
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
		title = E.banok .. "  Ban Confirmed",
		color = Webhook.COLORS.GREEN,
		description = string.format("**%s** has left the server.", playerName),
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

local function configureLinkField()
	local id = U.trim((G.Config and G.Config.monitor and G.Config.monitor.vipServerId) or "")
	if id ~= "" and string.match(id, "^%d+$") then
		return {
			name = "🔧 Quick Configure",
			value = "[Open Private Server Configure](https://www.roblox.com/private-server/configure/" .. id .. ")",
			inline = false,
		}
	end
	return nil
end

function Webhook.SendTestNotification()
	local embed = {
		title = "🧪 Monitor Webhook Test",
		color = Webhook.COLORS.GREEN,
		description = "HiveMind VIP Server Monitor webhook delivery is working!",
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
	local tag = isTest and "[TEST] " or ""
	local autoOn = (G.Config.monitor.autoResetOnLag == true)

	local desc = "Sustained server lag detected. Open **HiveMind → Monitor → Server Health & Reset** to kick everyone and reset the VIP server."
	if isTest then
		desc = "This is a test of the 3-ping server lag alert burst."
	elseif autoOn then
		desc = "Sustained server lag detected — **Auto-Reset is ON** and will kick everyone to refresh the VIP server."
	end

	local fields = {
		{ name = "Ping", value = string.format("`%d ms`", pingMs or 0), inline = true },
		{ name = "Physics FPS", value = string.format("`%d`", physFps or 0), inline = true },
		{ name = "Server Uptime", value = "`" .. tostring(uptimeStr or "—") .. "`", inline = true },
		{ name = E.players .. " Players", value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6), inline = true },
		{ name = "Sustained", value = isTest and "`Manual test`" or string.format("`%ds`", sustainedSec or 0), inline = true },
	}
	local linkField = configureLinkField()
	if linkField then
		fields[#fields + 1] = linkField
	end

	local embed = {
		title = E.alert .. (isTest and "  TEST — Server Lag Alert" or "  Server Lag Detected — Reset Recommended"),
		color = isTest and Webhook.COLORS.ORANGE or Webhook.COLORS.RED,
		description = desc,
		fields = U.arr(fields),
	}

	local ok1, msg1 = Webhook.Send(embed, mention .. "🚨 " .. tag .. string.format("Server lag detected! Ping: %dms (1/3)", pingMs or 0))
	Env.tWait(1.5)
	Webhook.Send(nil, mention .. "⚠️ " .. tag .. string.format("Server lagging — Ping: %dms · Uptime: %s (2/3)", pingMs or 0, tostring(uptimeStr or "—")))
	Env.tWait(1.5)
	Webhook.Send(nil, mention .. "⚠️ " .. tag .. "Lag notice — open HiveMind Monitor to Kick All & Reset VIP server! (3/3)")
	return ok1, msg1
end

function Webhook.SendServerResetNotification(targetCount, autoLeave, reasonText)
	local embed = {
		title = E.alert .. "  VIP Server Reset Started",
		color = Webhook.COLORS.ORANGE,
		description = string.format(
			"Kicking **%d** player(s) to reset the VIP server.%s",
			targetCount or 0,
			autoLeave and " Host will leave afterward." or " Host will stay in server."
		),
	}
	local fields = {}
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
	if #fields > 0 then
		embed.fields = U.arr(fields)
	end
	return Webhook.Send(embed)
end

function Webhook.SendServerResetCompleteNotification(remainingCount, autoLeave)
	local rem = remainingCount or 0
	local embed = {
		title = E.stop .. (autoLeave and "  VIP Server Reset — Leaving" or "  VIP Server Reset — Done"),
		color = (rem == 0) and Webhook.COLORS.GREEN or Webhook.COLORS.ORANGE,
		description = string.format(
			"Kick sweep finished with **%d** other player(s) remaining.%s",
			rem,
			autoLeave and " Host is disconnecting now to reset the server." or ""
		),
	}
	return Webhook.Send(embed)
end

G.Monitor.Webhook = Webhook
return Webhook
