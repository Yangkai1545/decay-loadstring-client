--!nonstrict
--[[
	decay client -- UI library
	Fusion 0.3 (scoped) with the Linear / Raycast Precision design system:
	V3 window, B1 left compact sidebar, C1 elevated hairline cards,
	T1 iOS toggles, S1 pill sliders, O1 inline accordions, A4 slide & glide,
	quick search, interactive F2 keybind pill and toast notifications.

	Public API (unchanged for main.lua)
		Library:CreateWindow(opts) -> Window
		Window:AddTab(opts)        -> Tab
		Window:Toggle()            show/hide (A4, F2)
		Window:Notify(opts)        toast notification
		Window:Destroy()           full cleanup (scope, connections, GUI)
		Tab:AddToggle(opts)        -> { Set(v), Get(), State }
		Tab:AddSlider(opts)        -> { Set(n), Get(), State }
		Tab:AddAccordion(opts)     -> { Set(v), Get(), State }
		Tab:AddButton(opts)
		Tab:AddLabel(opts)         -> { Set(text) }
		Tab:AddList(opts)          -> { SetRows(rows), Object }
		Tab:AddRadar(opts)         -> { SetMarkers(list), SetRange(text), SetBackground(image) }

	Icons stay on the verified Lucide asset ids (pure white, tintable).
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

-- THEME (Linear / Raycast Precision) -----------------------------------------
local THEME = {
	WindowBg = Color3.fromHex("#0E0F13"),
	SidebarBg = Color3.fromHex("#111218"),
	PanelBg = Color3.fromHex("#14151B"),
	CardBg = Color3.fromHex("#1B1D26"),
	CardHover = Color3.fromHex("#222532"),
	CardPressed = Color3.fromHex("#161820"),
	InputBg = Color3.fromHex("#111218"),
	TrackOff = Color3.fromHex("#2E3140"),
	TextPrimary = Color3.fromHex("#F4F4F6"),
	TextSecondary = Color3.fromHex("#B4B8CC"),
	TextMuted = Color3.fromHex("#7E8299"),
	AccentPrimary = Color3.fromHex("#6366F1"),
	AccentGlow = Color3.fromHex("#818CF8"),
	AccentSuccess = Color3.fromHex("#22C55E"),
	AccentDanger = Color3.fromHex("#EF4444"),
	StrokeColor = Color3.fromHex("#FFFFFF"),
	StrokeIdle = 0.91,
	StrokeHover = 0.78,
}

-- aliases used by the older component bodies
local ACCENT = THEME.AccentPrimary
local ACCENT_GREEN = THEME.AccentSuccess
local ACCENT_RED = THEME.AccentDanger

-- MOTION ----------------------------------------------------------------------
local MOTION = {
	Fast = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Smooth = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Glide = TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Pop = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
}

local FONT_BOLD = Enum.Font.BuilderSansBold
local FONT_MEDIUM = Enum.Font.BuilderSansMedium
local FONT_REGULAR = Enum.Font.BuilderSans
local FONT_MONO = Enum.Font.RobotoMono

-- Lucide icons (verified asset ids, pure white so ImageColor3 tints them)
local ICONS = {
	Window = "rbxassetid://134242818164054",
	Minimize = "rbxassetid://118026365011536",
	Expand = "rbxassetid://73085922906397",
	Close = "rbxassetid://110786993356448",
	Chevron = "rbxassetid://134243273101015",
	SliderRight = "rbxassetid://92473583511724",
	Eye = "rbxassetid://100033680381365",
	Crosshair = "rbxassetid://134242818164054",
	Sun = "rbxassetid://110150589884127",
	User = "rbxassetid://81589895647169",
	Box = "rbxassetid://101768155599700",
	Map = "rbxassetid://95107167260947",
	Gauge = "rbxassetid://110273524101447",
	Target = "rbxassetid://87563802520297",
	Settings = "rbxassetid://80758916183665",
	Activity = "rbxassetid://94212016861936",
	Skull = "rbxassetid://137726256442333",
	Zap = "rbxassetid://130551565616516",
}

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
		Color = THEME.StrokeColor,
		Transparency = transparency or THEME.StrokeIdle,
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

local trackedConnections = setmetatable({}, { __mode = "k" })

local function track(scope, connection)
	local list = trackedConnections[scope]
	if list == nil then
		list = {}
		trackedConnections[scope] = list
	end
	table.insert(list, connection)
	return connection
end

local function disconnectTracked(scope)
	local list = trackedConnections[scope]
	if list then
		for _, connection in ipairs(list) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		trackedConnections[scope] = nil
	end
end

local function makeDraggable(scope, frame, handle, window)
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
		local x = startPos.X.Offset + delta.X
		local y = startPos.Y.Offset + delta.Y

		-- keep the header on screen (skill: clamp drag positions)
		local ok, camera = pcall(function()
			return workspace.CurrentCamera
		end)
		if ok and camera then
			local viewport = camera.ViewportSize
			local halfX = (window and window.Width or 760) / 2
			local halfY = (window and window.Height or 500) / 2
			x = math.clamp(x, -math.max(0, viewport.X / 2 - 40), math.max(0, viewport.X / 2 - 40))
			y = math.clamp(y, -math.max(0, viewport.Y / 2 - halfY), math.max(0, viewport.Y / 2 - 40))
		end

		frame.Position = UDim2.new(0.5, x, 0.5, y)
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

	local width, height = 760, 500
	local openGoal = scope:Value(1)
	local openAmt = scope:Tween(openGoal, MOTION.Smooth)
	local sizeGoal = scope:Value(UDim2.fromOffset(width, height))
	local size = scope:Tween(sizeGoal, MOTION.Smooth)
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
			DisplayOrder = 100,
		})
		ownsGui = true
	end

	local root = scope:New("CanvasGroup")({
		Name = title,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = size,
		BackgroundColor3 = THEME.WindowBg,
		BackgroundTransparency = 0.03,
		BorderSizePixel = 0,
		GroupTransparency = scope:Computed(function(use)
			return 1 - use(openAmt)
		end),
		Visible = scope:Computed(function(use)
			return use(openAmt) > 0.01
		end),
		Parent = gui,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 16) }),
			scope:New("UIStroke")({
				Color = THEME.StrokeColor,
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
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = root,
	})

	local badge = scope:New("Frame")({
		Name = "IconBadge",
		Position = UDim2.fromOffset(16, 11),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = THEME.AccentPrimary,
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
		ImageColor3 = THEME.AccentGlow,
	})

	addText(scope, header, {
		Name = "Title",
		Text = title,
		Font = FONT_BOLD,
		TextSize = 17,
		Position = UDim2.fromOffset(48, 5),
		Size = UDim2.new(0, 220, 0, 20),
	})
	addText(scope, header, {
		Name = "Subtitle",
		Text = subtitle,
		Font = FONT_REGULAR,
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		Position = UDim2.fromOffset(48, 24),
		Size = UDim2.new(0, 220, 0, 14),
	})

	-- quick search ------------------------------------------------------------
	local search = scope:New("TextBox")({
		Name = "Search",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -282, 0, 11),
		Size = UDim2.fromOffset(150, 24),
		BackgroundColor3 = THEME.InputBg,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Font = FONT_REGULAR,
		TextSize = 12,
		TextColor3 = THEME.TextPrimary,
		PlaceholderText = "Search cards...",
		PlaceholderColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		ClearTextOnFocus = false,
		Parent = header,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 10) }),
			scope:New("UIPadding")({
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
			}),
		},
	})

	-- keybind pill ------------------------------------------------------------
	local toggleKey = scope:Value(Enum.KeyCode.F2)
	local listening = scope:Value(false)
	local keyText = scope:Computed(function(use)
		if use(listening) then
			return "Press key..."
		end
		local key = use(toggleKey)
		return "[" .. tostring(key and key.Name or "F2") .. "]"
	end)
	local keybind = scope:New("TextButton")({
		Name = "Keybind",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -104, 0, 23),
		Size = UDim2.fromOffset(54, 22),
		BackgroundColor3 = THEME.InputBg,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Parent = header,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			scope:New("TextLabel")({
				Name = "Key",
				BackgroundTransparency = 1,
				Font = FONT_MONO,
				TextSize = 11,
				TextColor3 = THEME.TextSecondary,
				Text = keyText,
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			}),
		},
	})
	track(scope, keybind.Activated:Connect(function()
		listening:set(true)
		task.delay(4, function()
			pcall(function()
				if peek(listening) then
					listening:set(false)
				end
			end)
		end)
	end))

	-- window controls ---------------------------------------------------------
	local controlFrames = {}
	local controlIcons = {}
	for index, control in ipairs({
		{ Icon = "Minimize", Size = 12 },
		{ Icon = "Expand", Size = 12 },
		{ Icon = "Close", Size = 12 },
	}) do
		local hoverGoal = scope:Value(1)
		local hoverTween = scope:Tween(hoverGoal, MOTION.Fast)
		local button = scope:New("TextButton")({
			Name = "Control" .. index,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -16 - (index - 1) * 26, 0, 23),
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

	-- sidebar (B1) ------------------------------------------------------------
	local sidebar = scope:New("Frame")({
		Name = "Sidebar",
		Position = UDim2.fromOffset(8, 52),
		Size = UDim2.new(0, 156, 1, -60),
		BackgroundColor3 = THEME.SidebarBg,
		BorderSizePixel = 0,
		Parent = root,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 12) }),
		},
	})

	local tabList = scope:New("Frame")({
		Name = "Tabs",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 1, -16),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = sidebar,
		[scope.Children] = {
			scope:New("UIListLayout")({
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
	})

	local activeIndex = scope:Value(1)
	local pillY = scope:Tween(activeIndex, MOTION.Glide)
	local pill = scope:New("Frame")({
		Name = "ActivePill",
		ZIndex = 1,
		AnchorPoint = Vector2.new(0, 0),
		Position = scope:Computed(function(use)
			return UDim2.new(0, 0, 0, 8 + (use(pillY) - 1) * 38)
		end),
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = THEME.CardBg,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Parent = sidebar,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 10) }),
			scope:New("Frame")({
				Name = "Notch",
				Position = UDim2.fromOffset(0, 8),
				Size = UDim2.new(0, 3, 1, -16),
				BackgroundColor3 = THEME.AccentPrimary,
				BorderSizePixel = 0,
				[scope.Children] = {
					scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
				},
			}),
		},
	})
	tabList.ZIndex = 2

	-- content panel -----------------------------------------------------------
	local panel = scope:New("Frame")({
		Name = "Panel",
		Position = UDim2.fromOffset(172, 52),
		Size = UDim2.new(1, -180, 1, -60),
		BackgroundColor3 = THEME.PanelBg,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = root,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 14) }),
		},
	})

	local self = setmetatable({
		Scope = scope,
		Root = root,
		Panel = panel,
		SidebarFrame = sidebar,
		TabList = tabList,
		ActiveIndex = activeIndex,
		GUI = gui,
		Gui = gui,
		OwnsGui = ownsGui,
		Tabs = {},
		Cards = {},
		Toasts = {},
		ActiveTab = nil,
		OpenGoal = openGoal,
		OpenAmount = openAmt,
		Expanded = false,
		SizeGoal = sizeGoal,
		Width = width,
		Height = height,
		ToggleKey = toggleKey,
		OnClose = opts.OnClose,
	}, Window)

	-- behaviours --------------------------------------------------------------
	makeDraggable(scope, root, header, self)

	local function applyExpanded(value)
		expanded = value
		self.Expanded = value
		if value then
			self.Width, self.Height = 900, 620
			sizeGoal:set(UDim2.fromOffset(900, 620))
		else
			self.Width, self.Height = width, height
			sizeGoal:set(UDim2.fromOffset(width, height))
		end
		controlIcons[2].Image = resolveIcon(value and "Minimize" or "Expand")
	end

	track(scope, controlFrames[1].Activated:Connect(function()
		self:Toggle()
	end))
	track(scope, controlFrames[2].Activated:Connect(function()
		applyExpanded(not expanded)
	end))
	track(scope, controlFrames[3].Activated:Connect(function()
		self:Destroy()
	end))

	track(scope, UIS.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if peek(listening) then
			if input.KeyCode and input.KeyCode ~= Enum.KeyCode.Unknown then
				toggleKey:set(input.KeyCode)
			end
			listening:set(false)
			return
		end
		if input.KeyCode == peek(toggleKey) then
			self:Toggle()
		end
	end))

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
		disconnectTracked(scope)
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

	-- quick search: filter registered cards in every tab by title
	local function applyFilter()
		local query = string.lower(tostring(search.Text or ""))
		for _, tab in ipairs(self.Tabs) do
			for _, entry in ipairs(tab.Cards or {}) do
				local match = query == "" or string.find(string.lower(entry.Title or ""), query, 1, true) ~= nil
				entry.Object.Visible = match
			end
		end
	end
	track(scope, search:GetPropertyChangedSignal("Text"):Connect(applyFilter))

	function self:Notify(notifyOpts)
		if type(notifyOpts) == "string" then
			notifyOpts = { Text = notifyOpts }
		end
		notifyOpts = notifyOpts or {}
		local index = #self.Toasts + 1
		local shown = scope:Value(0)
		local slide = scope:Tween(shown, MOTION.Smooth)
		local toast = scope:New("Frame")({
			Name = "Toast" .. index,
			AnchorPoint = Vector2.new(1, 0),
			Position = scope:Computed(function(use)
				return UDim2.new(1, -16 + (1 - use(slide)) * 32, 0, 64 + (index - 1) * 58)
			end),
			Size = UDim2.fromOffset(300, 50),
			BackgroundColor3 = THEME.CardBg,
			BackgroundTransparency = 0.02,
			BorderSizePixel = 0,
			Parent = gui,
			[scope.Children] = {
				scope:New("UICorner")({ CornerRadius = UDim.new(0, 12) }),
				scope:New("UIStroke")({
					Color = THEME.StrokeColor,
					Transparency = THEME.StrokeIdle,
					Thickness = 1,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
				scope:New("Frame")({
					Name = "Bar",
					Position = UDim2.fromOffset(0, 0),
					Size = UDim2.new(0, 3, 1, 0),
					BackgroundColor3 = notifyOpts.Color or THEME.AccentPrimary,
					BorderSizePixel = 0,
				}),
				scope:New("TextLabel")({
					Name = "Title",
					BackgroundTransparency = 1,
					Font = FONT_MEDIUM,
					TextSize = 13,
					TextColor3 = THEME.TextPrimary,
					TextXAlignment = Enum.TextXAlignment.Left,
					Text = notifyOpts.Title or "decay client",
					Position = UDim2.fromOffset(14, 7),
					Size = UDim2.new(1, -24, 0, 16),
				}),
				scope:New("TextLabel")({
					Name = "Body",
					BackgroundTransparency = 1,
					Font = FONT_REGULAR,
					TextSize = 11,
					TextColor3 = THEME.TextMuted,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextWrapped = true,
					Text = tostring(notifyOpts.Text or ""),
					Position = UDim2.fromOffset(14, 23),
					Size = UDim2.new(1, -24, 0, 22),
				}),
			},
		})
		table.insert(self.Toasts, toast)
		shown:set(1)
		if #self.Toasts > 3 then
			local oldest = table.remove(self.Toasts, 1)
			pcall(function()
				oldest:Destroy()
			end)
		end
		local duration = notifyOpts.Duration or 4
		task.delay(duration, function()
			for toastIndex, entry in ipairs(self.Toasts) do
				if entry == toast then
					table.remove(self.Toasts, toastIndex)
					break
				end
			end
			pcall(function()
				toast:Destroy()
			end)
		end)
		return toast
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
	local activeAmt = scope:Tween(activeGoal, MOTION.Smooth)
	local hoverGoal = scope:Value(0)
	local hoverAmt = scope:Tween(hoverGoal, MOTION.Fast)

	local button = scope:New("TextButton")({
		Name = name,
		LayoutOrder = index,
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = scope:Computed(function(use)
			return 1 - use(activeAmt) * 0.0 - use(hoverAmt) * 0.45
		end),
		BackgroundColor3 = THEME.CardBg,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Text = "",
		Parent = self.TabList,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 10) }),
		},
		[scope.OnEvent("MouseEnter")] = function()
			hoverGoal:set(1)
		end,
		[scope.OnEvent("MouseLeave")] = function()
			hoverGoal:set(0)
		end,
	})

	if opts.Icon ~= nil then
		addIcon(scope, button, {
			Icon = opts.Icon,
			Size = UDim2.fromOffset(14, 14),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 14, 0.5, 0),
			ImageColor3 = scope:Computed(function(use)
				return use(activeAmt) > 0.5 and THEME.AccentGlow or THEME.TextMuted
			end),
		})
	end

	addText(scope, button, {
		Name = "Title",
		Text = name,
		Font = FONT_MEDIUM,
		TextSize = 13,
		TextColor3 = scope:Computed(function(use)
			return use(activeAmt) > 0.5 and THEME.TextPrimary or THEME.TextSecondary
		end),
		Position = UDim2.fromOffset(opts.Icon ~= nil and 38 or 14, 0),
		Size = UDim2.new(1, -(opts.Icon ~= nil and 46 or 22), 1, 0),
	})

	local content = scope:New("ScrollingFrame")({
		Name = name .. "Content",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = THEME.TrackOff,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ClipsDescendants = true,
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
	})

	local tab = setmetatable({
		Name = name,
		Content = content,
		Button = button,
		Scope = scope,
		Window = self,
		Index = index,
		ActiveGoal = activeGoal,
		Cards = {},
	}, Tab)

	self.Tabs[index] = tab
	if index == 1 then
		self.ActiveTab = tab
	end

	local function select()
		for _, other in ipairs(self.Tabs) do
			other.ActiveGoal:set(other == tab and 1 or 0)
			other.Content.Visible = other == tab
		end
		self.ActiveTab = tab
		self.ActiveIndex:set(index)
	end

	track(scope, button.Activated:Connect(select))

	return tab
