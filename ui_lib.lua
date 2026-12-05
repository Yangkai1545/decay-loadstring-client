--!nonstrict
--[[
	decay client -- UI library
	Fusion 0.3 (scoped API), matte dark / iOS-style window (B2 + C3 + S1 + T1 + O1).

	Public API
		Library:CreateWindow(opts) -> Window
		Window:AddTab(opts)        -> Tab
		Window:Toggle()            show/hide (slide + fade)
		Window:Destroy()           full cleanup (scope, connections, GUI)
		Tab:AddToggle(opts)        -> { Set(v), Get(), State }
		Tab:AddSlider(opts)        -> { Set(n), Get(), State }
		Tab:AddAccordion(opts)     -> { Set(v), Get(), State }
		Tab:AddButton(opts)

	Notes
		Fusion 0.3 removed `Value:get()`; reads go through `Fusion.peek`.
		Icons are Lucide Roblox asset IDs in ICONS (verified against the Roblox
		thumbnails API, pure white artwork so ImageColor3 tints them).
]]

local CONFIG = {
	FUSION_URL = "https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/fusion-0.3-bundle.lua",
}

local Fusion = loadstring(game:HttpGet(CONFIG.FUSION_URL))()
if type(Fusion) ~= "table" or type(Fusion.version) ~= "table" then
	error("[decay client] Fusion failed to load from " .. CONFIG.FUSION_URL, 0)
end

local peek = Fusion.peek
local UIS = game:GetService("UserInputService")

local THEME = {
	WindowBg = Color3.fromHex("#121214"),
	PanelBg = Color3.fromHex("#1A1A1D"),
	CardBg = Color3.fromHex("#252529"),
	CardHover = Color3.fromHex("#2F2F35"),
	CardPressed = Color3.fromHex("#1F1F23"),
	CardOff = Color3.fromHex("#3A3A3F"),
	TextPrimary = Color3.fromHex("#F5F5F7"),
	TextMuted = Color3.fromHex("#8E8E93"),
	AccentBlue = Color3.fromHex("#0A84FF"),
	AccentGreen = Color3.fromHex("#34C759"),
	AccentRed = Color3.fromHex("#FF453A"),
	Stroke = Color3.fromHex("#FFFFFF"),
}

-- Lucide icons. Every ID below was checked against
-- https://thumbnails.roblox.com/v1/assets?assetIds=... (state = Completed) and the
-- artwork is pure white, so ImageColor3 tinting works.
-- Source mapping: https://github.com/Footagesus/Icons (lucide/dist/Icons.lua).
local ICONS = {
	Window = "rbxassetid://134242818164054", -- crosshair
	Minimize = "rbxassetid://118026365011536", -- minus
	Expand = "rbxassetid://73085922906397", -- maximize-2
	Close = "rbxassetid://110786993356448", -- x
	Chevron = "rbxassetid://134243273101015", -- chevron-down
	SliderRight = "rbxassetid://92473583511724", -- chevron-right
	Eye = "rbxassetid://100033680381365", -- eye
	Crosshair = "rbxassetid://134242818164054", -- crosshair
	Sun = "rbxassetid://110150589884127", -- sun
	User = "rbxassetid://81589895647169", -- user
	Box = "rbxassetid://101768155599700", -- box
	Map = "rbxassetid://95107167260947", -- map
	Gauge = "rbxassetid://110273524101447", -- gauge
	Target = "rbxassetid://87563802520297", -- target
	Settings = "rbxassetid://80758916183665", -- settings
	Activity = "rbxassetid://94212016861936", -- activity
	Skull = "rbxassetid://137726256442333", -- skull
	Zap = "rbxassetid://130551565616516", -- zap
}

