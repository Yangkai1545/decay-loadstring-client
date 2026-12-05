--!nonstrict
--[[
	decay client -- main client script
	Loads the UI library (Fusion 0.3) and runs the Visuals + Combat features.
	Movement features are intentionally not included (anti-cheat).

	Everything client-side: ESP billboards, player outlines, fullbright, aim assist.
	No game remotes are fired.
]]

local CONFIG = {
	BASE_URL = "https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/",
	UI_LIB = "ui_lib.lua",
	PANEL_NAME = "decay client",
	PANEL_SUBTITLE = "by haloki",
}

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
if LocalPlayer == nil then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

-- single-instance guard ------------------------------------------------------
local genv = getgenv
local previous = genv and genv().DecayClient
if previous and type(previous.Unload) == "function" then
	pcall(previous.Unload)
end

-- theme (mirrors ui_lib.lua) -------------------------------------------------
local THEME = {
	TextPrimary = "#F5F5F7",
	TextMuted = "#8E8E93",
	AccentBlue = "#0A84FF",
	AccentGreen = "#34C759",
	AccentRed = "#FF453A",
}

local ESP_COLORS = {
	ally = Color3.fromHex("#34C759"),
	enemy = Color3.fromHex("#0A84FF"),
	danger = Color3.fromHex("#FF453A"),
	sleeper = Color3.fromRGB(200, 170, 90),
	body = Color3.fromRGB(170, 90, 90),
	loot = Color3.fromRGB(120, 190, 255),
}

-- gui host -------------------------------------------------------------------
local function createScreenGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "decayclient"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 100

	local parent
	if gethui then
		local ok, result = pcall(gethui)
		if ok then
			parent = result
		end
	end
	if parent == nil then
		local ok, coreGui = pcall(function()
			return game:GetService("CoreGui")
		end)
		if ok then
			parent = coreGui
		end
	end
	if parent == nil then
		parent = LocalPlayer:WaitForChild("PlayerGui")
	end

	local ok = pcall(function()
		gui.Parent = parent
	end)
	if not ok then
		gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	end
	return gui
end

local gui = createScreenGui()

-- shared state ---------------------------------------------------------------
local connections = {}
local state = {
	playerESP = false,
	highlight = false,
	sleeperESP = false,
	bodyESP = false,
	lootESP = false,
	fullbright = false,
	showDistance = true,
	showHealth = true,
	aimbot = false,
	aimFOV = 260,
	aimSmooth = 6,
	aimTeamCheck = true,
	aimVisible = true,
	aimPart = "Head",
	fovCircle = false,
}

local function track(connection)
	table.insert(connections, connection)
	return connection
end

local function teamOf(player)
	local value = player:FindFirstChild("CustomTeam")
	if value and value:IsA("ValueBase") then
		return value.Value
	end
	return nil
end

local function sameTeam(player)
	if player == LocalPlayer then
		return true
	end
	local mine = teamOf(LocalPlayer)
	local theirs = teamOf(player)
	if mine == nil or theirs == nil then
		return false
	end
	return mine == theirs
end

local function studsBetween(a, b)
	return math.floor((a - b).Magnitude)
end

local function isAlive(player)
	local character = player.Character
	if character == nil then
		return false, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false, character
	end
	return true, character
end

-- ESP: players ---------------------------------------------------------------
local playerBills = {}
local playerHighlights = {}

local function removePlayerEsp(player)
	local bill = playerBills[player]
	if bill and bill.gui then
		pcall(function()
			bill.gui:Destroy()
		end)
	end
	playerBills[player] = nil

	local highlight = playerHighlights[player]
	if highlight then
		pcall(function()
			highlight:Destroy()
		end)
	end
	playerHighlights[player] = nil
end

