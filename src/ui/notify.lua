-- ui/notify.lua — Bottom-right Elerium toast notification stack with countdown bar.
local G = _G.BlueHiveSync
local TS = G.Services.TS
local Env = G.Env
local ST = G.State
local Th = G.Theme
local C = Th.C

local N = {}

function N.attach(screen)
	local box = Th.mk("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.fromOffset(265, 220),
	}, screen)
	local lay = Th.ls(box, 6)
	lay.VerticalAlignment = Enum.VerticalAlignment.Bottom

	local function notify(title, desc, kind)
		if not ST.alive then
			return
		end
		local palette = { ok = C.Grn, warn = C.Gold, err = C.Red, info = C.Sky }
		local ac = palette[kind] or C.Acc

		local card = Th.mk("Frame", {
			Active = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = C.Bg,
			BackgroundTransparency = 0.04,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 0),
		}, box)
		Th.cr(card, 8)
		Th.pd(card, 10, 10, 12, 12)
		Th.ls(card, 4)
		Th.mk("UIStroke", { Color = ac, Thickness = 1, Transparency = 0.45 }, card)

		local hdr = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16) }, card)
		Th.txt(hdr, tostring(title or "Blue Hive Sync"), 12, Color3.new(1, 1, 1), Enum.Font.GothamBold, {
			Size = UDim2.new(1, -20, 1, 0),
		})
		local cls = Th.mk("TextButton", {
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			Text = "x",
			TextColor3 = C.Mut,
			TextSize = 13,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(16, 16),
		}, hdr)

		Th.txt(card, tostring(desc or ""), 11, C.Mut, Enum.Font.Gotham, {
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			Size = UDim2.new(1, 0, 0, 0),
		})

		local bg = Th.mk("Frame", { BackgroundColor3 = C.Obj, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3) }, card)
		Th.cr(bg, 2)
		local fl = Th.mk("Frame", { BackgroundColor3 = ac, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, bg)
		Th.cr(fl, 2)

		local gone = false
		local function bye()
			if gone then
				return
			end
			gone = true
			pcall(function()
				card:Destroy()
			end)
		end
		cls.Activated:Connect(bye)
		TS:Create(fl, TweenInfo.new(3.8, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
		Env.tDelay(3.9, bye)
	end

	G.Notify = notify
	return notify
end

return N