local ANIM = {
	Open = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Hover = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Press = TweenInfo.new(0.12, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Tab = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Control = TweenInfo.new(0.20, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
}

local FONT_BOLD = Enum.Font.BuilderSansBold
local FONT_MEDIUM = Enum.Font.BuilderSansMedium
local FONT_REGULAR = Enum.Font.BuilderSans

local Library = {}
Library.__index = Library

-- ---------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------

local function addCorner(scope, parent, radius)
	return scope:New("UICorner")({
		CornerRadius = UDim.new(0, radius),
		Parent = parent,
	})
end

local function addStroke(scope, parent, transparency, thickness)
	return scope:New("UIStroke")({
		Color = THEME.Stroke,
		Transparency = transparency or 0.9,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

local function resolveIcon(name)
	if ICONS[name] then
		return ICONS[name]
	end
	if type(name) == "string" and name:match("^rbxassetid://%d+$") then
		return name
	end
	return ""
end

local function addText(scope, parent, props)
	local label = scope:New("TextLabel")({
		Name = props.Name or "Label",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Rotation = props.Rotation or 0,
		Font = props.Font or FONT_MEDIUM,
		Text = props.Text or "",
		TextColor3 = props.TextColor3 or THEME.TextPrimary,
		TextSize = props.TextSize or 14,
		TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left,
		TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = props.Size or UDim2.new(1, 0, 1, 0),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.new(),
		RichText = props.RichText or false,
		Parent = parent,
	})
	return label
end

local function addIcon(scope, parent, props)
	return scope:New("ImageLabel")({
		Name = props.Name or "Icon",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Image = resolveIcon(props.Icon),
		ImageColor3 = props.ImageColor3 or THEME.TextPrimary,
		ImageTransparency = props.ImageTransparency or 0,
		ScaleType = props.ScaleType or Enum.ScaleType.Fit,
		Rotation = props.Rotation or 0,
		Size = props.Size or UDim2.fromOffset(14, 14),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.new(),
		Parent = parent,
	})
end

local function track(scope, connection)
	table.insert(scope, connection)
	return connection
end

local function makeDraggable(scope, frame, handle)
	local dragging = false
	local dragStart = Vector2.new()
	local startPos = UDim2.new()

	track(scope, handle.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
		end
	end))

	track(scope, UIS.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local delta = input.Position - dragStart
		frame.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end))

	track(scope, UIS.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end))
end

-- ---------------------------------------------------------------------------
-- window
-- ---------------------------------------------------------------------------

local Window = {}
Window.__index = Window

local Tab = {}
Tab.__index = Tab

function Library:CreateWindow(opts)
	opts = opts or {}
	local scope = Fusion.scoped(Fusion)
	local title = opts.Title or "decay client"
	local subtitle = opts.Subtitle or ""

	local width, height = 560, 420
	local openGoal = scope:Value(1)
	local openAmt = scope:Tween(openGoal, ANIM.Open)
	local sizeGoal = scope:Value(UDim2.fromOffset(width, height))
	local size = scope:Tween(sizeGoal, ANIM.Tab)
	local expanded = false

	local position = scope:Computed(function(use)
		local offset = (1 - use(openAmt)) * 28
		return UDim2.new(0.5, 0, 0.5, offset)
	end)

	local gui = opts.Parent
	local ownsGui = false
	if gui == nil then
		gui = scope:New("ScreenGui")({
			Name = "decayclient",
			ResetOnSpawn = false,
			IgnoreGuiInset = true,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
			DisplayOrder = 10,
		})
		ownsGui = true
	end

	local root = scope:New("Frame")({
		Name = title,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = size,
		BackgroundColor3 = THEME.WindowBg,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Visible = scope:Computed(function(use)
			return use(openAmt) > 0.01
		end),
		Parent = gui,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 16) }),
			scope:New("UIStroke")({
				Color = THEME.Stroke,
				Transparency = 0.9,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			scope:New("UIScale")({ Scale = 1 }),
		},
	})

	-- header ------------------------------------------------------------------
	local header = scope:New("Frame")({
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = root,
	})

	local badge = scope:New("Frame")({
		Name = "IconBadge",
		Position = UDim2.fromOffset(16, 15),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = THEME.AccentBlue,
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		Parent = header,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 7) }),
		},
	})

	addIcon(scope, badge, {
		Icon = "Window",
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ImageColor3 = THEME.AccentBlue,
	})

	addText(scope, header, {
		Text = title,
		Font = FONT_BOLD,
		TextSize = 17,
		Position = UDim2.fromOffset(50, 11),
		Size = UDim2.new(1, -220, 0, 20),
	})

	addText(scope, header, {
		Text = subtitle,
		Font = FONT_REGULAR,
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		Position = UDim2.fromOffset(50, 29),
		Size = UDim2.new(1, -220, 0, 16),
	})

	local controls = {
		{ Icon = "Minimize", Size = 12, Action = "minimize" },
		{ Icon = "Expand", Size = 11, Action = "expand" },
		{ Icon = "Close", Size = 11, Action = "close" },
	}

	local controlFrames = {}
	local controlIcons = {}
	for index, control in ipairs(controls) do
		local hoverGoal = scope:Value(1)
		local hoverTween = scope:Tween(hoverGoal, ANIM.Hover)
		local button = scope:New("TextButton")({
			Name = "Control" .. index,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -16 - (index - 1) * 26, 0, 27),
			Size = UDim2.fromOffset(22, 22),
			BackgroundColor3 = THEME.CardBg,
			BackgroundTransparency = hoverTween,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Text = "",
			Parent = header,
			[scope.Children] = {
				scope:New("UICorner")({ CornerRadius = UDim.new(0, 6) }),
			},
			[scope.OnEvent("MouseEnter")] = function()
				hoverGoal:set(0.1)
				if controlIcons[index] then
					controlIcons[index].ImageColor3 = THEME.TextPrimary
				end
			end,
			[scope.OnEvent("MouseLeave")] = function()
				hoverGoal:set(1)
				if controlIcons[index] then
					controlIcons[index].ImageColor3 = THEME.TextMuted
				end
			end,
		})
		controlIcons[index] = addIcon(scope, button, {
			Icon = control.Icon,
			Size = UDim2.fromOffset(control.Size, control.Size),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ImageColor3 = THEME.TextMuted,
		})
		controlFrames[index] = button
	end

	-- tabs --------------------------------------------------------------------
	local tabsRow = scope:New("Frame")({
		Name = "Tabs",
		Position = UDim2.fromOffset(14, 58),
		Size = UDim2.new(1, -28, 0, 32),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = root,
		[scope.Children] = {
			scope:New("UIListLayout")({
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
		},
	})

	-- content panel -----------------------------------------------------------
	local panel = scope:New("Frame")({
		Name = "Panel",
		Position = UDim2.fromOffset(14, 96),
		Size = UDim2.new(1, -28, 1, -152),
		BackgroundColor3 = THEME.PanelBg,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = root,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 14) }),
		},
	})

	local indicator = scope:New("Frame")({
		Name = "Indicator",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(46, 4),
		BackgroundColor3 = THEME.CardOff,
		BorderSizePixel = 0,
		Parent = root,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
		},
	})

	local resizeHandle = scope:New("TextButton")({
		Name = "ResizeHandle",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -8),
		Size = UDim2.fromOffset(12, 12),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Parent = root,
	})

	local self = setmetatable({
		Scope = scope,
		Root = root,
		Panel = panel,
		Gui = gui,
		OwnsGui = ownsGui,
		Tabs = {},
		ActiveTab = nil,
		OpenGoal = openGoal,
		OpenAmount = openAmt,
		Expanded = false,
		SizeGoal = sizeGoal,
		OnClose = opts.OnClose,
	}, Window)

	-- behaviours --------------------------------------------------------------
	makeDraggable(scope, root, header)

	local function applyExpanded(value)
		expanded = value
		sizeGoal:set(value and UDim2.fromOffset(720, 540) or UDim2.fromOffset(width, height))
		controlIcons[2].Image = resolveIcon(value and "Minimize" or "Expand")
	end

	controlFrames[1].Activated:Connect(function()
		self:Toggle()
	end)
	controlFrames[2].Activated:Connect(function()
		applyExpanded(not expanded)
	end)
	controlFrames[3].Activated:Connect(function()
		self:Destroy()
	end)

	resizeHandle.Activated:Connect(function()
		applyExpanded(not expanded)
	end)

	track(
		scope,
		UIS.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then
				return
			end
			if input.KeyCode == Enum.KeyCode.F2 then
				self:Toggle()
			end
		end)
	)

	function self:Toggle()
		if peek(openGoal) == 1 then
			openGoal:set(0)
		else
			openGoal:set(1)
		end
	end

	function self:IsOpen()
		return peek(openGoal) == 1
	end

	function self:Destroy()
		if self.Destroyed then
			return
		end
		self.Destroyed = true
		if self.OnClose then
			pcall(self.OnClose)
		end
		scope:doCleanup()
		if ownsGui and gui then
			pcall(function()
				gui:Destroy()
			end)
		end
	end

	return self