local function buildPlayerEsp(player)
	removePlayerEsp(player)
	if player == LocalPlayer then
		return
	end

	local alive, character = isAlive(player)
	if not alive or character == nil then
		return
	end

	local head = character:FindFirstChild("Head")
	if head == nil then
		return
	end

	if state.playerESP then
		local bill = Instance.new("BillboardGui")
		bill.Name = "decay_esp"
		bill.AlwaysOnTop = true
		bill.Size = UDim2.fromOffset(180, 44)
		bill.StudsOffset = Vector3.new(0, 2.1, 0)
		bill.MaxDistance = 2000
		bill.LightInfluence = 0
		bill.Adornee = head
		bill.ResetOnSpawn = false

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.BuilderSansMedium
		label.RichText = true
		label.TextWrapped = true
		label.TextScaled = true
		label.TextColor3 = Color3.fromHex(THEME.TextPrimary)
		label.Text = ""
		label.Parent = bill

		local constraint = Instance.new("UITextSizeConstraint")
		constraint.MinTextSize = 10
		constraint.MaxTextSize = 14
		constraint.Parent = label

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = 1.2
		stroke.Transparency = 0.25
		stroke.Parent = label

		bill.Parent = head
		playerBills[player] = { gui = bill, label = label }
	end

	if state.highlight then
		local highlight = Instance.new("Highlight")
		highlight.Name = "decay_highlight"
		highlight.FillTransparency = 1
		highlight.OutlineTransparency = 0
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.OutlineColor = sameTeam(player) and ESP_COLORS.ally or ESP_COLORS.enemy
		highlight.Adornee = character
		highlight.Parent = character
		playerHighlights[player] = highlight
	end
end

local function refreshAllPlayers()
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			buildPlayerEsp(player)
		end
	end
end

local function clearPlayerEsp()
	for player in pairs(playerBills) do
		removePlayerEsp(player)
	end
	for player in pairs(playerHighlights) do
		removePlayerEsp(player)
	end
end

-- ESP: world objects (sleepers, body bags, loot) ------------------------------
local objectBills = {}

local OBJECT_CATEGORIES = {
	sleeper = {
		names = { "Sleeper" },
		color = ESP_COLORS.sleeper,
	},
	body = {
		names = { "BodyBag" },
		color = ESP_COLORS.body,
	},
	loot = {
		names = { "Wooden Crate", "Military Crate", "Food Crate", "Locked Crate", "Barrel", "Supply Drop", "Drop Stash" },
		color = ESP_COLORS.loot,
	},
}

local function clearObjectEsp()
	for _, entry in pairs(objectBills) do
		if entry.gui then
			pcall(function()
				entry.gui:Destroy()
			end)
		end
	end
	objectBills = {}
end

local function collectTargets(category)
	local config = OBJECT_CATEGORIES[category]
	if config == nil then
		return {}
	end
	local nameSet = {}
	for _, name in ipairs(config.names) do
		nameSet[name] = true
	end

	local found = {}
	local roots = {
		workspace:FindFirstChild("SleepingPlayers"),
		workspace:FindFirstChild("BodyBag"),
		workspace:FindFirstChild("Airdrops"),
		workspace:FindFirstChild("Supply Drop"),
		workspace:FindFirstChild("PlayerBuiltStructures"),
		workspace:FindFirstChild("GeneratedMonuments"),
		workspace:FindFirstChild("Junkpiles"),
	}

	for _, root in ipairs(roots) do
		if root then
			if root:IsA("Model") then
				if nameSet[root.Name] then
					table.insert(found, root)
				end
			else
				for _, descendant in ipairs(root:GetDescendants()) do
					if nameSet[descendant.Name] and (descendant:IsA("BasePart") or descendant:IsA("Model")) then
						table.insert(found, descendant)
					end
				end
			end
		end
	end
	return found
end

local function labelFor(category, instance)
	if category == "sleeper" then
		local name = instance:FindFirstChild("PlayerName")
		return name and name.Value or "Sleeper"
	end
	if category == "body" then
		local name = instance:FindFirstChild("PlayerName")
		return name and name.Value or "Body Bag"
	end
	return instance.Name
end

local function buildObjectEsp(category, color)
	local targets = collectTargets(category)
	for _, instance in ipairs(targets) do
		if objectBills[instance] == nil then
			local adornee = instance
			if instance:IsA("Model") then
				adornee = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
			end
			if adornee then
				local bill = Instance.new("BillboardGui")
				bill.Name = "decay_obj_" .. category
				bill.AlwaysOnTop = true
				bill.Size = UDim2.fromOffset(160, 16)
				bill.StudsOffset = Vector3.new(0, 1.6, 0)
				bill.MaxDistance = 1500
				bill.LightInfluence = 0
				bill.Adornee = adornee
				bill.ResetOnSpawn = false

				local label = Instance.new("TextLabel")
				label.BackgroundTransparency = 1
				label.Size = UDim2.fromScale(1, 1)
				label.Font = Enum.Font.BuilderSansMedium
				label.TextSize = 12
				label.TextColor3 = color
				label.Text = labelFor(category, instance)
				label.Parent = bill

				local stroke = Instance.new("UIStroke")
				stroke.Color = Color3.new(0, 0, 0)
				stroke.Thickness = 1
				stroke.Transparency = 0.3
				stroke.Parent = label

				bill.Parent = adornee
				objectBills[instance] = { gui = bill, label = label, category = category }
			end
		end
	end
