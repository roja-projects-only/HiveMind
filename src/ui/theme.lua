-- ui/theme.lua — Elerium palette, verified Lucide icons, and safe Mouse+Touch UI helpers.
local G = _G.BlueHiveSync
local UIS = G.Services.UIS
local ST = G.State

local Theme = {
	C = {
		Acc = Color3.fromRGB(41, 74, 122),
		Bg = Color3.fromRGB(21, 22, 23),
		Tab = Color3.fromRGB(30, 30, 30),
		Fld = Color3.fromRGB(42, 42, 42),
		Obj = Color3.fromRGB(52, 53, 56),
		ObjL = Color3.fromRGB(65, 67, 71),
		Txt = Color3.fromRGB(237, 237, 237),
		Mut = Color3.fromRGB(185, 190, 198),
		Gold = Color3.fromRGB(245, 185, 66),
		Grn = Color3.fromRGB(62, 201, 143),
		Red = Color3.fromRGB(240, 104, 112),
		Sky = Color3.fromRGB(86, 178, 255),
		GrnBg = Color3.fromRGB(28, 46, 38),
		RedBg = Color3.fromRGB(52, 30, 34),
		GoldBg = Color3.fromRGB(50, 42, 26),
		SkyBg = Color3.fromRGB(28, 38, 52),
	},
	ICO = {
		Ind = "https://www.roblox.com/Thumbs/Asset.ashx?width=420&height=420&assetId=4731371541",
		Sync = "rbxassetid://10723415903",
		Hook = "rbxassetid://10723426722",
		Mon = "rbxassetid://10734951847",
		Set = "rbxassetid://10734950309",
		Log = "rbxassetid://10734982144",
		Rip = "rbxassetid://266543268",
		MBase = "rbxasset://textures/ui/TopBar/iconBase.png",
	},
	TW = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

function Theme.mk(cls, props, parent)
	local o = Instance.new(cls)
	if props then
		for k, v in pairs(props) do
			o[k] = v
		end
	end
	if parent then
		o.Parent = parent
	end
	return o
end

function Theme.cr(p, r)
	return Theme.mk("UICorner", { CornerRadius = UDim.new(0, r) }, p)
end

function Theme.pd(p, t, b, l, r)
	return Theme.mk("UIPadding", {
		PaddingTop = UDim.new(0, t or 0),
		PaddingBottom = UDim.new(0, b or 0),
		PaddingLeft = UDim.new(0, l or 0),
		PaddingRight = UDim.new(0, r or 0),
	}, p)
end

function Theme.ls(p, gap, dir)
	return Theme.mk("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, gap or 4),
		FillDirection = dir or Enum.FillDirection.Vertical,
	}, p)
end

function Theme.txt(par, t, sz, col, font, props)
	local p = {
		BackgroundTransparency = 1,
		Font = font or Enum.Font.GothamMedium,
		Text = t,
		TextColor3 = col or Theme.C.Txt,
		TextSize = sz or 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	return Theme.mk("TextLabel", p, par)
end

function Theme.drag(handle, target, onTap)
	local on = false
	local dIn = nil
	local sPos = nil
	local fPos = nil
	local moved = false

	handle.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			on = true
			moved = false
			dIn = i
			sPos = i.Position
			fPos = target.Position
			i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					if on and not moved and onTap then
						onTap()
					end
					on = false
				end
			end)
		end
	end)

	local conn = UIS.InputChanged:Connect(function(i)
		if on and (i.UserInputType == Enum.UserInputType.MouseMovement or i == dIn) then
			local d = i.Position - sPos
			if d.Magnitude > 5 then
				moved = true
			end
			if moved then
				target.Position = UDim2.new(
					fPos.X.Scale,
					fPos.X.Offset + d.X,
					fPos.Y.Scale,
					fPos.Y.Offset + d.Y
				)
			end
		end
	end)
	ST.conns[#ST.conns + 1] = conn
end

G.Theme = Theme
return Theme