end

-- ---------------------------------------------------------------------------
-- tabs
-- ---------------------------------------------------------------------------

function Window:AddTab(opts)
	opts = opts or {}
	local scope = self.Scope
	local name = opts.Name or "Tab"
	local index = #self.Tabs + 1

	local activeGoal = scope:Value(index == 1 and 1 or 0)
	local activeAmt = scope:Tween(activeGoal, ANIM.Tab)

	local iconName = opts.Icon
	local pillWidth = math.max(88, #name * 7 + (iconName and 54 or 26))

	local pill = scope:New("TextButton")({
		Name = name,
		LayoutOrder = index,
		Size = UDim2.fromOffset(pillWidth, 28),
		BackgroundColor3 = THEME.CardBg,
		BackgroundTransparency = scope:Computed(function(use)
			return 1 - use(activeAmt) * 0.55
		end),
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Text = "",
		Parent = self.Root.Tabs,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
		},
	})

	if iconName ~= nil then
		addIcon(scope, pill, {
			Icon = iconName,
			Size = UDim2.fromOffset(13, 13),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 13, 0.5, 0),
			ImageColor3 = scope:Computed(function(use)
				if use(activeAmt) > 0.5 then
					return THEME.TextPrimary
				end
				return THEME.TextMuted
			end),
		})
	end

	addText(scope, pill, {
		Name = "Title",
		Text = name,
		Font = FONT_MEDIUM,
		TextSize = 13,
		TextColor3 = scope:Computed(function(use)
			if use(activeAmt) > 0.5 then
				return THEME.TextPrimary
			end
			return THEME.TextMuted
		end),
		Position = UDim2.fromOffset(iconName ~= nil and 31 or 12, 0),
		Size = UDim2.new(1, -(iconName ~= nil and 37 or 18), 1, 0),
	})

	local content = scope:New("ScrollingFrame")({
		Name = name .. "Content",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = THEME.CardOff,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = index == 1,
		Parent = self.Panel,
		[scope.Children] = {
			scope:New("UIPadding")({
				PaddingTop = UDim.new(0, 14),
				PaddingBottom = UDim.new(0, 14),
				PaddingLeft = UDim.new(0, 14),
				PaddingRight = UDim.new(0, 10),
			}),
			scope:New("UIListLayout")({
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		[scope.OnEvent("MouseEnter")] = function()
			if self.ActiveTab ~= nil and self.ActiveTab.Name ~= name then
				pill.BackgroundTransparency = 0.35
			end
		end,
		[scope.OnEvent("MouseLeave")] = function()
			if self.ActiveTab ~= nil and self.ActiveTab.Name ~= name then
				pill.BackgroundTransparency = 1
			end
		end,
	})

	local tab = setmetatable({
		Name = name,
		Content = content,
		Pill = pill,
		Scope = scope,
		Window = self,
		Index = index,
		ActiveGoal = activeGoal,
	}, Tab)

	self.Tabs[index] = tab
	if index == 1 then
		self.ActiveTab = tab
	end

	local function select()
		for _, other in ipairs(self.Tabs) do
			other.ActiveGoal:set(other == tab and 1 or 0)
			other.Pill.BackgroundTransparency = other == tab and 0.55 or 1
			other.Content.Visible = other == tab
		end
		self.ActiveTab = tab
	end

	pill.Activated:Connect(select)

	return tab
end

-- ---------------------------------------------------------------------------
-- shared card shell (C3)
-- ---------------------------------------------------------------------------

function Tab:_card(height, accentColor)
	local scope = self.Scope
	local bgGoal = scope:Value(THEME.CardBg)
	local bg = scope:Tween(bgGoal, ANIM.Hover)
	local strokeGoal = scope:Value(0.9)
	local strokeT = scope:Tween(strokeGoal, ANIM.Hover)
	local scaleGoal = scope:Value(1)
	local scale = scope:Tween(scaleGoal, ANIM.Press)

	local card = scope:New("Frame")({
		Size = UDim2.new(1, -8, 0, height),
		BackgroundColor3 = bg,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = false,
		Parent = self.Content,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 12) }),
			scope:New("UIStroke")({
				Color = THEME.Stroke,
				Transparency = strokeT,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			scope:New("UIScale")({ Scale = scale }),
			scope:New("Frame")({
				Name = "AccentStrip",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 6, 0.5, 0),
				Size = UDim2.new(0, 3, 1, -22),
				BackgroundColor3 = accentColor or THEME.CardOff,
				BorderSizePixel = 0,
				[scope.Children] = {
					scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
				},
			}),
		},
	})

	local strip = card.AccentStrip

	local function hover(on)
		bgGoal:set(on and THEME.CardHover or THEME.CardBg)
		strokeGoal:set(on and 0.82 or 0.9)
	end

	track(scope, card.MouseEnter:Connect(function()
		hover(true)
	end))
	track(scope, card.MouseLeave:Connect(function()
		hover(false)
		scaleGoal:set(1)
	end))
	track(scope, card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			scaleGoal:set(0.97)
			bgGoal:set(THEME.CardPressed)
		end
	end))
	track(scope, card.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			scaleGoal:set(1)
			bgGoal:set(THEME.CardBg)
		end
	end))

	local api = {
		Card = card,
		Strip = strip,
		Bg = bgGoal,
		Stroke = strokeGoal,
		Scale = scaleGoal,
	}
	return api
