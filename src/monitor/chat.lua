-- monitor/chat.lua — Unified TextChatService + ExperienceChat fallback sender (zero platform split).
local G = _G.BlueHiveSync
local CoreGui = G.Services.CoreGui
local Env = G.Env

local Chat = {}

local commandQueue = {}
local isProcessingQueue = false
local QUEUE_DELAY = 1
local lastModCmdAt = 0

local function getTextChatChannel()
	local ch = nil
	pcall(function()
		local tcs = game:GetService("TextChatService")
		if tcs and tcs.ChatVersion == Enum.ChatVersion.TextChatService then
			local channels = tcs:FindFirstChild("TextChannels")
			if channels then
				ch = channels:FindFirstChild("RBXGeneral")
				if not ch then
					local kids = channels:GetChildren()
					for i = 1, #kids do
						local k = kids[i]
						if k:IsA("TextChannel") then
							ch = k
							break
						end
					end
				end
			end
		end
	end)
	return ch
end

local function sendViaTextChatService(message)
	local channel = getTextChatChannel()
	if not channel then
		return false, "TextChatService unavailable"
	end

	local done = false
	local okSend = false
	local errMsg = nil

	Env.tSpawn(function()
		local ok, err = pcall(function()
			channel:SendAsync(message)
		end)
		okSend = ok
		errMsg = err
		done = true
	end)

	-- Registered TextChatCommands (like /kick or /ban) can sink SendAsync and leave it yielded;
	-- treat a 2.0s yield without error as sent so the queue never deadlocks.
	local waitStart = os.clock()
	while not done and (os.clock() - waitStart) < 2.0 do
		Env.tWait(0.05)
	end

	if not done then
		return true, "TextChatService (cmd)"
	end
	if okSend then
		return true, "TextChatService"
	end
	return false, tostring(errMsg or "SendAsync failed")
end

local function getChatInputBox()
	local chatInput = nil
	pcall(function()
		local expChat = CoreGui:FindFirstChild("ExperienceChat")
		if expChat then
			local descs = expChat:GetDescendants()
			for i = 1, #descs do
				local desc = descs[i]
				if desc:IsA("TextBox") and desc.Name == "TextBox" then
					chatInput = desc
					break
				end
			end
		end
	end)
	return chatInput
end

local function sendViaVirtualInput(message)
	local okVim, VirtualInputManager = pcall(function()
		return game:GetService("VirtualInputManager")
	end)
	if not okVim or not VirtualInputManager then
		return false, "VirtualInputManager unavailable"
	end

	local chatInput = getChatInputBox()
	if not chatInput or not chatInput.Visible then
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Slash, false, game)
			Env.tWait(0.05)
			VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Slash, false, game)
		end)
		Env.tWait(0.25)
		chatInput = getChatInputBox()
	end
	if not chatInput then
		return false, "Chat input not found"
	end

	local submitted = false
	local success, err = pcall(function()
		chatInput:CaptureFocus()
		Env.tWait(0.15)
		chatInput.Text = message
		Env.tWait(0.15)
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
		Env.tWait(0.05)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
		Env.tWait(0.15)

		-- Slash-command autocomplete guard: if "/" popup consumed the first Enter, confirm again.
		if chatInput.Text ~= "" then
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
			Env.tWait(0.05)
			VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
			pcall(function()
				chatInput:ReleaseFocus(true)
			end)
			Env.tWait(0.15)
		end

		if chatInput.Text == "" or chatInput.Text ~= message then
			submitted = true
		else
			chatInput.Text = ""
		end
	end)

	if not success then
		return false, tostring(err)
	end
	if submitted then
		return true, "ExperienceChat"
	end
	return false, "Chat box did not submit"
end

local function processQueue()
	if isProcessingQueue then
		return
	end
	isProcessingQueue = true

	while #commandQueue > 0 do
		local item = table.remove(commandQueue, 1)
		local success, methodOrErr = sendViaTextChatService(item.message)
		if not success then
			success, methodOrErr = sendViaVirtualInput(item.message)
		end
		if item.callback then
			item.callback(success, methodOrErr)
		end
		if #commandQueue > 0 then
			Env.tWait(QUEUE_DELAY)
		end
	end

	isProcessingQueue = false
end

local function copyToClipboard(message)
	if type(setclipboard) ~= "function" then
		return false, "setclipboard not available"
	end
	local success, err = pcall(function()
		setclipboard(message)
	end)
	return success, err
end

local function prefillChatInput(message)
	local chatInput = getChatInputBox()
	if not chatInput then
		return false, "Chat input not found"
	end
	local success, err = pcall(function()
		chatInput:CaptureFocus()
		Env.tWait(0.1)
		chatInput.Text = message
	end)
	return success, err
end

local function waitModCooldown()
	if lastModCmdAt > 0 then
		local cooldown = (G.Config and G.Config.monitor and G.Config.monitor.banCooldown) or 5
		local elapsed = os.clock() - lastModCmdAt
		local waitLeft = cooldown - elapsed
		if waitLeft > 0 then
			Env.tWait(waitLeft)
		end
	end
	lastModCmdAt = os.clock()
end

function Chat.SendMessage(message)
	local result = { done = false, success = false, info = nil }

	commandQueue[#commandQueue + 1] = {
		message = tostring(message or ""),
		callback = function(success, info)
			result.success = success
			result.info = info
			result.done = true
		end,
	}

	if not isProcessingQueue then
		Env.tSpawn(processQueue)
	end

	while not result.done do
		Env.tWait(0.05)
	end

	if result.success then
		return true, tostring(result.info or "TextChatService")
	end
	return false, "Send failed: " .. tostring(result.info)
end

function Chat.SendKickCommand(username)
	waitModCooldown()
	return Chat.SendMessage("/kick " .. tostring(username or ""))
end

function Chat.SendBanCommand(username)
	waitModCooldown()
	return Chat.SendMessage("/ban " .. tostring(username or ""))
end

function Chat.CopyKickCommand(username)
	return copyToClipboard("/kick " .. tostring(username or ""))
end

function Chat.CopyBanCommand(username)
	return copyToClipboard("/ban " .. tostring(username or ""))
end

function Chat.PrefillKickCommand(username)
	return prefillChatInput("/kick " .. tostring(username or ""))
end

function Chat.SendTestMessage()
	return Chat.SendMessage("HiveMind Monitor: Chat test!")
end

function Chat.IsAvailable()
	if getTextChatChannel() then
		return true, "TextChatService"
	end
	if getChatInputBox() then
		return true, "ExperienceChat"
	end
	return false, "Chat unavailable"
end

-- Thin compatibility stubs (platform split removed in v2.2.2)
function Chat.IsMobile()
	return false
end

function Chat.GetPlatform()
	return "Unified"
end

G.Monitor.Chat = Chat
return Chat
