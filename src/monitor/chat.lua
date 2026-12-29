-- monitor/chat.lua — 6-signal platform detector & serialized VirtualInputManager chat sender.
local G = _G.BlueHiveSync
local CoreGui = G.Services.CoreGui
local UIS = G.Services.UIS
local GuiService = G.Services.GuiService
local Env = G.Env

local Chat = {}

local commandQueue = {}
local isProcessingQueue = false
local QUEUE_DELAY = 1
local lastModCmdAt = 0

local function detectMobile()
	-- Signal 1: Touch + no keyboard
	local touch = UIS.TouchEnabled
	local keyboard = UIS.KeyboardEnabled
	if touch == true and keyboard == false then
		return true
	end
	if touch == false then
		return false
	end

	-- Signal 2: Console ten-foot interface
	local isTenFoot = false
	pcall(function()
		isTenFoot = GuiService.IsTenFootInterface
	end)
	if isTenFoot then
		return false
	end

	-- Signal 3: Viewport width heuristic
	local viewportX = nil
	pcall(function()
		local cam = workspace.CurrentCamera
		if cam then
			viewportX = cam.ViewportSize.X
		end
	end)
	if viewportX then
		if viewportX < 800 then
			return true
		end
		if viewportX > 1200 and keyboard ~= false then
			return false
		end
	end

	-- Signal 4: Mouse presence
	if UIS.MouseEnabled == true and touch ~= true then
		return false
	end

	-- Signal 5: Gyroscope (mobile devices)
	local hasGyro = false
	pcall(function()
		hasGyro = UIS.GyroscopeEnabled
	end)
	if hasGyro == true then
		return true
	end

	-- Signal 6: Gamepad-only console
	if UIS.GamepadEnabled == true and touch ~= true then
		return false
	end

	if touch == true then
		return true
	end
	return false
end

local isMobileDetected = detectMobile()

Env.tDelay(1, function()
	local recheck = detectMobile()
	if recheck ~= isMobileDetected then
		isMobileDetected = recheck
		if G.Monitor and G.Monitor.Logger then
			G.Monitor.Logger.Info("Platform re-detected: " .. (isMobileDetected and "Mobile" or "Desktop"))
		end
	end
end)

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
	local chatInput = getChatInputBox()
	if not chatInput then
		return false, "Chat input not found"
	end

	local okVim, VirtualInputManager = pcall(function()
		return game:GetService("VirtualInputManager")
	end)
	if not okVim or not VirtualInputManager then
		return false, "VirtualInputManager unavailable"
	end

	local success, err = pcall(function()
		chatInput:CaptureFocus()
		Env.tWait(0.2)
		chatInput.Text = message
		Env.tWait(0.2)
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
		Env.tWait(0.05)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
	end)

	return success, err
end

local function processQueue()
	if isProcessingQueue then
		return
	end
	isProcessingQueue = true

	while #commandQueue > 0 do
		local item = table.remove(commandQueue, 1)
		local success, err = sendViaVirtualInput(item.message)
		if item.callback then
			item.callback(success, err)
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
	local result = { done = false, success = false, err = nil }

	commandQueue[#commandQueue + 1] = {
		message = tostring(message or ""),
		callback = function(success, err)
			result.success = success
			result.err = err
			result.done = true
		end,
	}

	if not isProcessingQueue then
		Env.tSpawn(processQueue)
	end

	while not result.done do
		Env.tWait(0.1)
	end

	if result.success then
		return true, "VirtualInputManager"
	end
	return false, "Send failed: " .. tostring(result.err)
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
	if getChatInputBox() then
		return true, "CoreGui.ExperienceChat"
	end
	return false, "Chat input not found"
end

function Chat.IsMobile()
	local mode = G.Config and G.Config.monitor and G.Config.monitor.mobileMode or "auto"
	if mode == "mobile" then
		return true
	elseif mode == "desktop" then
		return false
	end
	return isMobileDetected
end

function Chat.GetPlatform()
	return Chat.IsMobile() and "Mobile" or "Desktop"
end

G.Monitor.Chat = Chat
return Chat