end

-- ---------------------------------------------------------------------------
-- components
-- ---------------------------------------------------------------------------

function Tab:AddToggle(opts)
	opts = opts or {}
	local scope = self.Scope
	local value = opts.Default == true
	local state = scope:Value(value)

	local fGoal = scope:Value(value and 1 or 0)
	local f = scope:Tween(fGoal, ANIM.Control)
	local colorGoal = scope:Value(value and THEME.AccentGreen or THEME.CardOff)
	local color = scope:Tween(colorGoal, ANIM.Control)
	local stripGoal = scope:Value(value and THEME.AccentGreen or THEME.CardOff)
	local strip = scope:Tween(stripGoal, ANIM.Control)

	local shell = self:_card(52, strip)

	addText(scope, shell.Card, {
		Name = "Label",
		Text = opts.Name or "Toggle",
		Font = FONT_MEDIUM,
		TextSize = 14,
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -110, 1, 0),
	})

	local knobPosition = scope:Computed(function(use)
		return UDim2.new(0, 2 + use(f) * 18, 0.5, 0)
	end)

	local track_ = scope:New("Frame")({
		Name = "Switch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.fromOffset(40, 22),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			scope:New("Frame")({
				Name = "Knob",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = knobPosition,
				Size = UDim2.fromOffset(18, 18),
				BackgroundColor3 = THEME.TextPrimary,
				BorderSizePixel = 0,
				[scope.Children] = {
					scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
				},
			}),
		},
	})

	local controller = {
		State = state,
		Get = function()
			return value
		end,
	}

	local function set(newValue)
		newValue = newValue == true
		if value == newValue then
			return
		end
		value = newValue
		state:set(newValue)
		fGoal:set(newValue and 1 or 0)
		colorGoal:set(newValue and THEME.AccentGreen or THEME.CardOff)
		stripGoal:set(newValue and THEME.AccentGreen or THEME.CardOff)
		if opts.Callback then
			task.spawn(opts.Callback, newValue)
		end
	end

	controller.Set = set

	shell.Card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			set(not value)
		end
	end)

	return controller