end

-- ---------------------------------------------------------------------------
-- shared card shell (C1 elevated hairline)
-- ---------------------------------------------------------------------------

function Tab:_register(card, title)
	self.CardCount = (self.CardCount or 0) + 1
	table.insert(self.Cards, { Object = card, Title = title or "" })
end

function Tab:_card(height, accentColor)
	local scope = self.Scope
	local hover = scope:Value(false)
	local pressed = scope:Value(false)

	local bgGoal = scope:Computed(function(use)
		if use(pressed) then
			return THEME.CardPressed
		elseif use(hover) then
			return THEME.CardHover
		end
		return THEME.CardBg
	end)
	local bg = scope:Tween(bgGoal, MOTION.Fast)

	local strokeGoal = scope:Computed(function(use)
		return use(hover) and THEME.StrokeHover or THEME.StrokeIdle
	end)
	local strokeT = scope:Tween(strokeGoal, MOTION.Fast)

	local scaleGoal = scope:Value(1)
	local scale = scope:Tween(scaleGoal, MOTION.Fast)

	local shown = scope:Value(0)
	local fade = scope:Tween(shown, MOTION.Smooth)

	local card = scope:New("Frame")({
		Name = "Card" .. (#self.Cards + 1),
		LayoutOrder = #self.Cards + 1,
		Size = UDim2.new(1, -8, 0, height),
		BackgroundColor3 = bg,
		BackgroundTransparency = scope:Computed(function(use)
			return 1 - use(fade)
		end),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = self.Content,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 12) }),
			scope:New("UIScale")({ Scale = scale }),
			scope:New("UIStroke")({
				Color = THEME.StrokeColor,
				Transparency = strokeT,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				[scope.Children] = {
					scope:New("UIGradient")({
						Rotation = 90,
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 0),
							NumberSequenceKeypoint.new(0.35, 0.72),
							NumberSequenceKeypoint.new(1, 0.85),
						}),
					}),
				},
			}),
		},
		[scope.OnEvent("MouseEnter")] = function()
			hover:set(true)
		end,
		[scope.OnEvent("MouseLeave")] = function()
			hover:set(false)
			pressed:set(false)
			scaleGoal:set(1)
		end,
		[scope.OnEvent("InputBegan")] = function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				pressed:set(true)
				scaleGoal:set(0.97)
			end
		end,
		[scope.OnEvent("InputEnded")] = function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				pressed:set(false)
				scaleGoal:set(1)
			end
		end,
	})

	if accentColor ~= nil then
		scope:New("Frame")({
			Name = "TopAccent",
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -24, 0, 2),
			BackgroundColor3 = accentColor,
			BackgroundTransparency = 0.45,
			BorderSizePixel = 0,
			Parent = card,
			[scope.Children] = {
				scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			},
		})
	end

	task.delay(0.02 * (#self.Cards % 8), function()
		shown:set(1)
	end)

	return { Card = card }
end

-- ---------------------------------------------------------------------------
-- components
-- ---------------------------------------------------------------------------

function Tab:AddToggle(opts)
	opts = opts or {}
	local scope = self.Scope
	local value = opts.Default == true
	local state = scope:Value(value)

	local knobGoal = scope:Value(value and 1 or 0)
	local knob = scope:Tween(knobGoal, MOTION.Fast)
	local trackGoal = scope:Value(value and THEME.AccentSuccess or THEME.TrackOff)
	local trackColor = scope:Tween(trackGoal, MOTION.Fast)

	local shell = self:_card(52, trackColor)
	self:_register(shell.Card, opts.Name or "Toggle")

	addText(scope, shell.Card, {
		Name = "Label",
		Text = opts.Name or "Toggle",
		Font = FONT_MEDIUM,
		TextSize = 14,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -110, 1, 0),
	})

	local switch = scope:New("Frame")({
		Name = "Switch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(44, 24),
		BackgroundColor3 = trackColor,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			scope:New("Frame")({
				Name = "Knob",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = scope:Computed(function(use)
					return UDim2.new(0, 3 + use(knob) * 19, 0.5, 0)
				end),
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
		knobGoal:set(newValue and 1 or 0)
		trackGoal:set(newValue and THEME.AccentSuccess or THEME.TrackOff)
		if opts.Callback then
			task.spawn(opts.Callback, newValue)
		end
	end

	controller.Set = set

	track(scope, shell.Card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			set(not value)
		end
	end))

	return controller
end

function Tab:AddSlider(opts)
	opts = opts or {}
	local scope = self.Scope
	local min = opts.Min or 0
	local max = opts.Max or 100
	local step = opts.Step or 1
	local value = opts.Default or min

	local state = scope:Value(value)
	local fill = scope:Value((value - min) / math.max(max - min, 1e-6))
	local fillTween = scope:Tween(fill, MOTION.Fast)

	local shell = self:_card(66, nil)
	self:_register(shell.Card, opts.Name or "Slider")

	addText(scope, shell.Card, {
		Name = "Label",
		Text = opts.Name or "Slider",
		Font = FONT_MEDIUM,
		TextSize = 14,
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -120, 0, 18),
	})

	local valueText = addText(scope, shell.Card, {
		Name = "Value",
		Text = tostring(value) .. (opts.Suffix or ""),
		Font = FONT_MONO,
		TextSize = 12,
		TextColor3 = THEME.AccentGlow,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 11),
		Size = UDim2.fromOffset(80, 16),
	})

	local trackFrame = scope:New("Frame")({
		Name = "Track",
		Position = UDim2.fromOffset(16, 42),
		Size = UDim2.new(1, -32, 0, 8),
		BackgroundColor3 = THEME.TrackOff,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
		},
	})

	local bar = scope:New("Frame")({
		Name = "Fill",
		Size = scope:Computed(function(use)
			return UDim2.fromScale(use(fillTween), 1)
		end),
		BackgroundColor3 = THEME.AccentPrimary,
		BorderSizePixel = 0,
		Parent = trackFrame,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
		},
	})

	local thumb = scope:New("Frame")({
		Name = "Thumb",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = scope:Computed(function(use)
			return UDim2.fromScale(use(fillTween), 0.5)
		end),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = THEME.TextPrimary,
		BorderSizePixel = 0,
		Parent = trackFrame,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			scope:New("UIStroke")({
				Color = THEME.AccentGlow,
				Transparency = 0.4,
				Thickness = 1,
			}),
		},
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
		local topLeft = trackFrame.AbsolutePosition
		local width_ = trackFrame.AbsoluteSize.X
		if width_ <= 0 then
			return
		end
		local alpha = math.clamp((mouse.X - topLeft.X) / width_, 0, 1)
		set(min + (max - min) * alpha)
	end

	track(scope, trackFrame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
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
		end
	end))

	return {
		State = state,
		Set = function(newValue)
			set(newValue)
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
	local rowHeight = 32
	local open = false

	local shell = self:_card(52, nil)
	self:_register(shell.Card, opts.Name or "Select")

	addText(scope, shell.Card, {
		Name = "Label",
		Text = opts.Name or "Select",
		Font = FONT_MEDIUM,
		TextSize = 14,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -150, 0, 52),
	})

	local valueText = addText(scope, shell.Card, {
		Name = "Value",
		Text = tostring(selected),
		Font = FONT_MONO,
		TextSize = 12,
		TextColor3 = THEME.TextSecondary,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -48, 0, 0),
		Size = UDim2.fromOffset(120, 52),
	})

	local chevronGoal = scope:Value(0)
	local chevron = scope:Tween(chevronGoal, MOTION.Fast)
	addIcon(scope, shell.Card, {
		Name = "Chevron",
		Icon = "Chevron",
		Size = UDim2.fromOffset(12, 12),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0, 26),
		ImageColor3 = THEME.TextMuted,
		Rotation = scope:Computed(function(use)
			return use(chevron) * 180
		end),
	})

	local heightGoal = scope:Value(0)
	local height_ = scope:Tween(heightGoal, MOTION.Glide)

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
				PaddingLeft = UDim.new(0, 16),
				PaddingRight = UDim.new(0, 16),
				PaddingBottom = UDim.new(0, 8),
			}),
		},
	})

	local rows = {}
	for index, option in ipairs(options) do
		local isSelected = option == selected
		local dotGoal = scope:Value(isSelected and 1 or 0)
		local dot = scope:Tween(dotGoal, MOTION.Fast)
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
					BackgroundColor3 = THEME.AccentPrimary,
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

		track(scope, row.Activated:Connect(function()
			selected = option
			state:set(option)
			valueText.Text = tostring(option)
			for otherIndex, otherRow in ipairs(rows) do
				rows[otherIndex].goal:set(otherIndex == index and 1 or 0)
			end
			if opts.Callback then
				task.spawn(opts.Callback, option)
			end
			-- close after selecting (inline accordion stays inside the layout)
			if open then
				open = false
				heightGoal:set(0)
				chevronGoal:set(0)
				shell.Card.Size = UDim2.new(1, -8, 0, 52)
			end
		end))

		table.insert(rows, { Row = row, goal = dotGoal })
	end

	local function scrollCardIntoView()
		local content = self.Content
		local card = shell.Card
		task.delay(0.05, function()
			if card.Parent == nil then
				return
			end
			local top = card.AbsolutePosition.Y - content.AbsolutePosition.Y + content.CanvasPosition.Y
			local bottom = top + card.AbsoluteSize.Y
			local viewTop = content.CanvasPosition.Y
			local viewBottom = viewTop + content.AbsoluteSize.Y
			if bottom > viewBottom then
				content.CanvasPosition = Vector2.new(0, math.max(0, bottom - content.AbsoluteSize.Y + 10))
			elseif top < viewTop then
				content.CanvasPosition = Vector2.new(0, math.max(0, top - 10))
			end
		end)
	end

	local function toggleOpen()
		open = not open
		heightGoal:set(open and (#options * rowHeight + 8) or 0)
		chevronGoal:set(open and 1 or 0)
		local target = 52 + (open and (#options * rowHeight + 8) or 0)
		shell.Card.Size = UDim2.new(1, -8, 0, target)
		if open then
			scrollCardIntoView()
		end
	end

	track(scope, shell.Card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			toggleOpen()
		end
	end))
	return {
		State = state,
		Set = function(option)
			state:set(option)
			valueText.Text = tostring(option)
		end,
		Get = function()
			return selected
		end,
	}
end

function Tab:AddButton(opts)
	opts = opts or {}
	local scope = self.Scope
	local shell = self:_card(46, nil)
	self:_register(shell.Card, opts.Name or "Button")

	addText(scope, shell.Card, {
		Name = "Label",
		Text = opts.Name or "Button",
		Font = FONT_MEDIUM,
		TextSize = 14,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -44, 1, 0),
	})

	addIcon(scope, shell.Card, {
		Icon = "Zap",
		Size = UDim2.fromOffset(12, 12),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		ImageColor3 = THEME.AccentPrimary,
	})

	track(scope, shell.Card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and opts.Callback then
			task.spawn(opts.Callback)
		end
	end))

	return shell.Card
end

-- ---------------------------------------------------------------------------
-- display components
-- ---------------------------------------------------------------------------

function Tab:AddLabel(opts)
	opts = opts or {}
	local scope = self.Scope
	local label = addText(scope, self.Content, {
		Name = opts.Name or "Label",
		Text = opts.Text or "",
		Font = opts.Bold and FONT_BOLD or FONT_REGULAR,
		TextSize = opts.Size or (opts.Bold and 12 or 12),
		TextColor3 = opts.Color or (opts.Bold and THEME.TextSecondary or THEME.TextMuted),
		Size = UDim2.new(1, -8, 0, opts.Height or 18),
	})
	self:_register(label, opts.Text or opts.Name or "")
	label.LayoutOrder = #self.Cards
	return {
		Object = label,
		Set = function(text)
			label.Text = tostring(text)
		end,
	}
end

function Tab:AddList(opts)
	opts = opts or {}
	local scope = self.Scope
	local maxRows = opts.MaxRows or 12
	local rowHeight = opts.RowHeight or 20
	local shell = self:_card(44, nil)
	self:_register(shell.Card, opts.Title or "List")

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "List",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -120, 0, 40),
	})

	local countLabel = addText(scope, shell.Card, {
		Name = "Count",
		Text = "",
		Font = FONT_MONO,
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -16, 0, 0),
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
			row.Size = UDim2.new(1, -32, 0, rowHeight)
			row.BackgroundColor3 = THEME.CardPressed
			row.BackgroundTransparency = data.Selected and 0.55 or 1
			row.BorderSizePixel = 0
			row.Parent = rowsFrame

			local left = Instance.new("TextLabel")
			left.BackgroundTransparency = 1
			left.Size = UDim2.new(1, -104, 1, 0)
			left.Position = UDim2.fromOffset(16, 0)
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
			right.Size = UDim2.fromOffset(110, rowHeight)
			right.Font = FONT_MONO
			right.TextSize = 11
			right.TextXAlignment = Enum.TextXAlignment.Right
			right.TextColor3 = data.RightColor or THEME.TextMuted
			right.Text = tostring(data.Right or "")
			right.Parent = row

			if data.Selected then
				local accent = Instance.new("Frame")
				accent.Name = "SelectedBar"
				accent.AnchorPoint = Vector2.new(0, 0.5)
				accent.Position = UDim2.new(0, 1, 0.5, 0)
				accent.Size = UDim2.new(0, 2, 1, -6)
				accent.BackgroundColor3 = THEME.AccentPrimary
				accent.BorderSizePixel = 0
				accent.Parent = row
				local accentCorner = Instance.new("UICorner")
				accentCorner.CornerRadius = UDim.new(1, 0)
				accentCorner.Parent = accent
			end

			local handler = data.OnClick or opts.OnClick
			if handler then
				local click = Instance.new("TextButton")
				click.Name = "Hit"
				click.Size = UDim2.fromScale(1, 1)
				click.BackgroundTransparency = 1
				click.BorderSizePixel = 0
				click.AutoButtonColor = false
				click.Text = ""
				click.Parent = row
				click.MouseEnter:Connect(function()
					row.BackgroundTransparency = 0.7
				end)
				click.MouseLeave:Connect(function()
					row.BackgroundTransparency = data.Selected and 0.55 or 1
				end)
				click.Activated:Connect(function()
					local ok, err = pcall(handler, data, index)
					if not ok then
						warn("[decayclient] list OnClick failed: " .. tostring(err))
					end
				end)
			end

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

-- A rounded text input (search / filter). Calls opts.Callback(text) as the user
-- types; SetText updates it without firing.
function Tab:AddSearchBar(opts)
	opts = opts or {}
	local scope = self.Scope
	local shell = self:_card(84, nil)
	self:_register(shell.Card, opts.Title or "Search")

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "Search",
		Font = FONT_MEDIUM,
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -32, 0, 32),
	})

	local shellFrame = scope:New("Frame")({
		Name = "InputShell",
		Position = UDim2.fromOffset(12, 34),
		Size = UDim2.new(1, -24, 0, 38),
		BackgroundColor3 = THEME.InputBg,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 8) }),
			scope:New("UIStroke")({
				Color = THEME.StrokeColor,
				Transparency = THEME.StrokeIdle,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		},
	})

	local box = scope:New("TextBox")({
		Name = "Input",
		PlaceholderText = opts.Placeholder or "Search...",
		PlaceholderColor3 = THEME.TextMuted,
		Text = opts.Default or "",
		ClearTextOnFocus = false,
		Font = FONT_REGULAR,
		TextSize = 12,
		TextColor3 = THEME.TextPrimary,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = shellFrame,
	})

	local function emit()
		if opts.Callback then
			local ok, err = pcall(opts.Callback, box.Text)
			if not ok then
				warn("[decayclient] search Callback failed: " .. tostring(err))
			end
		end
	end

	box:GetPropertyChangedSignal("Text"):Connect(emit)

	return {
		Object = shell.Card,
		GetText = function()
			return box.Text
		end,
		SetText = function(text)
			box.Text = tostring(text or "")
		end,
	}