end

-- fullbright ----------------------------------------------------------------
local lightingBackup = nil

local function setFullbright(enabled)
	if enabled then
		if lightingBackup == nil then
			lightingBackup = {
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
				Brightness = Lighting.Brightness,
				FogEnd = Lighting.FogEnd,
				GlobalShadows = Lighting.GlobalShadows,
			}
		end
		Lighting.Ambient = Color3.new(1, 1, 1)
		Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
		Lighting.Brightness = 2
		Lighting.FogEnd = 100000
		Lighting.GlobalShadows = false
	elseif lightingBackup then
		Lighting.Ambient = lightingBackup.Ambient
		Lighting.OutdoorAmbient = lightingBackup.OutdoorAmbient
		Lighting.Brightness = lightingBackup.Brightness
		Lighting.FogEnd = lightingBackup.FogEnd
		Lighting.GlobalShadows = lightingBackup.GlobalShadows
		lightingBackup = nil
	end
end

-- aim ------------------------------------------------------------------------
local aimConnection = nil
local aimBindName = "decay-client-aim"

local function isVisible(targetPart)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return false
	end
	local origin = camera.CFrame.Position
	local direction = (targetPart.Position - origin)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character }
	params.IgnoreWater = true
	local result = workspace:Raycast(origin, direction, params)
	if result == nil then
		return true
	end
	return result.Instance:IsDescendantOf(targetPart.Parent)
end

local function findTarget()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil, nil
	end

	local viewport = camera.ViewportSize
	local center = Vector2.new(viewport.X / 2, viewport.Y / 2)
	local best, bestDistance = nil, math.huge

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local alive, character = isAlive(player)
			if alive and character then
				if not (state.aimTeamCheck and sameTeam(player)) then
					local part = character:FindFirstChild(state.aimPart)
					if part == nil then
						part = character:FindFirstChild("Head")
					end
					if part then
						if not state.aimVisible or isVisible(part) then
							local screen, onScreen = camera:WorldToViewportPoint(part.Position)
							if onScreen and screen.Z > 0 then
								local delta = Vector2.new(screen.X, screen.Y) - center
								local magnitude = delta.Magnitude
								if magnitude <= state.aimFOV and magnitude < bestDistance then
									best = part
									bestDistance = magnitude
								end
							end
						end
					end
				end
			end
		end
	end
	return best, bestDistance
end

local function startAim()
	if aimConnection ~= nil then
		return
	end
	aimConnection = true
	RunService:BindToRenderStep(aimBindName, Enum.RenderPriority.Camera.Value + 1, function(dt)
		if not state.aimbot then
			return
		end
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local target = findTarget()
		if target == nil then
			return
		end
		local goal = CFrame.new(camera.CFrame.Position, target.Position)
		local alpha = math.clamp(dt * (12 / math.max(state.aimSmooth, 1)), 0, 1)
		camera.CFrame = camera.CFrame:Lerp(goal, alpha)
	end)
end

local function stopAim()
	if aimConnection == nil then
		return
	end
	aimConnection = nil
	pcall(function()
		RunService:UnbindFromRenderStep(aimBindName)
	end)
end

-- FOV circle ----------------------------------------------------------------
local fovFrame = Instance.new("Frame")
fovFrame.Name = "decay_fov"
fovFrame.AnchorPoint = Vector2.new(0.5, 0.5)
fovFrame.Position = UDim2.fromScale(0.5, 0.5)
fovFrame.BackgroundTransparency = 1
fovFrame.BorderSizePixel = 0
fovFrame.Visible = false
fovFrame.Parent = gui

local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(1, 0)
fovCorner.Parent = fovFrame

local fovStroke = Instance.new("UIStroke")
fovStroke.Color = Color3.fromHex(THEME.AccentBlue)
fovStroke.Thickness = 1
fovStroke.Transparency = 0.45
fovStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
fovStroke.Parent = fovFrame