end

function Tab:AddSlider(opts)
	opts = opts or {}
	local scope = self.Scope
	local min = opts.Min or 0
	local max = opts.Max or 100
	local step = opts.Step or 1
	local value = math.clamp(opts.Default or min, min, max)
	local state = scope:Value(value)
	local shell = self:_card(64, THEME.AccentBlue)

	local fill = scope:Value((value - min) / math.max(max - min, 1e-6))
	local fillTween = scope:Tween(fill, ANIM.Control)
	local thumbScaleGoal = scope:Value(1)
	local thumbScale = scope:Tween(thumbScaleGoal, ANIM.Press)

	addText(scope, shell.Card, {
		Name = "Label",
		Text = opts.Name or "Slider",
		Font = FONT_MEDIUM,
		TextSize = 14,
		Position = UDim2.fromOffset(18, 8),
		Size = UDim2.new(1, -120, 0, 18),
	})

	local valueText = addText(scope, shell.Card, {
		Name = "Value",
		Text = tostring(value) .. (opts.Suffix or ""),
		Font = FONT_MEDIUM,
		TextSize = 13,
		TextColor3 = THEME.AccentBlue,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -18, 0, 8),
		Size = UDim2.fromOffset(90, 18),
	})

	local trackBar = scope:New("Frame")({
		Name = "Track",
		Position = UDim2.fromOffset(18, 38),
		Size = UDim2.new(1, -36, 0, 8),
		BackgroundColor3 = THEME.CardOff,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			scope:New("Frame")({
				Name = "Fill",
				Size = scope:Computed(function(use)
					return UDim2.fromScale(use(fillTween), 1)
				end),
				BackgroundColor3 = THEME.AccentBlue,
				BorderSizePixel = 0,
				[scope.Children] = {
					scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
				},
			}),
			scope:New("Frame")({
				Name = "Thumb",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = scope:Computed(function(use)
					return UDim2.fromScale(use(fillTween), 0.5)
				end),
				Size = UDim2.fromOffset(14, 14),
				BackgroundColor3 = THEME.TextPrimary,
				BorderSizePixel = 0,
				[scope.Children] = {
					scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
					scope:New("UIScale")({ Scale = thumbScale }),
				},
			}),
		},
	})

	addIcon(scope, shell.Card, {
		Icon = "SliderRight",
		Size = UDim2.fromOffset(10, 10),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0, 42),
		ImageColor3 = THEME.TextMuted,
	})

	local function quantize(raw)
		local snapped = math.floor((raw - min) / step + 0.5) * step + min
		return math.clamp(snapped, min, max)
	end

	local function set(newValue, silent)
		local clamped = quantize(math.clamp(newValue, min, max))
		value = clamped
		state:set(clamped)
		fill:set((clamped - min) / math.max(max - min, 1e-6))
		valueText.Text = tostring(clamped) .. (opts.Suffix or "")
		if not silent and opts.Callback then
			task.spawn(opts.Callback, clamped)
		end
	end

	local dragging = false

	local function updateFromInput()
		local mouse = UIS:GetMouseLocation()
		local topLeft = trackBar.AbsolutePosition
		local width_ = trackBar.AbsoluteSize.X
		if width_ <= 0 then
			return
		end
		local alpha = math.clamp((mouse.X - topLeft.X) / width_, 0, 1)
		set(min + (max - min) * alpha)
	end

	track(scope, trackBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			thumbScaleGoal:set(1.12)
			updateFromInput()
		end
	end))
	track(scope, UIS.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			updateFromInput()
		end
	end))
	track(scope, UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
			thumbScaleGoal:set(1)
		end
	end))

	return {
		State = state,
		Set = function(v)
			set(v)
		end,
		Get = function()
			return value
		end,
	}
