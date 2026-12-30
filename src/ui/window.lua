-- ui/window.lua — Elerium window frame, Lucide rail, mobile toggle, folders & controls.
local G = _G.BlueHiveSync
local TS = G.Services.TS
local UIS = G.Services.UIS
local TextService = G.Services.TextService
local LP = G.Account.LP
local BADGE = G.Account.BADGE
local U = G.Util
local Env = G.Env
local ST = G.State
local Th = G.Theme
local C = Th.C
local ICO = Th.ICO
local NotifyMod = G.Require("ui/notify")

local Win = {}

local function resolveGuiParent()
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then
			return h
		end
	end
	local okCore, core = pcall(function()
		return G.Services.CoreGui
	end)
	if okCore and core then
		return core
	end
	return LP:WaitForChild("PlayerGui")
end

function Win.create()
	local gPar = resolveGuiParent()
	local scr = Th.mk("ScreenGui", {
		Name = "BlueHiveSyncElerium",
		DisplayOrder = 10,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, gPar)
	pcall(function()
		scr.ScreenInsets = Enum.ScreenInsets.None
	end)

	local vp = scr.AbsoluteSize
	if vp.X < 100 then
		vp = Vector2.new(1280, 720)
	end
	local isDesk = vp.X >= 800 and vp.Y >= 480 and not Env.isTouch
	local W = isDesk and 560 or math.min(430, math.max(320, vp.X - 24))
	local H = isDesk and 330 or math.min(285, math.max(240, vp.Y - 60))

	local main = Th.mk("Frame", {
		Active = true,
		BackgroundColor3 = C.Bg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = UDim2.fromOffset(W, H),
		Position = UDim2.fromOffset(math.max(8, (vp.X - W) / 2), math.max(12, (vp.Y - H) / 2)),
	}, scr)
	Th.cr(main, 6)
	Th.mk("UIStroke", { Color = Color3.fromRGB(58, 62, 70), Thickness = 1, Transparency = 0.25 }, main)

	-- Title bar
	local tBar = Th.mk("Frame", { Active = true, BackgroundColor3 = C.Acc, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 26) }, main)
	Th.cr(tBar, 6)
	local tFix = Th.mk("Frame", { BackgroundColor3 = C.Acc, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -6), Size = UDim2.new(1, 0, 0, 6) }, tBar)
	Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Hook, ImageColor3 = C.Gold, Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(16, 16) }, tBar)
	Th.txt(tBar, "HiveMind  ·  " .. LP.Name, 13, Color3.new(1, 1, 1), Enum.Font.GothamBold, {
		Position = UDim2.fromOffset(29, 0),
		Size = UDim2.new(1, -92, 1, 0),
	})

	local pillText = "BSS Sync"
	local pw = Env.clamp(TextService:GetTextSize(pillText, 10, Enum.Font.GothamBold, Vector2.new(140, 20)).X + 12, 48, 140)
	local pillLbl = Th.txt(tBar, pillText, 10, Color3.fromRGB(16, 20, 28), Enum.Font.GothamBold, {
		BackgroundTransparency = 0.2,
		BackgroundColor3 = C.Sky,
		BorderSizePixel = 0,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -30, 0.5, 0),
		Size = UDim2.fromOffset(pw, 16),
	})
	Th.cr(pillLbl, 4)

	local function setPill(txt, bgCol)
		pcall(function()
			local s = tostring(txt or "")
			pillLbl.Text = s
			local nw = Env.clamp(TextService:GetTextSize(s, 10, Enum.Font.GothamBold, Vector2.new(160, 20)).X + 12, 48, 140)
			pillLbl.Size = UDim2.fromOffset(nw, 16)
			if bgCol then
				pillLbl.BackgroundColor3 = bgCol
			end
		end)
	end

	local colBtn = Th.mk("ImageButton", {
		BackgroundTransparency = 1,
		Image = ICO.Ind,
		Rotation = 90,
		Position = UDim2.new(1, -24, 0, 3),
		Size = UDim2.fromOffset(20, 20),
	}, tBar)
	Th.drag(tBar, main)

	local collapsed = false
	colBtn.Activated:Connect(function()
		collapsed = not collapsed
		local rot = 90
		local targetH = H
		if collapsed then
			rot = 180
			targetH = 26
		end
		TS:Create(colBtn, Th.TW, { Rotation = rot }):Play()
		TS:Create(main, Th.TW, { Size = UDim2.fromOffset(W, targetH) }):Play()
		tFix.Visible = not collapsed
	end)

	-- Tab rail
	local rail = Th.mk("Frame", { BackgroundColor3 = C.Tab, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 26), Size = UDim2.new(0, 90, 1, -26) }, main)
	local tabList = Th.mk("ScrollingFrame", {
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 0,
		Position = UDim2.fromOffset(5, 6),
		Size = UDim2.new(1, -10, 1, -12),
	}, rail)
	Th.ls(tabList, 4)

	-- Draggable floating mobile toggle
	local mBtn = Th.mk("ImageButton", {
		BackgroundTransparency = 1,
		Image = ICO.MBase,
		Position = UDim2.new(0.5, -22, 0, 14),
		Size = UDim2.fromOffset(44, 44),
		Visible = G.Config.showMobileToggle == true,
	}, scr)
	Th.cr(mBtn, 8)
	Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Hook, ImageColor3 = C.Sky, Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(26, 26) }, mBtn)
	Th.drag(mBtn, mBtn, function()
		main.Visible = not main.Visible
	end)

	NotifyMod.attach(scr)

	-- PC hotkey: `;` (Semicolon)
	ST.conns[#ST.conns + 1] = UIS.InputBegan:Connect(function(i)
		if ST.alive and i.KeyCode == Enum.KeyCode.Semicolon and not UIS:GetFocusedTextBox() then
			main.Visible = not main.Visible
		end
	end)

	local tabRecords = {}
	local function selTab(rec)
		for idx = 1, #tabRecords do
			local x = tabRecords[idx]
			local on = (x == rec)
			x.p.Visible = on
			if on then
				x.b.BackgroundTransparency = 0.08
				x.b.BackgroundColor3 = C.Acc
			else
				x.b.BackgroundTransparency = 0.94
				x.b.BackgroundColor3 = Color3.new(1, 1, 1)
			end
		end
	end

	local function mkTab(nm, ico)
		local b = Th.mk("TextButton", {
			AutoButtonColor = false,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.94,
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(1, 0, 0, 26),
		}, tabList)
		Th.cr(b, 4)
		Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ico, ImageColor3 = C.Txt, Position = UDim2.fromOffset(7, 6), Size = UDim2.fromOffset(14, 14) }, b)
		Th.txt(b, nm, 11.5, C.Txt, Enum.Font.GothamBold, { Position = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -28, 1, 0) })

		local pg = Th.mk("ScrollingFrame", {
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = C.ObjL,
			Position = UDim2.fromOffset(96, 32),
			Size = UDim2.new(1, -102, 1, -38),
			Visible = false,
		}, main)
		Th.pd(pg, 0, 8, 0, 4)

		local rc = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0) }, pg)
		local lc = rc
		local rCol = rc
		if isDesk then
			Th.ls(rc, 6, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Top
			lc = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(0.5, -3, 0, 0) }, rc)
			Th.ls(lc, 6)
			rCol = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(0.5, -3, 0, 0) }, rc)
			Th.ls(rCol, 6)
		else
			Th.ls(rc, 6)
		end

		local rec = { b = b, p = pg }
		tabRecords[#tabRecords + 1] = rec
		b.Activated:Connect(function()
			selTab(rec)
		end)
		if #tabRecords == 1 then
			selTab(rec)
		end

		return {
			Select = function()
				selTab(rec)
			end,
			Folder = function(ft, right, defaultOpen)
				local par = (right and isDesk) and rCol or lc
				local open = (defaultOpen ~= false)
				local fl = Th.mk("Frame", {
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundColor3 = C.Tab,
					BorderSizePixel = 0,
					ClipsDescendants = true,
					Size = UDim2.new(1, 0, 0, 24),
				}, par)
				Th.cr(fl, 5)
				local hd = Th.mk("TextButton", {
					AutoButtonColor = false,
					BackgroundColor3 = C.Fld,
					BorderSizePixel = 0,
					Text = "",
					Size = UDim2.new(1, 0, 0, 24),
				}, fl)
				Th.cr(hd, 5)
				local titleLbl = Th.txt(hd, ft, 12, C.Txt, Enum.Font.GothamBold, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -30, 1, 0) })
				local ind = Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Ind, Rotation = open and 90 or 180, Position = UDim2.new(1, -22, 0, 3), Size = UDim2.fromOffset(18, 18) }, hd)
				local bx = Th.mk("Frame", {
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(0, 24),
					Size = UDim2.new(1, 0, 0, 0),
					Visible = open,
				}, fl)
				Th.pd(bx, 8, 8, 9, 9)
				Th.ls(bx, 6)

				hd.Activated:Connect(function()
					open = not open
					bx.Visible = open
					local rot = 180
					if open then
						rot = 90
					end
					TS:Create(ind, Th.TW, { Rotation = rot }):Play()
				end)

				local api = {}

				function api:SetTitle(nt)
					pcall(function()
						titleLbl.Text = tostring(nt or "")
					end)
				end

				function api:Container()
					local c = Th.mk("Frame", {
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						Size = UDim2.new(1, 0, 0, 0),
					}, bx)
					Th.ls(c, 4)
					return c
				end

				function api:Label(t, col)
					local l = Th.txt(bx, tostring(t or ""), 11.5, col or C.Mut, Enum.Font.GothamMedium, {
						AutomaticSize = Enum.AutomaticSize.Y,
						TextWrapped = true,
						Size = UDim2.new(1, 0, 0, 0),
					})
					return {
						Set = function(nt, nc)
							pcall(function()
								l.Text = tostring(nt or "")
								if nc then
									l.TextColor3 = nc
								end
							end)
						end,
					}
				end

				function api:Button(lb, cb, col)
					local bg = col or C.Acc
					local fg = Color3.new(1, 1, 1)
					if col == C.Gold then
						fg = Color3.fromRGB(16, 20, 28)
					end
					local bt = Th.mk("TextButton", {
						AutoButtonColor = false,
						BackgroundColor3 = bg,
						BorderSizePixel = 0,
						ClipsDescendants = true,
						Font = Enum.Font.GothamBold,
						Text = lb,
						TextColor3 = fg,
						TextSize = 12,
						Size = UDim2.new(1, 0, 0, 24),
					}, bx)
					Th.cr(bt, 4)
					bt.Activated:Connect(function()
						local rp = Th.mk("ImageLabel", {
							BackgroundTransparency = 1,
							ImageTransparency = 0.55,
							Image = ICO.Rip,
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = UDim2.fromScale(0.5, 0.5),
							Size = UDim2.fromOffset(10, 10),
						}, bt)
						local sz = math.max(bt.AbsoluteSize.X, 80) * 1.4
						local tw = TS:Create(rp, TweenInfo.new(0.16), { Size = UDim2.fromOffset(sz, sz), ImageTransparency = 1 })
						tw.Completed:Once(function()
							rp:Destroy()
						end)
						tw:Play()
						if cb then
							Env.tSpawn(cb)
						end
					end)
					return {
						SetText = function(nt)
							pcall(function()
								bt.Text = nt
							end)
						end,
						SetColor = function(nbg, nfg)
							pcall(function()
								if nbg then
									bt.BackgroundColor3 = nbg
								end
								if nfg then
									bt.TextColor3 = nfg
								end
							end)
						end,
					}
				end

				function api:Switch(lb, val, chg, tip)
					local s = (val == true)
					local rw = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20) }, bx)
					local ck = Th.mk("TextButton", {
						AutoButtonColor = false,
						BackgroundColor3 = s and C.Acc or C.Obj,
						BorderSizePixel = 0,
						Font = Enum.Font.GothamBold,
						Text = s and "✓" or "",
						TextColor3 = Color3.new(1, 1, 1),
						TextSize = 12,
						Size = UDim2.fromOffset(18, 18),
						Position = UDim2.fromOffset(0, 1),
					}, rw)
					Th.cr(ck, 4)
					local rPad = tip and -45 or -25
					local tx = Th.mk("TextButton", {
						AutoButtonColor = false,
						BackgroundTransparency = 1,
						Font = Enum.Font.GothamMedium,
						Text = lb,
						TextColor3 = C.Txt,
						TextSize = 12,
						TextXAlignment = Enum.TextXAlignment.Left,
						Position = UDim2.fromOffset(25, 0),
						Size = UDim2.new(1, rPad, 1, 0),
					}, rw)
					if tip then
						local ib = Th.mk("ImageButton", {
							BackgroundTransparency = 1,
							Image = ICO.Sync,
							ImageTransparency = 0.4,
							Position = UDim2.new(1, -16, 0, 2),
							Size = UDim2.fromOffset(15, 15),
						}, rw)
						ib.Activated:Connect(function()
							if G.Notify then
								G.Notify(lb, tip, "info")
							end
						end)
					end
					local function tg()
						s = not s
						if s then
							ck.Text = "✓"
							TS:Create(ck, Th.TW, { BackgroundColor3 = C.Acc }):Play()
						else
							ck.Text = ""
							TS:Create(ck, Th.TW, { BackgroundColor3 = C.Obj }):Play()
						end
						if chg then
							chg(s)
						end
					end
					ck.Activated:Connect(tg)
					tx.Activated:Connect(tg)
				end

				function api:TextBox(ph, val, onSet, sec)
					local fr = Th.mk("Frame", { BackgroundColor3 = C.Obj, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 24) }, bx)
					Th.cr(fr, 4)
					local tb = Th.mk("TextBox", {
						BackgroundTransparency = 1,
						ClearTextOnFocus = false,
						Font = Enum.Font.GothamMedium,
						MultiLine = false,
						PlaceholderColor3 = C.Mut,
						PlaceholderText = ph,
						TextColor3 = C.Txt,
						TextSize = 11.5,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextXAlignment = Enum.TextXAlignment.Left,
						Position = UDim2.fromOffset(8, 0),
						Size = UDim2.new(1, -16, 1, 0),
					}, fr)
					local sv = U.trim(val or "")
					local function rn(ed)
						if ed then
							tb.Text = sv
						elseif sv == "" then
							tb.Text = ""
						elseif sec then
							tb.Text = ph .. ": " .. U.mask(sv)
						else
							tb.Text = ph .. ": " .. sv
						end
					end
					rn(false)
					tb.Focused:Connect(function()
						rn(true)
					end)
					tb.FocusLost:Connect(function()
						sv = U.trim(tb.Text)
						rn(false)
						if onSet then
							onSet(sv)
						end
					end)
					return {
						Get = function()
							local focused = false
							pcall(function()
								focused = tb:IsFocused()
							end)
							if focused then
								sv = U.trim(tb.Text)
							end
							return sv
						end,
						Set = function(nv)
							sv = U.trim(nv or "")
							rn(false)
						end,
					}
				end

				function api:NumberInput(lb, val, minVal, maxVal, isFloat, onSet)
					local rw = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22) }, bx)
					Th.txt(rw, lb, 11, C.Mut, Enum.Font.GothamMedium, {
						Size = UDim2.new(0.62, -4, 1, 0),
						TextTruncate = Enum.TextTruncate.AtEnd,
					})
					local fr = Th.mk("Frame", {
						BackgroundColor3 = C.Obj,
						BorderSizePixel = 0,
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, 0, 0.5, 0),
						Size = UDim2.new(0.36, 0, 0, 20),
					}, rw)
					Th.cr(fr, 4)

					local cur = tonumber(val) or minVal or 0
					local function fmt(n)
						if isFloat then
							return string.format("%.2f", n)
						end
						return tostring(math.floor(n + 0.5))
					end

					local tb = Th.mk("TextBox", {
						BackgroundTransparency = 1,
						ClearTextOnFocus = false,
						Font = Enum.Font.GothamBold,
						MultiLine = false,
						Text = fmt(cur),
						TextColor3 = C.Txt,
						TextSize = 11,
						TextXAlignment = Enum.TextXAlignment.Center,
						Size = UDim2.fromScale(1, 1),
					}, fr)

					tb.FocusLost:Connect(function()
						local n = tonumber(tb.Text)
						if not n or n ~= n then
							tb.Text = fmt(cur)
							return
						end
						if minVal ~= nil and n < minVal then
							n = minVal
						end
						if maxVal ~= nil and n > maxVal then
							n = maxVal
						end
						if not isFloat then
							n = math.floor(n + 0.5)
						end
						cur = n
						tb.Text = fmt(cur)
						if onSet then
							onSet(cur)
						end
					end)

					return {
						Get = function()
							return cur
						end,
						Set = function(nv)
							local n = tonumber(nv)
							if n and n == n then
								if minVal ~= nil and n < minVal then
									n = minVal
								end
								if maxVal ~= nil and n > maxVal then
									n = maxVal
								end
								if not isFloat then
									n = math.floor(n + 0.5)
								end
								cur = n
								pcall(function()
									tb.Text = fmt(cur)
								end)
							end
						end,
					}
				end

				function api:CycleButton(lb, options, currentVal, onChange)
					local rw = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22) }, bx)
					Th.txt(rw, lb, 11, C.Mut, Enum.Font.GothamMedium, {
						Size = UDim2.new(0.56, -4, 1, 0),
						TextTruncate = Enum.TextTruncate.AtEnd,
					})

					local idx = 1
					for i = 1, #options do
						if options[i].value == currentVal then
							idx = i
							break
						end
					end

					local bt = Th.mk("TextButton", {
						AutoButtonColor = false,
						BackgroundColor3 = C.ObjL,
						BorderSizePixel = 0,
						Font = Enum.Font.GothamBold,
						Text = tostring(options[idx].display),
						TextColor3 = C.Txt,
						TextSize = 10.5,
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, 0, 0.5, 0),
						Size = UDim2.new(0.42, 0, 0, 20),
					}, rw)
					Th.cr(bt, 4)

					bt.Activated:Connect(function()
						idx = (idx % #options) + 1
						local opt = options[idx]
						bt.Text = tostring(opt.display)
						if onChange then
							onChange(opt.value)
						end
					end)

					return {
						Set = function(val)
							for i = 1, #options do
								if options[i].value == val then
									idx = i
									pcall(function()
										bt.Text = tostring(options[i].display)
									end)
									break
								end
							end
						end,
					}
				end

				return api
			end,
		}
	end

	G.UI.Screen = scr
	G.UI.Main = main
	G.UI.MobileBtn = mBtn
	return { Screen = scr, MobileBtn = mBtn, mkTab = mkTab, SetPill = setPill }
end

return Win