local function updateFovCircle()
	local visible = state.fovCircle and state.aimbot
	fovFrame.Visible = visible
	if not visible then
		return
	end
	local diameter = state.aimFOV * 2
	fovFrame.Size = UDim2.fromOffset(diameter, diameter)
	fovStroke.Color = Color3.fromHex(THEME.AccentBlue)
end

-- UI -------------------------------------------------------------------------
local uiUrl = CONFIG.BASE_URL .. CONFIG.UI_LIB .. "?cb=" .. tostring(os.time())
local Library = loadstring(game:HttpGet(uiUrl))()
if type(Library) ~= "table" or type(Library.CreateWindow) ~= "function" then
	error("[decay client] ui_lib.lua did not return the Library table", 0)
end

local window
window = Library:CreateWindow({
	Title = CONFIG.PANEL_NAME,
	Subtitle = CONFIG.PANEL_SUBTITLE,
	Parent = gui,
	OnClose = function()
		if genv and genv().DecayClient then
			genv().DecayClient.Unload()
		end
	end,
})

local visuals = window:AddTab({ Name = "Visuals", Icon = "Eye" })
local combat = window:AddTab({ Name = "Combat", Icon = "Crosshair" })

-- Visuals --------------------------------------------------------------------
visuals:AddToggle({
	Name = "Player ESP",
	Default = false,
	Callback = function(value)
		state.playerESP = value
		if value then
			refreshAllPlayers()
		else
			for player in pairs(playerBills) do
				removePlayerEsp(player)
			end
		end
	end,
})

visuals:AddToggle({
	Name = "Player Outline (Highlight)",
	Default = false,
	Callback = function(value)
		state.highlight = value
		if value then
			refreshAllPlayers()
		else
			for player in pairs(playerHighlights) do
				local highlight = playerHighlights[player]
				if highlight then
					pcall(function()
						highlight:Destroy()
					end)
				end
				playerHighlights[player] = nil
			end
		end
	end,
})

visuals:AddToggle({
	Name = "Show Distance",
	Default = true,
	Callback = function(value)
		state.showDistance = value
	end,
})

visuals:AddToggle({
	Name = "Show Health",
	Default = true,
	Callback = function(value)
		state.showHealth = value
	end,
})

visuals:AddToggle({
	Name = "Sleeper ESP",
	Default = false,
	Callback = function(value)
		state.sleeperESP = value
		if value then
			buildObjectEsp("sleeper", ESP_COLORS.sleeper)
		else
			clearObjectEsp()
		end
	end,
})

visuals:AddToggle({
	Name = "Body Bag ESP",
	Default = false,
	Callback = function(value)
		state.bodyESP = value
		if value then
			buildObjectEsp("body", ESP_COLORS.body)
		else
			clearObjectEsp()
		end
	end,
})

visuals:AddToggle({
	Name = "Loot ESP (crates / drops)",
	Default = false,
	Callback = function(value)
		state.lootESP = value
		if value then
			buildObjectEsp("loot", ESP_COLORS.loot)
		else
			clearObjectEsp()
		end
	end,
})

visuals:AddToggle({
	Name = "Fullbright",
	Default = false,
	Callback = function(value)
		state.fullbright = value
		setFullbright(value)
	end,
})

-- Combat ---------------------------------------------------------------------
combat:AddToggle({
	Name = "Aimbot",
	Default = false,
	Callback = function(value)
		state.aimbot = value
		if value then
			startAim()
		else
			stopAim()
		end
		updateFovCircle()
	end,
})

combat:AddToggle({
	Name = "Show FOV Circle",
	Default = false,
	Callback = function(value)
		state.fovCircle = value
		updateFovCircle()
	end,
})

combat:AddSlider({
	Name = "FOV",
	Min = 50,
	Max = 800,
	Step = 10,
	Default = 260,
	Callback = function(value)
		state.aimFOV = value
		updateFovCircle()
	end,
})

combat:AddSlider({
	Name = "Smoothing",
	Min = 1,
	Max = 20,
	Step = 1,
	Default = 6,
	Callback = function(value)
		state.aimSmooth = value
	end,
})

combat:AddToggle({
	Name = "Team Check",
	Default = true,
	Callback = function(value)
		state.aimTeamCheck = value
	end,
})

combat:AddToggle({
	Name = "Visible Check",
	Default = true,
	Callback = function(value)
		state.aimVisible = value
	end,
})

combat:AddAccordion({
	Name = "Aim Part",
	Options = { "Head", "UpperTorso", "LowerTorso", "HumanoidRootPart" },
	Default = "Head",
	Callback = function(value)
		state.aimPart = value
	end,
})