end

function Tab:AddAccordion(opts)
	opts = opts or {}
	local scope = self.Scope
	local options = opts.Options or { "Option 1" }
	local selected = opts.Default or options[1]
	local state = scope:Value(selected)
	local rowHeight = 34
	local open = false

	local shell = self:_card(52, THEME.AccentBlue)

	addText(scope, shell.Card, {
		Name = "Label",
		Text = opts.Name or "Select",
		Font = FONT_MEDIUM,
		TextSize = 14,
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -150, 1, 0),
	})

	local valueText = addText(scope, shell.Card, {
		Name = "Value",
		Text = tostring(selected),
		Font = FONT_REGULAR,
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -48, 0, 0),
		Size = UDim2.fromOffset(110, 52),
	})

	local chevronRotation = scope:Value(0)
	addIcon(scope, shell.Card, {
		Name = "Chevron",
		Icon = "Chevron",
		Size = UDim2.fromOffset(12, 12),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0, 26),
		ImageColor3 = THEME.TextMuted,
		Rotation = chevronRotation,
	})

	local heightGoal = scope:Value(0)
	local height_ = scope:Tween(heightGoal, ANIM.Control)

	local optionsFrame = scope:New("Frame")({
		Name = "Options",
		Position = UDim2.fromOffset(0, 52),
		Size = scope:Computed(function(use)
			return UDim2.new(1, 0, 0, use(height_))
		end),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UIListLayout")({
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			scope:New("UIPadding")({
				PaddingLeft = UDim.new(0, 18),
				PaddingRight = UDim.new(0, 18),
				PaddingBottom = UDim.new(0, 8),
			}),
		},
	})

	local rows = {}
	for index, option in ipairs(options) do
		local isSelected = option == selected
		local dotGoal = scope:Value(isSelected and 1 or 0)
		local dot = scope:Tween(dotGoal, ANIM.Control)
		local row = scope:New("TextButton")({
			Name = "Option" .. index,
			LayoutOrder = index,
			Size = UDim2.new(1, 0, 0, rowHeight - 4),
			BackgroundColor3 = THEME.CardPressed,
			BackgroundTransparency = 0.4,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Text = "",
			Parent = optionsFrame,
			[scope.Children] = {
				scope:New("UICorner")({ CornerRadius = UDim.new(0, 8) }),
				scope:New("TextLabel")({
					BackgroundTransparency = 1,
					Text = tostring(option),
					Font = FONT_REGULAR,
					TextSize = 13,
					TextColor3 = THEME.TextPrimary,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(12, 0),
					Size = UDim2.new(1, -40, 1, 0),
				}),
				scope:New("Frame")({
					Name = "Dot",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -12, 0.5, 0),
					Size = UDim2.fromOffset(8, 8),
					BackgroundColor3 = THEME.AccentBlue,
					BackgroundTransparency = scope:Computed(function(use)
						return 1 - use(dot)
					end),
					BorderSizePixel = 0,
					[scope.Children] = {
						scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
					},
				}),
			},
		})
		rows[index] = { Button = row, Dot = dotGoal, Name = option }
	end

	local controller = {
		State = state,
		Get = function()
			return selected
		end,
	}

	local function set(newValue, silent)
		for _, row in ipairs(rows) do
			row.Dot:set(row.Name == newValue and 1 or 0)
		end
		if newValue ~= selected then
			selected = newValue
			state:set(newValue)
			valueText.Text = tostring(newValue)
			if not silent and opts.Callback then
				task.spawn(opts.Callback, newValue)
			end
		end
	end

	controller.Set = set

	for _, row in ipairs(rows) do
		row.Button.Activated:Connect(function()
			set(row.Name)
			if opts.CloseOnSelect ~= false then
				open = false
				heightGoal:set(0)
				chevronRotation:set(0)
			end
		end)
	end

	local function toggleOpen()
		open = not open
		local total = #options * rowHeight + 8
		heightGoal:set(open and total or 0)
		chevronRotation:set(open and 180 or 0)
	end

	shell.Card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			toggleOpen()
		end
	end)

	-- keep the card tall enough while the options are open
	track(scope, optionsFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		shell.Card.Size = UDim2.new(1, -8, 0, 52 + optionsFrame.AbsoluteSize.Y)
	end))

	return controller