end

-- A single-select segmented control (sort / mode). Options may be strings or
-- { Label = "...", Value = ... } tables. Calls opts.Callback(value, label).
function Tab:AddSegmented(opts)
	opts = opts or {}
	local scope = self.Scope
	local options = opts.Options or {}
	local selected = opts.Default
	local shell = self:_card(80, nil)
	self:_register(shell.Card, opts.Title or "Mode")

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "Mode",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -32, 0, 36),
	})

	local row = scope:New("Frame")({
		Name = "Segments",
		Position = UDim2.fromOffset(12, 38),
		Size = UDim2.new(1, -24, 0, 30),
		BackgroundColor3 = THEME.InputBg,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 8) }),
			scope:New("UIListLayout")({
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
		},
	})

	local entries = {}
	local function refresh()
		for _, entry in ipairs(entries) do
			local on = entry.value == selected
			entry.button.BackgroundColor3 = on and THEME.AccentPrimary or THEME.CardBg
			entry.button.BackgroundTransparency = on and 0.1 or 0.55
			entry.text.TextColor3 = on and THEME.TextPrimary or THEME.TextMuted
		end
	end

	for index, option in ipairs(options) do
		local label = type(option) == "table" and option.Label or tostring(option)
		local value = type(option) == "table" and option.Value or option
		local width = math.max(44, #tostring(label) * 7 + 18)
		local button = scope:New("TextButton")({
			Name = "Segment" .. index,
			LayoutOrder = index,
			Size = UDim2.fromOffset(width, 24),
			BackgroundColor3 = THEME.CardBg,
			BackgroundTransparency = 0.55,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Text = "",
			Parent = row,
			[scope.Children] = {
				scope:New("UICorner")({ CornerRadius = UDim.new(0, 6) }),
			},
		})
		local text = addText(scope, button, {
			Name = "Text",
			Text = tostring(label),
			Font = FONT_MEDIUM,
			TextSize = 10,
			TextColor3 = THEME.TextMuted,
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		button.Activated:Connect(function()
			selected = value
			refresh()
			if opts.Callback then
				local ok, err = pcall(opts.Callback, value, label)
				if not ok then
					warn("[decayclient] segment Callback failed: " .. tostring(err))
				end
			end
		end)
		table.insert(entries, { value = value, label = label, button = button, text = text })
	end

	refresh()
	return {
		Object = shell.Card,
		SetValue = function(value)
			selected = value
			refresh()
		end,
		GetValue = function()
			return selected
		end,
	}
end

-- A row of multi-select chips (used for base filters).
function Tab:AddChipRow(opts)
	opts = opts or {}
	local scope = self.Scope
	local options = opts.Options or {}
	local selected = {}
	for _, name in ipairs(opts.Selected or {}) do
		selected[name] = true
	end
	local shell = self:_card(82, nil)
	self:_register(shell.Card, opts.Title or "Filters")

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "Filters",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -32, 0, 36),
	})

	local row = scope:New("Frame")({
		Name = "Chips",
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.new(1, -28, 0, 28),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UIListLayout")({
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
		},
	})

	local buttons = {}
	local function refresh()
		for _, entry in ipairs(buttons) do
			local on = selected[entry.name] == true
			entry.button.BackgroundColor3 = on and THEME.AccentPrimary or THEME.CardBg
			entry.button.BackgroundTransparency = on and 0.12 or 0.05
			entry.label.TextColor3 = on and THEME.TextPrimary or THEME.TextMuted
			entry.stroke.Color = on and THEME.AccentGlow or THEME.StrokeColor
			entry.stroke.Transparency = on and 0.2 or THEME.StrokeIdle
		end
	end

	for index, name in ipairs(options) do
		local width = math.max(52, #tostring(name) * 8 + 22)
		local button = scope:New("TextButton")({
			Name = "Chip" .. index,
			LayoutOrder = index,
			Size = UDim2.fromOffset(width, 26),
			BackgroundColor3 = THEME.CardBg,
			BackgroundTransparency = 0.05,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Text = "",
			Parent = row,
			[scope.Children] = {
				scope:New("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			},
		})
		local stroke = scope:New("UIStroke")({
			Color = THEME.StrokeColor,
			Transparency = THEME.StrokeIdle,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = button,
		})
		local label = addText(scope, button, {
			Name = "Text",
			Text = tostring(name),
			Font = FONT_MEDIUM,
			TextSize = 11,
			TextColor3 = THEME.TextMuted,
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		button.Activated:Connect(function()
			selected[name] = not selected[name]
			refresh()
			if opts.OnClick then
				opts.OnClick(name, selected[name], selected)
			end
		end)
		table.insert(buttons, { name = name, button = button, label = label, stroke = stroke })
	end

	refresh()
	return {
		Object = shell.Card,
		SetSelected = function(set)
			selected = {}
			for _, name in ipairs(set or {}) do
				selected[name] = true
			end
			refresh()
		end,
		GetSelected = function()
			return selected
		end,
	}
end

-- A vertical list of rich cards (icon + title + subtitle + meta), scrolls with
-- the tab. Hover calls OnHover(card), click calls OnClick(card).
function Tab:AddCardGrid(opts)
	opts = opts or {}
	local scope = self.Scope
	local cardHeight = opts.CardHeight or 64
	local gap = opts.Gap or 6
	local shell = self:_card(44 + cardHeight + 10, nil)
	self:_register(shell.Card, opts.Title or "Cards")

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "Cards",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -120, 0, 40),
	})
	local countLabel = addText(scope, shell.Card, {
		Name = "Count",
		Text = "0",
		Font = FONT_MONO,
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -16, 0, 0),
		Size = UDim2.fromOffset(80, 40),
	})

	local list = scope:New("Frame")({
		Name = "Cards",
		Position = UDim2.fromOffset(12, 42),
		Size = UDim2.new(1, -20, 0, cardHeight),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UIListLayout")({
				Padding = UDim.new(0, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
				FillDirection = Enum.FillDirection.Vertical,
			}),
		},
	})

	local live = {}

	local function clear()
		for _, entry in ipairs(live) do
			pcall(function()
				entry.frame:Destroy()
			end)
		end
		live = {}
	end

	local function setCards(cards, total)
		clear()
		cards = cards or {}
		total = total or #cards
		for index, data in ipairs(cards) do
			local card = Instance.new("TextButton")
			card.Name = "ItemCard" .. index
			card.LayoutOrder = index
			card.Size = UDim2.new(1, 0, 0, cardHeight)
			card.BackgroundColor3 = data.Selected and THEME.CardHover or THEME.CardBg
			card.BackgroundTransparency = data.Selected and 0.25 or 0.02
			card.BorderSizePixel = 0
			card.AutoButtonColor = false
			card.Text = ""
			card.ClipsDescendants = true
			card.Parent = list

			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 10)
			corner.Parent = card

			local stroke = Instance.new("UIStroke")
			stroke.Color = data.Selected and THEME.AccentPrimary or THEME.StrokeColor
			stroke.Transparency = data.Selected and 0.1 or THEME.StrokeIdle
			stroke.Thickness = data.Selected and 1.6 or 1
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = card

			if data.Selected then
				local bar = Instance.new("Frame")
				bar.Name = "SelectedBar"
				bar.AnchorPoint = Vector2.new(0, 0.5)
				bar.Position = UDim2.new(0, 4, 0.5, 0)
				bar.Size = UDim2.new(0, 3, 1, -18)
				bar.BackgroundColor3 = THEME.AccentPrimary
				bar.BorderSizePixel = 0
				bar.Parent = card
				local barCorner = Instance.new("UICorner")
				barCorner.CornerRadius = UDim.new(1, 0)
				barCorner.Parent = bar
			end

			local icon = Instance.new("ImageLabel")
			icon.Name = "Icon"
			icon.BackgroundColor3 = THEME.InputBg
			icon.BackgroundTransparency = 0.15
			icon.Position = UDim2.fromOffset(12, (cardHeight - 44) / 2)
			icon.Size = UDim2.fromOffset(44, 44)
			icon.Image = data.Icon or ""
			icon.ScaleType = Enum.ScaleType.Fit
			icon.BorderSizePixel = 0
			icon.Parent = card
			local iconCorner = Instance.new("UICorner")
			iconCorner.CornerRadius = UDim.new(0, 8)
			iconCorner.Parent = icon

			local title = Instance.new("TextLabel")
			title.Name = "Title"
			title.BackgroundTransparency = 1
			title.Position = UDim2.fromOffset(66, 7)
			title.Size = UDim2.new(1, -140, 0, 18)
			title.Font = FONT_MEDIUM
			title.TextSize = 13
			title.TextColor3 = THEME.TextPrimary
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.TextTruncate = Enum.TextTruncate.AtEnd
			title.Text = tostring(data.Title or "")
			title.Parent = card

			local subtitle = Instance.new("TextLabel")
			subtitle.Name = "Subtitle"
			subtitle.BackgroundTransparency = 1
			subtitle.Position = UDim2.fromOffset(66, 26)
			subtitle.Size = UDim2.new(1, -140, 0, 14)
			subtitle.Font = FONT_REGULAR
			subtitle.TextSize = 10
			subtitle.TextColor3 = THEME.TextMuted
			subtitle.TextXAlignment = Enum.TextXAlignment.Left
			subtitle.TextTruncate = Enum.TextTruncate.AtEnd
			subtitle.Text = tostring(data.Subtitle or "")
			subtitle.Parent = card

			local meta = Instance.new("TextLabel")
			meta.Name = "Meta"
			meta.AnchorPoint = Vector2.new(1, 0)
			meta.Position = UDim2.new(1, -12, 0, 7)
			meta.Size = UDim2.fromOffset(72, 20)
			meta.BackgroundTransparency = 1
			meta.Font = FONT_MONO
			meta.TextSize = 11
			meta.TextColor3 = data.MetaColor or THEME.AccentGlow
			meta.TextXAlignment = Enum.TextXAlignment.Right
			meta.TextTruncate = Enum.TextTruncate.AtEnd
			meta.Text = tostring(data.Meta or "")
			meta.Parent = card

			local hint = Instance.new("TextLabel")
			hint.Name = "Hint"
			hint.BackgroundTransparency = 1
			hint.Position = UDim2.fromOffset(66, 42)
			hint.Size = UDim2.new(1, -140, 0, 12)
			hint.Font = FONT_REGULAR
			hint.TextSize = 9
			hint.TextColor3 = data.Danger or THEME.TextMuted
			hint.TextXAlignment = Enum.TextXAlignment.Left
			hint.TextTruncate = Enum.TextTruncate.AtEnd
			hint.Text = tostring(data.Hint or "")
			hint.Parent = card

			card.MouseEnter:Connect(function()
				if not data.Selected then
					card.BackgroundColor3 = THEME.CardHover
				end
				stroke.Transparency = 0.6
				if opts.OnHover then
					local ok, err = pcall(opts.OnHover, data, index)
					if not ok then
						warn("[decayclient] card OnHover failed: " .. tostring(err))
					end
				end
			end)
			card.MouseLeave:Connect(function()
				if not data.Selected then
					card.BackgroundColor3 = THEME.CardBg
				end
				stroke.Transparency = data.Selected and 0.1 or THEME.StrokeIdle
			end)
			card.Activated:Connect(function()
				if opts.OnClick then
					local ok, err = pcall(opts.OnClick, data, index)
					if not ok then
						warn("[decayclient] card OnClick failed: " .. tostring(err))
					end
				end
			end)

			table.insert(live, { frame = card })
		end
		list.Size = UDim2.new(1, -20, 0, #cards * (cardHeight + gap))
		shell.Card.Size = UDim2.new(1, -8, 0, 44 + #cards * (cardHeight + gap) + 10)
		countLabel.Text = total > #cards and (#cards .. "/" .. total) or tostring(total)
	end

	setCards({})

	return {
		Object = shell.Card,
		SetCards = setCards,
	}
end

-- A square radar/minimap: background image (optional) + live markers.
-- Marker coords are -1..1 relative to the radar, 0,0 = centre.
function Tab:AddRadar(opts)
	opts = opts or {}
	local scope = self.Scope
	local size = opts.Size or 220
	local shell = self:_card(size + 38, nil)
	self:_register(shell.Card, opts.Title or "Radar")

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "Radar",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -140, 0, 36),
	})

	local rangeLabel = addText(scope, shell.Card, {
		Name = "Range",
		Text = "300m",
		Font = FONT_MONO,
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -16, 0, 0),
		Size = UDim2.fromOffset(100, 36),
	})

	local square = scope:New("Frame")({
		Name = "Radar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 38),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = THEME.InputBg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 10) }),
			scope:New("UIStroke")({
				Color = THEME.StrokeColor,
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
		BackgroundColor3 = THEME.TrackOff,
		BackgroundTransparency = 0.65,
		BorderSizePixel = 0,
		Parent = markers,
	})
	scope:New("Frame")({
		Name = "CrossV",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = THEME.TrackOff,
		BackgroundTransparency = 0.65,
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
				Color = THEME.TrackOff,
				Transparency = 0.6,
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
			dot.BackgroundColor3 = marker.Color or THEME.AccentPrimary
			dot.BorderSizePixel = 0
			dot.Parent = markers
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = dot
			table.insert(liveMarkers, dot)
		end
	end

	return {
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
end

-- A grid of inventory-style slots (icon + name + danger outline + count).
function Tab:AddSlotGrid(opts)
	opts = opts or {}
	local scope = self.Scope
	local columns = opts.Columns or 5
	local cell = opts.Cell or 54
	local gap = opts.Gap or 6
	local shell = self:_card(44 + cell + 12, nil)
	self:_register(shell.Card, opts.Title or "Slots")

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "Slots",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -120, 0, 40),
	})
	local countLabel = addText(scope, shell.Card, {
		Name = "Count",
		Text = "0",
		Font = FONT_MONO,
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -16, 0, 0),
		Size = UDim2.fromOffset(80, 40),
	})

	local grid = scope:New("Frame")({
		Name = "Grid",
		Position = UDim2.fromOffset(14, 44),
		Size = UDim2.new(1, -24, 0, cell),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UIGridLayout")({
				CellSize = UDim2.fromOffset(cell, cell),
				CellPadding = UDim2.fromOffset(gap, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
				FillDirection = Enum.FillDirection.Horizontal,
			}),
		},
	})

	local live = {}

	local function clear()
		for _, entry in ipairs(live) do
			pcall(function()
				entry.frame:Destroy()
			end)
		end
		live = {}
	end

	local function setSlots(slots)
		clear()
		slots = slots or {}
		for index, slot in ipairs(slots) do
			local frame = Instance.new("TextButton")
			frame.Name = "Slot" .. index
			frame.LayoutOrder = index
			frame.Size = UDim2.fromOffset(cell, cell)
			frame.BackgroundColor3 = THEME.CardBg
			frame.BackgroundTransparency = 0.05
			frame.BorderSizePixel = 0
			frame.AutoButtonColor = false
			frame.Text = ""
			frame.Parent = grid

			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 10)
			corner.Parent = frame

			local stroke = Instance.new("UIStroke")
			stroke.Color = slot.Danger or THEME.TrackOff
			stroke.Thickness = slot.Selected and 2 or 1.5
			stroke.Transparency = slot.Danger and 0.1 or 0.8
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = frame

			local icon = Instance.new("ImageLabel")
			icon.Name = "Icon"
			icon.BackgroundTransparency = 1
			icon.BorderSizePixel = 0
			icon.Size = UDim2.fromOffset(cell - 22, cell - 22)
			icon.Position = UDim2.fromOffset(11, 6)
			icon.Image = slot.Icon or ""
			icon.ScaleType = Enum.ScaleType.Fit
			icon.Parent = frame

			local nameLabel = Instance.new("TextLabel")
			nameLabel.Name = "Name"
			nameLabel.BackgroundTransparency = 1
			nameLabel.Position = UDim2.fromOffset(3, cell - 15)
			nameLabel.Size = UDim2.new(1, -6, 0, 12)
			nameLabel.Font = FONT_REGULAR
			nameLabel.TextSize = 8
			nameLabel.TextColor3 = slot.Danger and THEME.TextPrimary or THEME.TextMuted
			nameLabel.TextXAlignment = Enum.TextXAlignment.Center
			nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
			nameLabel.Text = tostring(slot.Name or "")
			nameLabel.Parent = frame

			if slot.Count and slot.Count > 1 then
				local count = Instance.new("TextLabel")
				count.Name = "Amount"
				count.AnchorPoint = Vector2.new(1, 0)
				count.Position = UDim2.new(1, -4, 0, 3)
				count.Size = UDim2.fromOffset(30, 12)
				count.BackgroundTransparency = 1
				count.Font = FONT_MONO
				count.TextSize = 9
				count.TextColor3 = THEME.TextPrimary
				count.TextXAlignment = Enum.TextXAlignment.Right
				count.Text = "x" .. tostring(slot.Count)
				count.Parent = frame
			end

			if slot.Danger then
				local bar = Instance.new("Frame")
				bar.Name = "DangerBar"
				bar.AnchorPoint = Vector2.new(0.5, 1)
				bar.Position = UDim2.new(0.5, 0, 1, -3)
				bar.Size = UDim2.new(1, -18, 0, 2)
				bar.BackgroundColor3 = slot.Danger
				bar.BackgroundTransparency = 0.2
				bar.BorderSizePixel = 0
				bar.Parent = frame
				local barCorner = Instance.new("UICorner")
				barCorner.CornerRadius = UDim.new(1, 0)
				barCorner.Parent = bar
			end

			if slot.Selected then
				local badge = Instance.new("TextLabel")
				badge.Name = "Check"
				badge.Position = UDim2.fromOffset(3, 3)
				badge.Size = UDim2.fromOffset(15, 15)
				badge.BackgroundColor3 = THEME.AccentPrimary
				badge.BackgroundTransparency = 0.05
				badge.BorderSizePixel = 0
				badge.Font = FONT_BOLD
				badge.TextSize = 10
				badge.TextColor3 = THEME.TextPrimary
				badge.Text = "✓"
				badge.Parent = frame
				local badgeCorner = Instance.new("UICorner")
				badgeCorner.CornerRadius = UDim.new(1, 0)
				badgeCorner.Parent = badge
			end

			frame.Activated:Connect(function()
				for otherIndex, entry in ipairs(live) do
					entry.stroke.Thickness = (otherIndex == index) and 2 or 1.5
				end
				if opts.OnClick then
					local ok, err = pcall(opts.OnClick, slot, index)
					if not ok then
						warn("[decayclient] slot OnClick failed: " .. tostring(err))
					end
				end
			end)

			table.insert(live, { frame = frame, stroke = stroke })
		end

		local rows = math.max(1, math.ceil(math.max(#slots, 1) / columns))
		local gridHeight = rows * cell + (rows - 1) * gap
		grid.Size = UDim2.new(1, -24, 0, gridHeight)
		shell.Card.Size = UDim2.new(1, -8, 0, 44 + gridHeight + 12)
		countLabel.Text = tostring(#slots)
	end

	setSlots({})

	return {
		Object = shell.Card,
		SetSlots = setSlots,
	}
end

-- A square 3D model preview (ViewportFrame + WorldModel). SetModel(source)
-- clones any Tool/Model into the frame and frames it with a camera.
function Tab:AddModelView(opts)
	opts = opts or {}
	local scope = self.Scope
	local size = opts.Size or 170
	local shell = self:_card(size + 38, nil)
	self:_register(shell.Card, opts.Title or "Model")

	addText(scope, shell.Card, {
		Name = "Header",
		Text = opts.Title or "Model",
		Font = FONT_MEDIUM,
		TextSize = 13,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -130, 0, 36),
	})

	local modelLabel = addText(scope, shell.Card, {
		Name = "ModelLabel",
		Text = opts.Text or "no held item",
		Font = FONT_MONO,
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -16, 0, 0),
		Size = UDim2.fromOffset(140, 36),
	})

	local frame = scope:New("ViewportFrame")({
		Name = "Viewport",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 38),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = THEME.InputBg,
		BorderSizePixel = 0,
		Ambient = Color3.fromRGB(200, 200, 200),
		LightDirection = Vector3.new(-0.4, -1, -0.3),
		Parent = shell.Card,
		[scope.Children] = {
			scope:New("UICorner")({ CornerRadius = UDim.new(0, 10) }),
			scope:New("UIStroke")({
				Color = THEME.StrokeColor,
				Transparency = 0.9,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		},
	})

	local world = scope:New("WorldModel")({ Name = "World", Parent = frame })
	local camera = scope:New("Camera")({ Name = "PreviewCamera", Parent = frame })
	frame.CurrentCamera = camera

	local empty = addText(scope, shell.Card, {
		Name = "Empty",
		Text = "no held item",
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Position = UDim2.new(0.5, 0, 0, 38),
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(size, size),
	})

	local function clearModel()
		for _, child in ipairs(world:GetChildren()) do
			pcall(function()
				child:Destroy()
			end)
		end
	end

	local function setModel(source)
		clearModel()
		if source == nil then
			empty.Visible = true
			modelLabel.Text = "no held item"
			return false
		end
		local ok, sourceClone = pcall(function()
			return source:Clone()
		end)
		if not ok or sourceClone == nil then
			empty.Visible = true
			modelLabel.Text = "model unavailable"
			return false
		end

		-- Tools are not guaranteed to render inside a WorldModel, so keep only
		-- their anchored base parts in a plain Model (positions are preserved).
		local clone = Instance.new("Model")
		clone.Name = tostring(source.Name)
		local found = false
		for _, descendant in ipairs(sourceClone:GetDescendants()) do
			if descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.Parent = clone
				found = true
			elseif descendant:IsA("Script") or descendant:IsA("LocalScript") or descendant:IsA("ModuleScript") then
				descendant:Destroy()
			elseif descendant:IsA("Sound") or descendant:IsA("PointLight") or descendant:IsA("SpotLight") or descendant:IsA("SurfaceLight") then
				descendant:Destroy()
			end
		end
		sourceClone:Destroy()
		if not found then
			empty.Visible = true
			modelLabel.Text = "model empty"
			return false
		end

		local minX, minY, minZ = math.huge, math.huge, math.huge
		local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
		for _, part in ipairs(clone:GetDescendants()) do
			if part:IsA("BasePart") then
				local position, partSize = part.Position, part.Size
				minX = math.min(minX, position.X - partSize.X / 2)
				minY = math.min(minY, position.Y - partSize.Y / 2)
				minZ = math.min(minZ, position.Z - partSize.Z / 2)
				maxX = math.max(maxX, position.X + partSize.X / 2)
				maxY = math.max(maxY, position.Y + partSize.Y / 2)
				maxZ = math.max(maxZ, position.Z + partSize.Z / 2)
			end
		end

		clone.Parent = world
		local center = Vector3.new((minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2)
		local extent = math.max(maxX - minX, maxY - minY, maxZ - minZ)
		local distance = math.max(extent * 1.6, 3)
		camera.CFrame = CFrame.lookAt(
			center + Vector3.new(distance * 0.65, distance * 0.45, distance * 0.85),
			center
		)
		empty.Visible = false
		modelLabel.Text = tostring(source.Name)
		return true
	end

	return {
		Object = shell.Card,
		SetModel = function(_, source)
			return setModel(source)
		end,
		SetLabel = function(_, text)
			modelLabel.Text = tostring(text)
		end,
		Clear = function()
			setModel(nil)
		end,
	}
end

return Library