-- Unload ---------------------------------------------------------------------
local unloaded = false

local function Unload()
	if unloaded then
		return
	end
	unloaded = true

	pcall(stopAim)
	pcall(clearPlayerEsp)
	pcall(clearObjectEsp)

	if state.fullbright then
		pcall(setFullbright, false)
	end

	for _, connection in ipairs(connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	connections = {}

	if window then
		pcall(function()
			window:Destroy()
		end)
	end
	if gui then
		pcall(function()
			gui:Destroy()
		end)
	end
	if genv then
		genv().DecayClient = nil
	end
end

if genv then
	genv().DecayClient = { Unload = Unload }
end

-- runtime loops --------------------------------------------------------------
track(Players.PlayerAdded:Connect(function(player)
	track(player.CharacterAdded:Connect(function()
		task.wait(1)
		buildPlayerEsp(player)
	end))
	if state.playerESP or state.highlight then
		task.defer(buildPlayerEsp, player)
	end
end))

track(Players.PlayerRemoving:Connect(function(player)
	removePlayerEsp(player)
	for instance, entry in pairs(objectBills) do
		if entry.gui and entry.gui.Parent == nil then
			objectBills[instance] = nil
		end
	end
end))

for _, player in ipairs(Players:GetPlayers()) do
	if player ~= LocalPlayer then
		track(player.CharacterAdded:Connect(function()
			task.wait(1)
			buildPlayerEsp(player)
		end))
	end
end

local textAccumulator = 0
local objectAccumulator = 0
local refreshAccumulator = 0

track(RunService.Heartbeat:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end

	textAccumulator = textAccumulator + dt
	objectAccumulator = objectAccumulator + dt
	refreshAccumulator = refreshAccumulator + dt

	-- player text refresh ~10 Hz
	if textAccumulator >= 0.1 then
		textAccumulator = 0
		if state.playerESP then
			local cameraPosition = camera.CFrame.Position
			for player, entry in pairs(playerBills) do
				local alive, character = isAlive(player)
				local head = character and character:FindFirstChild("Head")
				if not alive or head == nil then
					removePlayerEsp(player)
				else
					local parts = {}
					local team = teamOf(player)
					local nameColor = sameTeam(player) and THEME.AccentGreen or THEME.TextPrimary
					table.insert(parts, ('<font color="%s"><b>%s</b></font>'):format(nameColor, player.Name))
					if team ~= nil then
						table.insert(parts, ('<font color="%s">[%s]</font>'):format(THEME.TextMuted, tostring(team)))
					end
					local pieces = {}
					if state.showDistance then
						local distance = studsBetween(cameraPosition, head.Position)
						table.insert(pieces, ('<font color="%s">%dm</font>'):format(THEME.AccentBlue, distance))
					end
					if state.showHealth then
						local humanoid = character:FindFirstChildOfClass("Humanoid")
						if humanoid then
							local hp = math.max(0, math.floor(humanoid.Health))
							local hpColor = hp > 60 and THEME.AccentGreen or (hp > 30 and "#FFC145" or THEME.AccentRed)
							table.insert(pieces, ('<font color="%s">%d HP</font>'):format(hpColor, hp))
						end
					end
					if #pieces > 0 then
						table.insert(parts, table.concat(pieces, " "))
					end
					entry.label.Text = table.concat(parts, "\n")
				end
			end
		end
	end

	-- object ESP refresh ~1 Hz (rescan for new drops / crates)
	if objectAccumulator >= 1 then
		objectAccumulator = 0
		if state.sleeperESP then
			buildObjectEsp("sleeper", ESP_COLORS.sleeper)
		end
		if state.bodyESP then
			buildObjectEsp("body", ESP_COLORS.body)
		end
		if state.lootESP then
			buildObjectEsp("loot", ESP_COLORS.loot)
		end
	end

	-- highlight color refresh ~2 Hz (team can change)
	if refreshAccumulator >= 0.5 then
		refreshAccumulator = 0
		if state.highlight then
			for player, highlight in pairs(playerHighlights) do
				if highlight.Parent == nil then
					playerHighlights[player] = nil
				else
					highlight.OutlineColor = sameTeam(player) and ESP_COLORS.ally or ESP_COLORS.enemy
				end
			end
		end
	end
end))

return {
	Window = window,
	Unload = Unload,
}