end

function Tab:AddButton(opts)
	opts = opts or {}
	local scope = self.Scope
	local shell = self:_card(46, THEME.AccentBlue)

	addText(scope, shell.Card, {
		Name = "Label",
		Text = opts.Name or "Button",
		Font = FONT_MEDIUM,
		TextSize = 14,
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -40, 1, 0),
	})

	addIcon(scope, shell.Card, {
		Icon = "Zap",
		Size = UDim2.fromOffset(12, 12),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		ImageColor3 = THEME.AccentBlue,
	})

	shell.Card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and opts.Callback then
			task.spawn(opts.Callback)
		end
	end)

	return shell.Card
end

-- ---------------------------------------------------------------------------
-- display components (added for the Intel / World / Utility tabs)
-- ---------------------------------------------------------------------------

-- A plain text row, no card. Use for section titles or single values.
function Tab:AddLabel(opts)
	opts = opts or {}
	local scope = self.Scope
	local label = addText(scope, self.Content, {
		Name = opts.Name or "Label",
		Text = opts.Text or "",
		Font = opts.Bold and FONT_BOLD or (opts.Muted and FONT_REGULAR or FONT_MEDIUM),
		TextSize = opts.Size or (opts.Bold and 13 or 12),
		TextColor3 = opts.Color or (opts.Bold and THEME.TextPrimary or THEME.TextMuted),
		Size = UDim2.new(1, -8, 0, opts.Height or 18),
	})
	return {
		Object = label,
		Set = function(text)
			label.Text = tostring(text)
		end,
	}
end

-- A card that shows a list of rows: left text + right text, updated by SetRows.
function Tab:AddList(opts)
	opts = opts or {}
	local scope = self.Scope
	local maxRows = opts.MaxRows or 12
	local rowHeight = opts.RowHeight or 20
	local shell = self:_card(44, opts.Accent == false and THEME.CardOff or THEME.AccentBlue)

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "List",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -120, 0, 40),
	})

	local countLabel = addText(scope, shell.Card, {
		Name = "Count",
		Text = "",
		Font = FONT_REGULAR,
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -18, 0, 0),
		Size = UDim2.fromOffset(80, 40),
	})

	local rowsFrame = scope:New("Frame")({
		Name = "Rows",
		Position = UDim2.fromOffset(0, 42),
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UIListLayout")({
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
	})

	local liveRows = {}

	local function clearRows()
		for _, row in ipairs(liveRows) do
			pcall(function()
				row:Destroy()
			end)
		end
		liveRows = {}
	end

	local function setRows(rows)
		clearRows()
		rows = rows or {}
		local shown = math.min(#rows, maxRows)
		for index = 1, shown do
			local data = rows[index]
			local row = Instance.new("Frame")
			row.Name = "Row" .. index
			row.LayoutOrder = index
			row.Size = UDim2.new(1, -36, 0, rowHeight)
			row.BackgroundTransparency = 1
			row.BorderSizePixel = 0
			row.Parent = rowsFrame

			local left = Instance.new("TextLabel")
			left.BackgroundTransparency = 1
			left.Size = UDim2.new(1, -78, 1, 0)
			left.Position = UDim2.fromOffset(18, 0)
			left.Font = FONT_REGULAR
			left.TextSize = 12
			left.TextXAlignment = Enum.TextXAlignment.Left
			left.TextTruncate = Enum.TextTruncate.AtEnd
			left.TextColor3 = data.LeftColor or THEME.TextPrimary
			left.Text = tostring(data.Left or "")
			left.Parent = row

			local right = Instance.new("TextLabel")
			right.BackgroundTransparency = 1
			right.AnchorPoint = Vector2.new(1, 0)
			right.Position = UDim2.new(1, -2, 0, 0)
			right.Size = UDim2.fromOffset(84, rowHeight)
			right.Font = FONT_MEDIUM
			right.TextSize = 12
			right.TextXAlignment = Enum.TextXAlignment.Right
			right.TextColor3 = data.RightColor or THEME.TextMuted
			right.Text = tostring(data.Right or "")
			right.Parent = row

			table.insert(liveRows, row)
		end

		countLabel.Text = (#rows > shown) and (shown .. "/" .. #rows) or tostring(#rows)
		rowsFrame.Size = UDim2.new(1, 0, 0, shown * (rowHeight + 2))
		shell.Card.Size = UDim2.new(1, -8, 0, 46 + shown * (rowHeight + 2))
	end

	setRows(opts.Initial or {})

	return {
		SetRows = setRows,
		Object = shell.Card,
	}
end

-- A square radar/minimap: background image (optional) + live markers.
-- Marker coords are -1..1 relative to the radar, 0,0 = centre.
function Tab:AddRadar(opts)
	opts = opts or {}
	local scope = self.Scope
	local size = opts.Size or 220
	local shell = self:_card(size + 38, THEME.AccentBlue)

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "Radar",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -140, 0, 36),
	})

	local rangeLabel = addText(scope, shell.Card, {
		Name = "Range",
		Text = "300m",
		Font = FONT_REGULAR,
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -18, 0, 0),
		Size = UDim2.fromOffset(100, 36),
	})

	local square = scope:New("Frame")({
		Name = "Radar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 38),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = THEME.PanelBg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 10) }),
			scope:New("UIStroke")({
				Color = THEME.Stroke,
				Transparency = 0.9,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		},
	})

	local background = addIcon(scope, square, {
		Name = "MapImage",
		Icon = "",
		Size = UDim2.fromScale(1, 1),
		ImageTransparency = 0.35,
		ImageColor3 = THEME.TextPrimary,
		Visible = false,
	})

	local markers = scope:New("Frame")({
		Name = "Markers",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = square,
	})

	local centerDot = scope:New("Frame")({
		Name = "Self",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = THEME.TextPrimary,
		BorderSizePixel = 0,
		Parent = markers,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
		},
	})

	local crosshairH = scope:New("Frame")({
		Name = "CrossH",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = THEME.CardOff,
		BackgroundTransparency = 0.7,
		BorderSizePixel = 0,
		Parent = markers,
	})
	scope:New("Frame")({
		Name = "CrossV",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = THEME.CardOff,
		BackgroundTransparency = 0.7,
		BorderSizePixel = 0,
		Parent = markers,
	})

	local circle = scope:New("Frame")({
		Name = "Ring",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.82, 0.82),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = markers,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			scope:New("UIStroke")({
				Color = THEME.CardOff,
				Transparency = 0.75,
				Thickness = 1,
			}),
		},
	})

	local liveMarkers = {}

	local function clearMarkers()
		for _, marker in ipairs(liveMarkers) do
			pcall(function()
				marker:Destroy()
			end)
		end
		liveMarkers = {}
	end

	local function setMarkers(list)
		clearMarkers()
		for _, marker in ipairs(list or {}) do
			local dot = Instance.new("Frame")
			dot.Name = "Mark"
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Position = UDim2.fromScale(0.5 + (marker.X or 0) * 0.5, 0.5 + (marker.Y or 0) * 0.5)
			dot.Size = UDim2.fromOffset(marker.Size or 5, marker.Size or 5)
			dot.BackgroundColor3 = marker.Color or THEME.AccentBlue
			dot.BorderSizePixel = 0
			dot.Parent = markers
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = dot
			table.insert(liveMarkers, dot)
		end
	end

	local api = {
		Object = shell.Card,
		SetRange = function(text)
			rangeLabel.Text = tostring(text)
		end,
		SetBackground = function(image)
			if image ~= nil and image ~= "" then
				background.Image = image
				background.Visible = true
			else
				background.Visible = false
			end
		end,
		SetMarkers = setMarkers,
	}

	return api
end

return Library
