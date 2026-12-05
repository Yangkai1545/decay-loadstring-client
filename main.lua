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

-- gamedata module (bootstrap loads it; main degrades gracefully without it) ---
local GameData = (genv and genv().DecayGameData) or nil

-- theme (mirrors ui_lib.lua) -------------------------------------------------
local THEME = {
	TextPrimary = "#F4F4F6",
	TextMuted = "#7E8299",
	AccentBlue = "#6366F1",
	AccentGreen = "#22C55E",
	AccentRed = "#EF4444",
}

local ESP_COLORS = {
	ally = Color3.fromHex("#22C55E"),
	enemy = Color3.fromHex("#6366F1"),
	danger = Color3.fromHex("#EF4444"),
	sleeper = Color3.fromRGB(180, 184, 204),
	body = Color3.fromRGB(126, 130, 153),
	loot = Color3.fromRGB(129, 140, 248),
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
	heldItemESP = false,
	fullbright = false,
	showDistance = true,
	showHealth = true,
	espTextSize = 9,
	espDistance = 600,
	losRays = false,
	aimbot = false,
	aimFOV = 260,
	aimSmooth = 6,
	aimTeamCheck = true,
	aimVisible = true,
	aimPart = "Head",
	aimSkipWounded = true,
	aimPriority = "Crosshair",
	fovCircle = false,
	-- intel
	radar = true,
	radarRange = 300,
	teamHUD = false,
	survivalHUD = false,
	trackers = false,
	baseScan = {},
	-- world
	structureESP = false,
	resourceESP = false,
	resourceFilter = "All",
	npcESP = false,
	vehicleESP = false,
	lootESP = false,
	lootFilters = {},
	lootSearch = "",
	raidSearch = "",
	raidESP = false,
	baseESP = false,
	baseFilter = {},
	baseFilterAll = false,
	targetBase = nil,
	raidBoxModel = nil,
	-- utility
	perf = false,
	overlay = false,
	itemWorth = false,
}

local function track(connection)
	table.insert(connections, connection)
	return connection
end

local function teamOf(player)
	local value = player:FindFirstChild("CustomTeam")
	if value and value:IsA("ValueBase") then
		local team = tonumber(value.Value)
		-- 0206_HUD.luau: CustomTeam.Value == 0 == no team (not "team zero")
		if team ~= nil and team ~= 0 then
			return team
		end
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

-- display name for a structure material ("High Quality Metal" -> "HQM")
local function shortMaterial(name)
	if name == nil then
		return nil
	end
	local text = tostring(name)
	if text == "High Quality Metal" or text == "HighQualityMetal" then
		return "HQM"
	end
	return text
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

-- 1011_Unified.luau / 1005_Blood.luau: wounded (downed) is a character attribute
local function isWounded(player)
	local character = player and player.Character
	if character == nil then
		return false
	end
	local ok, value = pcall(function()
		return character:GetAttribute("Wounded")
	end)
	return ok and value == true
end

-- ESP: players ---------------------------------------------------------------
local playerBills = {}
local playerHighlights = {}

local function removePlayerBill(player)
	local bill = playerBills[player]
	if bill and bill.gui then
		pcall(function()
			bill.gui:Destroy()
		end)
	end
	playerBills[player] = nil
end

local function removePlayerHighlight(player)
	local highlight = playerHighlights[player]
	if highlight then
		pcall(function()
			highlight:Destroy()
		end)
	end
	playerHighlights[player] = nil
end

local function removePlayerEsp(player)
	removePlayerBill(player)
	removePlayerHighlight(player)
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
		bill.Size = UDim2.fromOffset(150, 30)
		bill.StudsOffset = Vector3.new(0, 2.1, 0)
		bill.MaxDistance = state.espDistance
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
		constraint.MinTextSize = math.max(5, state.espTextSize - 2)
		constraint.MaxTextSize = state.espTextSize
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

-- Keep every player's ESP in sync, independent of one-shot events. This is what
-- fixes players who join, respawn, or stream in later (Head appears after the
-- CharacterAdded handler already ran once).
local function reconcilePlayerEsp()
	for player in pairs(playerBills) do
		if player.Parent == nil then
			removePlayerEsp(player)
		end
	end
	for player in pairs(playerHighlights) do
		if player.Parent == nil then
			removePlayerEsp(player)
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local alive, character = isAlive(player)
			local head = character and character:FindFirstChild("Head")

			if state.playerESP and alive and head then
				local entry = playerBills[player]
				if entry == nil or entry.gui == nil or entry.gui.Parent == nil or entry.gui.Adornee ~= head then
					buildPlayerEsp(player)
				end
			elseif playerBills[player] then
				removePlayerBill(player)
			end

			if state.highlight and alive and character then
				local highlight = playerHighlights[player]
				if highlight == nil or highlight.Parent == nil or highlight.Adornee ~= character then
					buildPlayerEsp(player)
				end
			elseif playerHighlights[player] then
				removePlayerHighlight(player)
			end
		end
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
	local roots = {}
	local function addRoot(instance)
		if instance ~= nil then
			table.insert(roots, instance)
		end
	end
	addRoot(workspace:FindFirstChild("SleepingPlayers"))
	addRoot(workspace:FindFirstChild("BodyBag"))
	addRoot(workspace:FindFirstChild("Airdrops"))
	addRoot(workspace:FindFirstChild("Supply Drop"))
	addRoot(workspace:FindFirstChild("PlayerBuiltStructures"))
	addRoot(workspace:FindFirstChild("GeneratedMonuments"))
	addRoot(workspace:FindFirstChild("Junkpiles"))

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

	-- loot: dropped item models are direct Workspace children with ItemName
	if category == "loot" then
		for _, child in ipairs(workspace:GetChildren()) do
			if child:IsA("Model") and child:FindFirstChild("ItemName") then
				table.insert(found, child)
			end
		end
		if lootFilterActive() then
			local filtered = {}
			for _, instance in ipairs(found) do
				local itemName = instance:FindFirstChild("ItemName")
				local itemValue = itemName and itemName:IsA("ValueBase") and type(itemName.Value) == "string" and itemName.Value or nil
				local include = false
				if itemValue ~= nil then
					include = lootFilterHas(itemValue)
				else
					include = lootFilterMatchesContainer(instance.Name)
				end
				if include then
					table.insert(filtered, instance)
				end
			end
			found = filtered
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
	if category == "loot" then
		local itemName = instance:FindFirstChild("ItemName")
		if itemName and itemName:IsA("ValueBase") and type(itemName.Value) == "string" and itemName.Value ~= "" then
			local amount = instance:FindFirstChild("Amount")
			return itemName.Value .. (amount and type(amount.Value) == "number" and (" x" .. math.floor(amount.Value)) or "")
		end
	end
	return instance.Name
end

local function buildObjectEsp(category, color)
	local targets = collectTargets(category)
	local origin = localPosition()
	for _, instance in ipairs(targets) do
		if objectBills[instance] == nil then
			local adornee = instance
			if instance:IsA("Model") then
				adornee = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
			end
			if adornee then
				local distance = origin and (adornee.Position - origin).Magnitude or 0
				if distance <= state.espDistance then
				local bill = Instance.new("BillboardGui")
				bill.Name = "decay_obj_" .. category
				bill.AlwaysOnTop = true
				bill.Size = UDim2.fromOffset(140, 14)
				bill.StudsOffset = Vector3.new(0, 1.6, 0)
				bill.MaxDistance = state.espDistance
				bill.LightInfluence = 0
				bill.Adornee = adornee
				bill.ResetOnSpawn = false

				local label = Instance.new("TextLabel")
				label.BackgroundTransparency = 1
				label.Size = UDim2.fromScale(1, 1)
				label.Font = Enum.Font.BuilderSansMedium
				label.TextSize = state.espTextSize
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
end

-- loot item multi-select helpers ------------------------------------------------
local function lootFilterActive()
	return next(state.lootFilters) ~= nil
end

local function lootFilterHas(name)
	return type(name) == "string" and state.lootFilters[name] == true
end

local function lootFilterMatchesContainer(containerName)
	if not lootFilterActive() then
		return true
	end
	local typeName = GameData and GameData.lootContainerType and GameData.lootContainerType(containerName)
	if typeName == nil then
		return true
	end
	for item in pairs(state.lootFilters) do
		if GameData and GameData.lootContains and GameData.lootContains(typeName, item) then
			return true
		end
	end
	return false
end

local function lootFilterText()
	local items = {}
	for name in pairs(state.lootFilters) do
		table.insert(items, name)
	end
	table.sort(items)
	if #items == 0 then
		return "Tracking: all loot"
	elseif #items <= 2 then
		return "Tracking: " .. table.concat(items, ", ")
	end
	return "Tracking: " .. #items .. " items"
end

-- fullbright ----------------------------------------------------------------
-- The game's TimeChanger (Players/0268_TimeChanger.luau) tweens Brightness /
-- Ambient / OutdoorAmbient / FogColor and Atmosphere.Density over 10 s and keeps
-- setting ClockTime from the network Time value, so a one-shot write never
-- sticks. This keeps fullbright enforced instead:
--   * remove every Atmosphere (the game keeps a reference and tweens it, so a
--     parentless instance costs nothing visually)
--   * disable PlayerScripts.TimeChanger while fullbright is on
--   * re-apply on any Lighting property change and on a 0.5 s loop
local fullbright = {
	enabled = false,
	applying = false,
	token = 0,
	backup = nil,
	connections = {},
}

local FULLBRIGHT_PROPS = {
	"Brightness",
	"Ambient",
	"OutdoorAmbient",
	"FogEnd",
	"FogStart",
	"FogColor",
	"ClockTime",
	"GlobalShadows",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
	"ExposureCompensation",
}

local function applyFullbright()
	if not fullbright.enabled or fullbright.applying then
		return
	end
	fullbright.applying = true

	pcall(function()
		Lighting.Brightness = 3
		Lighting.Ambient = Color3.new(1, 1, 1)
		Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
		Lighting.FogStart = 0
		Lighting.FogEnd = 100000
		Lighting.FogColor = Color3.new(1, 1, 1)
		Lighting.GlobalShadows = false
		Lighting.EnvironmentDiffuseScale = 1
		Lighting.EnvironmentSpecularScale = 1
		Lighting.ExposureCompensation = 0
		if math.abs(Lighting.ClockTime - 14) > 0.01 then
			Lighting.ClockTime = 14
		end
		for _, child in ipairs(Lighting:GetChildren()) do
			if child:IsA("Atmosphere") then
				table.insert(fullbright.backup.Atmospheres, child)
				child.Parent = nil
			end
		end
	end)

	fullbright.applying = false
end

local function stopFullbright()
	fullbright.enabled = false
	fullbright.token += 1

	for _, connection in ipairs(fullbright.connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	fullbright.connections = {}

	local backup = fullbright.backup
	fullbright.backup = nil
	if backup == nil then
		return
	end

	pcall(function()
		Lighting.Brightness = backup.Brightness
		Lighting.Ambient = backup.Ambient
		Lighting.OutdoorAmbient = backup.OutdoorAmbient
		Lighting.FogStart = backup.FogStart
		Lighting.FogEnd = backup.FogEnd
		Lighting.FogColor = backup.FogColor
		Lighting.GlobalShadows = backup.GlobalShadows
		Lighting.EnvironmentDiffuseScale = backup.EnvironmentDiffuseScale
		Lighting.EnvironmentSpecularScale = backup.EnvironmentSpecularScale
		Lighting.ExposureCompensation = backup.ExposureCompensation
		Lighting.ClockTime = backup.ClockTime
		for _, atmosphere in ipairs(backup.Atmospheres) do
			if atmosphere.Parent == nil then
				atmosphere.Parent = Lighting
			end
		end
		if backup.TimeChanger and backup.TimeChanger.Parent then
			backup.TimeChanger.Disabled = false
		end
	end)
end

local function setFullbright(enabled)
	if enabled then
		if fullbright.enabled then
			return
		end

		local playerScripts = LocalPlayer:FindFirstChild("PlayerScripts")
		local timeChanger = playerScripts and playerScripts:FindFirstChild("TimeChanger")
		fullbright.backup = {
			Brightness = Lighting.Brightness,
			Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient,
			FogStart = Lighting.FogStart,
			FogEnd = Lighting.FogEnd,
			FogColor = Lighting.FogColor,
			GlobalShadows = Lighting.GlobalShadows,
			EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
			EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
			ExposureCompensation = Lighting.ExposureCompensation,
			ClockTime = Lighting.ClockTime,
			Atmospheres = {},
			TimeChanger = timeChanger,
		}
		if timeChanger and timeChanger:IsA("LocalScript") then
			timeChanger.Disabled = true
		end
		fullbright.enabled = true

		for _, prop in ipairs(FULLBRIGHT_PROPS) do
			table.insert(fullbright.connections, Lighting:GetPropertyChangedSignal(prop):Connect(applyFullbright))
		end
		table.insert(fullbright.connections, Lighting.ChildAdded:Connect(function(child)
			if child:IsA("Atmosphere") then
				applyFullbright()
			end
		end))

		applyFullbright()
		fullbright.token += 1
		local token = fullbright.token
		task.spawn(function()
			while fullbright.enabled and fullbright.token == token do
				applyFullbright()
				task.wait(0.5)
			end
		end)
	else
		stopFullbright()
	end
end

-- steady aim ---------------------------------------------------------------
-- Zeroes the game's sway sources while enabled:
--   * GunSystem.ViewmodelMotion.CONFIG (bob / breath / look sway / aim roll)
--   * ItemData Scope.Sway* (so newly equipped scopes start at 0)
--   * tool attributes ScopeSwayAmount / ScopeSwaySpeed / RecoilMultiplier
--   * Humanoid.CameraOffset jitter from HotbarScript.ShakeCamera
-- 0268_TimeChanger-style tween overwrite does not apply here; the game reads the
-- attributes every RenderStep, so setting them repeatedly is stable.
local steadyAim = {
	enabled = false,
	token = 0,
	motionBackup = nil,
	scopeBackup = nil,
	headBobDisabled = {},
	renderBound = false,
}

local STEADY_RENDER_NAME = "decay-steady-aim"

local function steadyDisableHeadBob()
	local character = LocalPlayer.Character
	if character == nil then
		return
	end
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant.Name == "HeadBob" and descendant:IsA("LocalScript") and not descendant.Disabled then
			descendant.Disabled = true
			table.insert(steadyAim.headBobDisabled, descendant)
		end
	end
end

local function steadyZeroCameraOffset()
	local character = LocalPlayer.Character
	if character == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local offset = humanoid.CameraOffset
		if offset ~= nil and offset.Magnitude > 0.00001 then
			humanoid.CameraOffset = Vector3.zero
		end
	end
end

local function steadyRender()
	if not steadyAim.enabled then
		return
	end
	steadyZeroCameraOffset()
end

local STEADY_MOTION_ZERO = {
	"StrafeRoll",
	"StrafeShift",
	"ForwardShift",
	"ForwardTilt",
	"VerticalShift",
	"LandDip",
	"LookYaw",
	"LookPitch",
	"LookMax",
	"BobSpeed",
	"BobAmount",
	"BobRoll",
	"Breath",
	"AimCameraRoll",
}

local function steadyApply()
	if not steadyAim.enabled then
		return
	end
	steadyDisableHeadBob()
	local roots = {}
	local camera = workspace.CurrentCamera
	if camera then
		table.insert(roots, camera)
	end
	local character = LocalPlayer.Character
	if character then
		table.insert(roots, character)
	end
	for _, root in ipairs(roots) do
		for _, instance in ipairs(root:GetDescendants()) do
			if instance:GetAttribute("ScopeSwayAmount") ~= nil then
				pcall(function()
					instance:SetAttribute("ScopeSwayAmount", 0)
					instance:SetAttribute("ScopeSwaySpeed", 0)
					instance:SetAttribute("ScopeSwayMoveMultiplier", 0)
				end)
			end
			if instance:GetAttribute("RecoilMultiplier") ~= nil then
				pcall(function()
					instance:SetAttribute("RecoilMultiplier", 0)
				end)
			end
		end
	end
	if character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			local offset = humanoid.CameraOffset
			if offset ~= nil and offset.Magnitude > 0.0001 then
				humanoid.CameraOffset = Vector3.zero
			end
		end
	end
end

local function steadyAimOn()
	if steadyAim.enabled then
		return
	end
	steadyAim.enabled = true

	local ok, motion = pcall(function()
		local replicated = game:GetService("ReplicatedStorage")
		local gunSystem = replicated:FindFirstChild("GunSystem")
		local module = gunSystem and gunSystem:FindFirstChild("ViewmodelMotion")
		return module and require(module) or nil
	end)
	if ok and type(motion) == "table" and type(motion.CONFIG) == "table" then
		steadyAim.motionBackup = {}
		for _, key in ipairs(STEADY_MOTION_ZERO) do
			steadyAim.motionBackup[key] = motion.CONFIG[key]
			motion.CONFIG[key] = 0
		end
		steadyAim.motionBackup.SprintOffset = motion.CONFIG.SprintOffset
		steadyAim.motionBackup.SprintAngles = motion.CONFIG.SprintAngles
		steadyAim.motionBackup.ToolSprintOffset = motion.CONFIG.ToolSprintOffset
		steadyAim.motionBackup.ToolSprintAngles = motion.CONFIG.ToolSprintAngles
		motion.CONFIG.SprintOffset = Vector3.zero
		motion.CONFIG.SprintAngles = Vector3.zero
		motion.CONFIG.ToolSprintOffset = Vector3.zero
		motion.CONFIG.ToolSprintAngles = Vector3.zero
	else
		steadyAim.motionBackup = nil
	end

	if GameData and GameData.itemData then
		local okData, data = pcall(GameData.itemData)
		if okData and type(data) == "table" and type(data.Items) == "table" then
			steadyAim.scopeBackup = {}
			for name, item in pairs(data.Items) do
				if type(item) == "table" and type(item.Scope) == "table" then
					steadyAim.scopeBackup[name] = {
						SwayAmount = item.Scope.SwayAmount,
						SwaySpeed = item.Scope.SwaySpeed,
						SwayMoveMultiplier = item.Scope.SwayMoveMultiplier,
					}
					item.Scope.SwayAmount = 0
					item.Scope.SwaySpeed = 0
					item.Scope.SwayMoveMultiplier = 0
				end
			end
		end
	end

	steadyApply()
	steadyAim.token += 1
	local token = steadyAim.token
	task.spawn(function()
		while steadyAim.enabled and steadyAim.token == token do
			steadyApply()
			task.wait(0.15)
		end
	end)

	if not steadyAim.renderBound then
		local ok = pcall(function()
			RunService:BindToRenderStep(STEADY_RENDER_NAME, Enum.RenderPriority.Camera.Value + 10, steadyRender)
		end)
		steadyAim.renderBound = ok
	end
end

local function steadyAimOff()
	if not steadyAim.enabled then
		return
	end
	steadyAim.enabled = false
	steadyAim.token += 1

	if steadyAim.renderBound then
		pcall(function()
			RunService:UnbindFromRenderStep(STEADY_RENDER_NAME)
		end)
		steadyAim.renderBound = false
	end

	for _, headBob in ipairs(steadyAim.headBobDisabled) do
		pcall(function()
			if headBob.Parent ~= nil and headBob:IsA("LocalScript") then
				headBob.Disabled = false
			end
		end)
	end
	steadyAim.headBobDisabled = {}

	if steadyAim.motionBackup then
		pcall(function()
			local replicated = game:GetService("ReplicatedStorage")
			local gunSystem = replicated:FindFirstChild("GunSystem")
			local module = gunSystem and gunSystem:FindFirstChild("ViewmodelMotion")
			local motion = module and require(module) or nil
			if motion and type(motion.CONFIG) == "table" then
				for key, value in pairs(steadyAim.motionBackup) do
					motion.CONFIG[key] = value
				end
			end
		end)
		steadyAim.motionBackup = nil
	end

	if steadyAim.scopeBackup then
		pcall(function()
			local data = GameData and GameData.itemData and GameData.itemData()
			if data and type(data.Items) == "table" then
				for name, values in pairs(steadyAim.scopeBackup) do
					local item = data.Items[name]
					if type(item) == "table" and type(item.Scope) == "table" then
						item.Scope.SwayAmount = values.SwayAmount
						item.Scope.SwaySpeed = values.SwaySpeed
						item.Scope.SwayMoveMultiplier = values.SwayMoveMultiplier
					end
				end
			end
		end)
		steadyAim.scopeBackup = nil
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
	local best, bestScore = nil, math.huge

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local alive, character = isAlive(player)
			if alive and character then
				local skip = state.aimSkipWounded and isWounded(player)
				if not skip and not (state.aimTeamCheck and sameTeam(player)) then
					local part = character:FindFirstChild(state.aimPart)
					if part == nil then
						part = character:FindFirstChild("Head")
					end
					if part and (not state.aimVisible or isVisible(part)) then
						local screen, onScreen = camera:WorldToViewportPoint(part.Position)
						if onScreen and screen.Z > 0 then
							local magnitude = (Vector2.new(screen.X, screen.Y) - center).Magnitude
							if magnitude <= state.aimFOV then
								local score = magnitude
								if state.aimPriority == "Lowest HP" then
									local humanoid = character:FindFirstChildOfClass("Humanoid")
									score = humanoid and humanoid.Health or math.huge
								elseif state.aimPriority == "Closest" then
									score = (part.Position - camera.CFrame.Position).Magnitude
								end
								if score < bestScore then
									best = part
									bestScore = score
								end
							end
						end
					end
				end
			end
		end
	end
	return best, bestScore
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

-- intel / world helpers -------------------------------------------------------

local function localRoot()
	local character = LocalPlayer.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart")
end

local function localPosition()
	local root = localRoot()
	return root and root.Position or nil
end

local function readNumber(parent, name)
	if parent == nil then
		return nil
	end
	local child = parent:FindFirstChild(name, true)
	if child and child:IsA("ValueBase") and type(child.Value) == "number" then
		return child.Value
	end
	return nil
end

local function readBool(parent, name)
	if parent == nil then
		return nil
	end
	local child = parent:FindFirstChild(name, true)
	if child and child:IsA("ValueBase") and type(child.Value) == "boolean" then
		return child.Value
	end
	return nil
end

local function readAttribute(instance, name)
	if instance == nil then
		return nil
	end
	local ok, value = pcall(function()
		return instance:GetAttribute(name)
	end)
	if ok then
		return value
	end
	return nil
end

local function numberFolder(parent, name)
	local folder = parent and parent:FindFirstChild(name)
	local values = {}
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("ValueBase") and type(child.Value) == "number" then
				values[child.Name] = child.Value
			end
		end
	end
	return values
end

-- held item model ESP ---------------------------------------------------------
-- ReplicatedStorage.Replication.Tools (and SkinTemplates) hold the models the
-- server uses for third-person tools: AWP, MP5, C4, Dynamite, ... The equipped
-- object is pointed to by Player.ServerSettings.ReplicatingTool.
local heldModels = {}

local function equippedTool(player)
	local settings = player:FindFirstChild("ServerSettings")
	local replicating = settings and settings:FindFirstChild("ReplicatingTool")
	if replicating and replicating:IsA("ObjectValue") then
		local tool = replicating.Value
		if tool ~= nil and (tool:IsA("Tool") or tool:IsA("Model")) then
			return tool
		end
	end
	local character = player.Character
	if character then
		local tool = character:FindFirstChildOfClass("Tool")
		if tool then
			return tool
		end
	end
	return nil
end

local function clearHeldModel(player)
	local entry = heldModels[player]
	if entry then
		if entry.billboard then
			pcall(function()
				entry.billboard:Destroy()
			end)
		end
		heldModels[player] = nil
	end
end

local function clearAllHeldModels()
	for player in pairs(heldModels) do
		clearHeldModel(player)
	end
end

local function buildHeldModel(player, tool, labelText)
	clearHeldModel(player)
	if not state.heldItemESP or tool == nil then
		return
	end

	local alive, character = isAlive(player)
	local head = character and character:FindFirstChild("Head")
	if not alive or head == nil then
		return
	end

	local ok, sourceClone = pcall(function()
		return tool:Clone()
	end)
	if not ok or sourceClone == nil then
		return
	end

	local clone = Instance.new("Model")
	clone.Name = tostring(tool.Name)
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
		return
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

	local bill = Instance.new("BillboardGui")
	bill.Name = "decay_held"
	bill.AlwaysOnTop = true
	bill.Size = UDim2.fromOffset(100, 114)
	bill.StudsOffset = Vector3.new(0, 3.1, 0)
	bill.MaxDistance = state.espDistance
	bill.LightInfluence = 0
	bill.Adornee = head
	bill.ResetOnSpawn = false

	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Model"
	viewport.Size = UDim2.fromOffset(100, 90)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(200, 200, 200)
	viewport.LightDirection = Vector3.new(-0.4, -1, -0.3)
	viewport.Parent = bill

	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.Name = "PreviewCamera"
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	clone.Parent = world
	local center = Vector3.new((minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2)
	local extent = math.max(maxX - minX, maxY - minY, maxZ - minZ)
	local distance = math.max(extent * 1.6, 3)
	camera.CFrame = CFrame.lookAt(center + Vector3.new(distance * 0.6, distance * 0.45, distance * 0.85), center)

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(0, 90)
	label.Size = UDim2.new(1, 0, 0, 20)
	label.Font = Enum.Font.BuilderSansMedium
	label.TextSize = math.max(7, state.espTextSize - 1)
	label.TextColor3 = ESP_COLORS.loot
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = tostring(labelText or tool.Name)
	label.Parent = bill

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 1
	stroke.Transparency = 0.3
	stroke.Parent = label

	bill.Parent = head
	heldModels[player] = { billboard = bill, tool = tool, head = head, label = labelText }
end

local function reconcileHeldModels()
	if not state.heldItemESP then
		clearAllHeldModels()
		return
	end

	for player in pairs(heldModels) do
		if player.Parent == nil then
			clearHeldModel(player)
		end
	end

	local origin = localPosition()
	local candidates = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local alive, character = isAlive(player)
			local head = character and character:FindFirstChild("Head")
			local tool = equippedTool(player)
			local labelText = tool and tool.Name or nil
			if tool == nil and GameData and GameData.detectItems then
				local ok, detected = pcall(GameData.detectItems, player)
				if ok then
					for _, entry in ipairs(detected) do
						if entry.Model and entry.Source ~= "research" then
							tool = entry.Model
							labelText = entry.Name .. " (" .. tostring(entry.Source) .. ")"
							break
						end
					end
				end
			end
			if alive and head and tool then
				local distance = math.huge
				local root = character:FindFirstChild("HumanoidRootPart")
				if origin and root then
					distance = (root.Position - origin).Magnitude
				end
				table.insert(candidates, { Player = player, Tool = tool, Head = head, Distance = distance, Label = labelText })
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.Distance < b.Distance
	end)

	local keep = {}
	for index = 1, math.min(#candidates, 10) do
		local entry = candidates[index]
		keep[entry.Player] = true
		local current = heldModels[entry.Player]
		if
			current == nil
			or current.tool ~= entry.Tool
			or current.head ~= entry.Head
			or current.label ~= entry.Label
			or current.billboard.Parent == nil
		then
			buildHeldModel(entry.Player, entry.Tool, entry.Label)
		end
	end

	for player in pairs(heldModels) do
		if not keep[player] then
			clearHeldModel(player)
		end
	end
end

-- line of sight rays ----------------------------------------------------------
-- A thin neon part from our head to each enemy head, green = clear line,
-- red = something blocks it, with the blocker name above the line.
local losRays = {}

local function blockerName(instance)
	if instance == nil then
		return "?"
	end
	local name = instance.Name
	if name == "Part" or name == "Union" or name == "UnionOperation" or name == "MeshPart" or name == "Hitbox" then
		local parent = instance.Parent
		if parent ~= nil then
			return parent.Name
		end
	end
	return name
end

local function clearLosRay(player)
	local entry = losRays[player]
	if entry then
		if entry.bill then
			pcall(function()
				entry.bill:Destroy()
			end)
		end
		if entry.part then
			pcall(function()
				entry.part:Destroy()
			end)
		end
		losRays[player] = nil
	end
end

local function clearAllLosRays()
	for player in pairs(losRays) do
		clearLosRay(player)
	end
end

local function updateLosRays()
	if not state.losRays then
		clearAllLosRays()
		return
	end

	local localCharacter = LocalPlayer.Character
	local localHead = localCharacter and localCharacter:FindFirstChild("Head")
	if localHead == nil then
		clearAllLosRays()
		return
	end
	local origin = localHead.Position

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local filter = { localCharacter }
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(filter, player.Character)
		end
	end
	params.FilterDescendantsInstances = filter

	local seen = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and not sameTeam(player) then
			local alive, character = isAlive(player)
			local head = character and character:FindFirstChild("Head")
			if alive and head then
				seen[player] = true
				local entry = losRays[player]
				if entry == nil or entry.part == nil or entry.part.Parent == nil then
					local part = Instance.new("Part")
					part.Name = "decay_los"
					part.Anchored = true
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
					part.CastShadow = false
					part.Material = Enum.Material.Neon
					part.Color = ESP_COLORS.ally
					part.Transparency = 0.5
					part.Size = Vector3.new(0.05, 0.05, 1)
					part.Parent = workspace

					local bill = Instance.new("BillboardGui")
					bill.Name = "decay_los_label"
					bill.Size = UDim2.fromOffset(180, 14)
					bill.AlwaysOnTop = true
					bill.MaxDistance = state.espDistance
					bill.LightInfluence = 0
					bill.Adornee = part
					bill.ResetOnSpawn = false

					local text = Instance.new("TextLabel")
					text.BackgroundTransparency = 1
					text.Size = UDim2.fromScale(1, 1)
					text.Font = Enum.Font.BuilderSansMedium
					text.TextSize = state.espTextSize
					text.TextColor3 = ESP_COLORS.danger
					text.Text = ""
					text.Visible = false
					text.Parent = bill
					bill.Parent = part

					entry = { part = part, bill = bill, text = text }
					losRays[player] = entry
				end

				local target = head.Position
				local direction = target - origin
				local distance = direction.Magnitude
				if distance > 0.5 and distance <= state.espDistance then
					entry.part.Size = Vector3.new(0.05, 0.05, distance)
					entry.part.CFrame = CFrame.lookAt(origin + direction * 0.5, target)
					entry.text.TextSize = state.espTextSize

					local hit = workspace:Raycast(origin, direction, params)
					if entry.part.Name == "decay_los" then
					end
					if hit ~= nil then
						entry.part.Color = ESP_COLORS.danger
						entry.part.Transparency = 0.3
						entry.text.Text = "BLOCKED: " .. blockerName(hit.Instance)
						entry.text.Visible = true
					else
						entry.part.Color = ESP_COLORS.ally
						entry.part.Transparency = 0.5
						entry.text.Text = ""
						entry.text.Visible = false
					end
				end
			end
		end
	end

	for player in pairs(losRays) do
		if not seen[player] then
			clearLosRay(player)
		end
	end
end

-- player item intel -----------------------------------------------------------
local function playerLoadout(player)
	if GameData and GameData.playerLoadout then
		local ok, result = pcall(GameData.playerLoadout, player)
		if ok then
			return result
		end
	end
	return nil
end

local function playerItemsRows()
	local rows = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local loadout = playerLoadout(player)
			local right = "no data"
			local color = nil
			if loadout ~= nil then
				right = (loadout.Equipped or "no item") .. " · " .. #loadout.Items .. " items"
				if loadout.Equipped ~= nil then
					color = ESP_COLORS.loot
				end
			end
			table.insert(rows, {
				Left = player.Name,
				Right = right,
				RightColor = color,
				Data = player,
			})
		end
	end
	table.sort(rows, function(a, b)
		return a.Left < b.Left
	end)
	if #rows == 0 then
		table.insert(rows, { Left = "no other players", Right = "-" })
	end
	return rows
end

local function loadoutDetailRows(loadout)
	local rows = {}
	if loadout == nil then
		table.insert(rows, { Left = "gamedata.lua missing", Right = "-" })
		return rows
	end
	table.insert(rows, {
		Left = "Equipped",
		Right = loadout.Equipped or "none",
		RightColor = loadout.Equipped and ESP_COLORS.loot or nil,
	})
	table.insert(rows, { Left = "Using", Right = loadout.Using or "-" })
	if #loadout.Crafting > 0 then
		table.insert(rows, { Left = "Crafting", Right = table.concat(loadout.Crafting, ", ") })
	else
		table.insert(rows, { Left = "Crafting", Right = "-" })
	end
	table.insert(rows, {
		Left = "Detected",
		Right = #loadout.Items > 0 and (#loadout.Items .. " weapons/explosives") or "-",
	})
	for index = 1, math.min(#loadout.Items, 6) do
		local entry = loadout.Items[index]
		table.insert(rows, { Left = "• " .. entry.Name, Right = entry.Source, RightColor = entry.Model and ESP_COLORS.loot or nil })
	end
	table.insert(rows, {
		Left = "Researched",
		Right = #loadout.Blueprints > 0 and (#loadout.Blueprints .. " items") or "-",
	})
	for index = 1, math.min(#loadout.Blueprints, 6) do
		table.insert(rows, { Left = "• " .. loadout.Blueprints[index], Right = "" })
	end
	table.insert(rows, {
		Left = "Skins",
		Right = #loadout.Skins > 0 and (#loadout.Skins .. " weapons") or "-",
	})
	for index = 1, math.min(#loadout.Skins, 4) do
		table.insert(rows, { Left = "• " .. loadout.Skins[index], Right = "" })
	end
	return rows
end

local function anchorsOf(instance)
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	if instance:IsA("BasePart") then
		return instance
	end
	return nil
end

local function collectNamed(root, nameSet, out)
	if root == nil then
		return
	end
	if nameSet[root.Name] and (root:IsA("BasePart") or root:IsA("Model")) then
		table.insert(out, root)
	end
	if root:IsA("BasePart") then
		return
	end
	for _, descendant in ipairs(root:GetDescendants()) do
		if nameSet[descendant.Name] and (descendant:IsA("BasePart") or descendant:IsA("Model")) then
			table.insert(out, descendant)
		end
	end
end

-- nearest-first scan with a hard cap, so a forest of 2,519 trees cannot flood the UI
local function nearestNamed(names, roots, limit, maxDistance)
	local nameSet = {}
	for _, name in ipairs(names) do
		nameSet[name] = true
	end
	local found = {}
	for _, root in ipairs(roots) do
		collectNamed(root, nameSet, found)
	end

	local origin = localPosition()
	local scored = {}
	for _, instance in ipairs(found) do
		local anchor = anchorsOf(instance)
		if anchor then
			local distance = origin and (anchor.Position - origin).Magnitude or 0
			if maxDistance == nil or origin == nil or distance <= maxDistance then
				table.insert(scored, {
					Instance = instance,
					Anchor = anchor,
					Distance = distance,
				})
			end
		end
	end
	table.sort(scored, function(a, b)
		return a.Distance < b.Distance
	end)

	local out = {}
	for index = 1, math.min(#scored, limit or 60) do
		out[index] = scored[index]
	end
	return out
end

-- world ESP (capped, rebuilt on a timer) --------------------------------------
local worldBills = {}

local function clearWorldEsp(category)
	for instance, entry in pairs(worldBills) do
		if category == nil or entry.category == category then
			pcall(function()
				entry.gui:Destroy()
			end)
			worldBills[instance] = nil
		end
	end
end

local function buildWorldEsp(category, names, roots, color, limit, labeler, width)
	clearWorldEsp(category)
	local targets = nearestNamed(names, roots, limit, state.espDistance)
	for _, entry in ipairs(targets) do
		local bill = Instance.new("BillboardGui")
		bill.Name = "decay_" .. category
		bill.AlwaysOnTop = true
		bill.Size = UDim2.fromOffset(width or 150, 14)
		bill.StudsOffset = Vector3.new(0, 1.7, 0)
		bill.MaxDistance = state.espDistance
		bill.LightInfluence = 0
		bill.Adornee = entry.Anchor
		bill.ResetOnSpawn = false

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.BuilderSansMedium
		label.TextSize = state.espTextSize
		label.TextColor3 = color
		label.Text = labeler and labeler(entry.Instance) or entry.Instance.Name
		label.Parent = bill

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = 1
		stroke.Transparency = 0.3
		stroke.Parent = label

		bill.Parent = entry.Anchor
		worldBills[entry.Instance] = { gui = bill, category = category }
	end
	return #targets
end

local function countNames(names, roots)
	local nameSet = {}
	for _, name in ipairs(names) do
		nameSet[name] = true
	end
	local found = {}
	for _, root in ipairs(roots) do
		collectNamed(root, nameSet, found)
	end
	local counts = {}
	for _, instance in ipairs(found) do
		counts[instance.Name] = (counts[instance.Name] or 0) + 1
	end
	local rows = {}
	for name, count in pairs(counts) do
		table.insert(rows, { Left = name, Right = "x" .. count })
	end
	table.sort(rows, function(a, b)
		return a.Left < b.Left
	end)
	return rows
end

-- intel rows ------------------------------------------------------------------
local function teamRows()
	local entries = {}
	local myRoot = localPosition()
	for _, player in ipairs(Players:GetPlayers()) do
		local alive, character = isAlive(player)
		local team = teamOf(player)
		local distance = nil
		if myRoot and character then
			local root = character:FindFirstChild("HumanoidRootPart")
			if root then
				distance = math.floor((root.Position - myRoot).Magnitude)
			end
		end
		local wounded = isWounded(player)
		local blueprints = player:FindFirstChild("Blueprints")
		local blueprintCount = blueprints and #blueprints:GetChildren() or 0
		local leader = readBool(player, "Leader")
		local tag = team ~= nil and ("[T" .. tostring(team) .. "] ") or "[solo] "
		local right = distance and (distance .. "m") or "?"
		if wounded then
			right ..= " · DOWN"
		elseif blueprintCount > 0 and player ~= LocalPlayer then
			right ..= " · " .. blueprintCount .. "bp"
		end
		if not alive then
			right ..= " · dead"
		end
		table.insert(entries, {
			Name = (leader and "* " or "") .. tag .. player.Name .. ((player == LocalPlayer) and " (you)" or ""),
			Right = right,
			Same = sameTeam(player),
			Distance = distance or math.huge,
			Wounded = wounded,
		})
	end
	table.sort(entries, function(a, b)
		if a.Distance ~= b.Distance then
			return a.Distance < b.Distance
		end
		return a.Name < b.Name
	end)
	local rows = {}
	for _, entry in ipairs(entries) do
		table.insert(rows, {
			Left = entry.Name,
			Right = entry.Right,
			LeftColor = entry.Same and ESP_COLORS.ally or Color3.fromHex(THEME.TextPrimary),
			RightColor = entry.Wounded and Color3.fromHex("#818CF8") or nil,
		})
	end
	return rows
end

local function survivalRows()
	local rows = {}
	local stats = LocalPlayer:FindFirstChild("Stats")
	local humanoid = nil
	if LocalPlayer.Character then
		humanoid = LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	end

	table.insert(rows, {
		Left = "Health",
		Right = humanoid and (math.floor(humanoid.Health) .. " HP") or "-",
		RightColor = humanoid and (humanoid.Health > 60 and ESP_COLORS.ally or ESP_COLORS.danger) or nil,
	})

	local hunger = readNumber(stats, "Hunger")
	local water = readNumber(stats, "Water")
	local bleeding = readNumber(stats, "Bleeding")
	if hunger then
		table.insert(rows, { Left = "Hunger", Right = math.floor(hunger) .. "%" })
	end
	if water then
		table.insert(rows, { Left = "Water", Right = math.floor(water) .. "%" })
	end
	if bleeding then
		table.insert(rows, {
			Left = "Bleeding",
			Right = math.floor(bleeding) .. "%",
			RightColor = bleeding > 0 and ESP_COLORS.danger or nil,
		})
	end

	local playTime = readNumber(LocalPlayer, "PlayTime")
	if playTime then
		table.insert(rows, { Left = "PlayTime", Right = math.floor(playTime) .. "s" })
	end

	local strikes = LocalPlayer:FindFirstChild("Strikes")
	if strikes then
		local count = 0
		for _, child in ipairs(strikes:GetChildren()) do
			if child.Name == "Strike" then
				count = count + 1
			end
		end
		table.insert(rows, { Left = "Strikes", Right = tostring(count) })
	end
	return rows
end

local function lockedCrateInfo()
	local monuments = workspace:FindFirstChild("GeneratedMonuments")
	local oil = monuments and monuments:FindFirstChild("Oil Rig")
	local puzzle = oil and oil:FindFirstChild("Oil Puzzle")
	if puzzle == nil then
		return nil, nil, nil, nil
	end
	local crate = puzzle:FindFirstChild("Crate")
	local locked = crate and crate:FindFirstChild("Locked Crate")
	local on = readBool(locked, "On")
	local time = readNumber(locked, "Time")
	local active = readBool(puzzle, "LockedCrateActive")
	local position = puzzle:FindFirstChild("LockedCratePosition")
	local pos = (position and position:IsA("Vector3Value")) and position.Value or nil
	return on, time, active, pos
end

local function trackerRows()
	local rows = {}
	local origin = localPosition()
	local replicated = game:GetService("ReplicatedStorage")

	local function add(label, position, color)
		if origin == nil or position == nil then
			return
		end
		local distance = math.floor((position - origin).Magnitude)
		if distance <= 0 then
			return
		end
		table.insert(rows, { Left = label, Right = distance .. "m", RightColor = color })
	end

	local drop = replicated:FindFirstChild("ActiveSupplyDrop")
	if drop and drop:IsA("Vector3Value") and drop.Value.Magnitude > 1 then
		add("Supply Drop", drop.Value, ESP_COLORS.loot)
	end

	local heli = replicated:FindFirstChild("PatrolHeli")
	local crash = heli and heli:FindFirstChild("CrashSite")
	if crash and crash:IsA("Vector3Value") and crash.Value.Magnitude > 1 then
		add("Heli Crash", crash.Value, ESP_COLORS.danger)
	end

	-- 0970_HeliMap.luau: the live heli is exposed as attributes on PatrolHeli
	local heliInfo = GameData and GameData.heliInfo and GameData.heliInfo() or nil
	if heliInfo and heliInfo.Active then
		if heliInfo.Position then
			add("Patrol Heli", heliInfo.Position, ESP_COLORS.danger)
		else
			table.insert(rows, { Left = "Patrol Heli", Right = "ACTIVE", RightColor = ESP_COLORS.danger })
		end
		if heliInfo.Heading then
			table.insert(rows, { Left = "Heli heading", Right = string.format("%d°", math.floor(heliInfo.Heading + 0.5)) })
		end
	end

	local on, time, active, position = lockedCrateInfo()
	if active == true then
		table.insert(rows, { Left = "Locked Crate", Right = "ACTIVE", RightColor = ESP_COLORS.danger })
	elseif on == true then
		table.insert(rows, {
			Left = "Locked Crate",
			Right = "open" .. (time and (" (" .. math.floor(time) .. "s)") or ""),
			RightColor = ESP_COLORS.ally,
		})
	end
	if position then
		add("Locked Crate Pos", position, ESP_COLORS.danger)
	end

	if #rows == 0 then
		table.insert(rows, { Left = "nothing tracked", Right = "-" })
	end
	return rows
end

local function baseRows()
	local rows = {}
	local root = workspace:FindFirstChild("PlayerBuiltStructures")
	local deployables = root and root:FindFirstChild("Deployables")
	if deployables == nil then
		return { { Left = "no deployables folder", Right = "-" } }
	end

	local origin = localPosition()
	local best, bestDistance = nil, math.huge
	for _, child in ipairs(deployables:GetChildren()) do
		if child.Name == "Base Claim" and child:IsA("Model") then
			local anchor = anchorsOf(child)
			local distance = (origin and anchor) and (anchor.Position - origin).Magnitude or 0
			if distance < bestDistance then
				best, bestDistance = child, distance
			end
		end
	end
	if best == nil then
		return { { Left = "no base claim found", Right = "-" } }
	end

	table.insert(rows, { Left = "Base Claim", Right = math.floor(bestDistance) .. "m" })

	local health = readNumber(best, "Health")
	if health then
		table.insert(rows, { Left = "Health", Right = math.floor(health) .. " HP" })
	end

	local locked = readBool(best, "IsLocked")
	local hasLock = readBool(best, "HasLock")
	local code = readBool(best, "Code")
	local security = {}
	if locked then
		table.insert(security, "locked")
	end
	if hasLock then
		table.insert(security, "lock")
	end
	if code then
		table.insert(security, "code")
	end
	table.insert(rows, {
		Left = "Security",
		Right = #security > 0 and table.concat(security, " · ") or "none",
		RightColor = locked and ESP_COLORS.ally or ESP_COLORS.danger,
	})

	local authorized = best:FindFirstChild("AuthorizedPlayers")
	if authorized then
		local names = {}
		local mine = false
		for _, value in ipairs(authorized:GetChildren()) do
			if value:IsA("ValueBase") and type(value.Value) == "number" then
				if value.Value == LocalPlayer.UserId then
					mine = true
				end
				local label = (GameData and GameData.ownerLabel and GameData.ownerLabel(value.Value))
					or tostring(value.Value)
				table.insert(names, label)
			end
		end
		table.insert(rows, {
			Left = "Authorized",
			Right = mine and "you" or (#names > 0 and table.concat(names, ", ") or "0"),
			RightColor = mine and ESP_COLORS.ally or nil,
		})
	end

	local inside = GameData and GameData.baseInsideTC and GameData.baseInsideTC(best, origin) or nil
	if inside ~= nil then
		table.insert(rows, {
			Left = "In TC range",
			Right = inside and "yes" or "no",
			RightColor = inside and ESP_COLORS.ally or ESP_COLORS.danger,
		})
	end

	local materialNames = { "Wood", "Stone", "Metal", "HighQualityMetal" }
	local function materialBits(values)
		local bits = {}
		for _, material in ipairs(materialNames) do
			local value = values[material]
			if value and value > 0 then
				local name = shortMaterial(material == "HighQualityMetal" and "High Quality Metal" or material)
				table.insert(bits, name .. " " .. math.floor(value))
			end
		end
		return bits
	end

	local structures = numberFolder(best, "Structures")
	local structureBits = materialBits(structures)
	if #structureBits > 0 then
		table.insert(rows, { Left = "Structures", Right = table.concat(structureBits, " · ") })
	end

	local upkeep = numberFolder(best, "UpkeepRemainder")
	local upkeepBits = materialBits(upkeep)
	if #upkeepBits > 0 then
		table.insert(rows, { Left = "Upkeep left", Right = table.concat(upkeepBits, " · ") })
	end

	local price = numberFolder(best, "Price")
	local priceBits = materialBits(price)
	if #priceBits > 0 then
		table.insert(rows, { Left = "Upkeep / day", Right = table.concat(priceBits, " · ") })
	end

	-- defenses inside this claim's TC range (0164_TC.luau: System Top / Bot)
	local function inThisBase(instance)
		local anchor = anchorsOf(instance)
		if anchor == nil then
			return false
		end
		if GameData and GameData.baseInsideTC then
			local result = GameData.baseInsideTC(best, anchor.Position)
			if result ~= nil then
				return result == true
			end
		end
		return true
	end

	local turretStates = {}
	local trapCounts = {}
	local doorCount, lockedDoors = 0, 0
	for _, child in ipairs(deployables:GetChildren()) do
		if inThisBase(child) then
			local name = child.Name
			if name == "Auto Turret" then
				local state = (GameData and GameData.turretState and GameData.turretState(child)) or "?"
				turretStates[state] = (turretStates[state] or 0) + 1
			elseif name == "Shotgun Trap" or name == "Flame Turret" then
				trapCounts[name] = (trapCounts[name] or 0) + 1
			elseif string.find(name, "Door") ~= nil then
				doorCount += 1
				if readBool(child, "IsLocked") then
					lockedDoors += 1
				end
			end
		end
	end

	local turretTotal = 0
	for _, count in pairs(turretStates) do
		turretTotal += count
	end
	if turretTotal > 0 then
		local bits = {}
		for state, count in pairs(turretStates) do
			table.insert(bits, count .. " " .. state)
		end
		table.sort(bits)
		table.insert(rows, { Left = "Auto turrets", Right = table.concat(bits, " · ") })
	end
	for _, name in ipairs({ "Shotgun Trap", "Flame Turret" }) do
		local count = trapCounts[name]
		if count then
			table.insert(rows, { Left = name .. "s", Right = "x" .. count })
		end
	end
	if doorCount > 0 then
		table.insert(rows, { Left = "Doors", Right = lockedDoors .. "/" .. doorCount .. " locked" })
	end

	local decaying = best:FindFirstChild("Decaying")
	if decaying then
		local parts = {}
		for _, value in ipairs(decaying:GetChildren()) do
			if value:IsA("ValueBase") and value.Value == true then
				table.insert(parts, shortMaterial(value.Name))
			end
		end
		if #parts > 0 then
			table.insert(rows, {
				Left = "Decaying",
				Right = table.concat(parts, ", "),
				RightColor = ESP_COLORS.danger,
			})
		end
	end
	return rows
end

local function radarMarkers(range)
	local markers = {}
	local origin = localPosition()
	local camera = workspace.CurrentCamera
	if origin == nil or camera == nil then
		return markers
	end

	local function push(position, color, size)
		local delta = position - origin
		local x = delta:Dot(camera.CFrame.RightVector) / range
		local y = delta:Dot(camera.CFrame.LookVector) / range
		if math.abs(x) > 1 or math.abs(y) > 1 then
			return
		end
		table.insert(markers, { X = x, Y = -y, Color = color, Size = size })
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local alive, character = isAlive(player)
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if alive and root then
				push(root.Position, sameTeam(player) and ESP_COLORS.ally or ESP_COLORS.enemy, 5)
			end
		end
	end

	local replicated = game:GetService("ReplicatedStorage")
	local drop = replicated:FindFirstChild("ActiveSupplyDrop")
	if drop and drop:IsA("Vector3Value") and drop.Value.Magnitude > 1 then
		push(drop.Value, ESP_COLORS.loot, 6)
	end
	local _, _, _, cratePosition = lockedCrateInfo()
	if cratePosition then
		push(cratePosition, ESP_COLORS.danger, 6)
	end
	local heliInfo = GameData and GameData.heliInfo and GameData.heliInfo() or nil
	if heliInfo and heliInfo.Active and heliInfo.Position then
		push(heliInfo.Position, ESP_COLORS.danger, 7)
	end
	return markers
end

-- performance pack ------------------------------------------------------------
local perfBackup = nil
local perfDisabled = {}

local function setPerformance(enabled)
	if enabled then
		if perfBackup == nil then
			perfBackup = {
				FogEnd = Lighting.FogEnd,
				GlobalShadows = Lighting.GlobalShadows,
				Ambient = Lighting.Ambient,
			}
		end
		Lighting.FogEnd = 100000
		Lighting.GlobalShadows = false
		Lighting.Ambient = Color3.fromRGB(60, 60, 60)
		task.spawn(function()
			local visited = 0
			for _, instance in ipairs(workspace:GetDescendants()) do
				if not state.perf then
					return
				end
				if
					instance:IsA("ParticleEmitter")
					or instance:IsA("Smoke")
					or instance:IsA("Fire")
					or instance:IsA("Trail")
				then
					if instance.Enabled then
						instance.Enabled = false
						table.insert(perfDisabled, instance)
					end
				end
				visited = visited + 1
				if visited % 800 == 0 then
					task.wait()
				end
			end
		end)
	else
		for _, instance in ipairs(perfDisabled) do
			pcall(function()
				if instance and instance.Parent then
					instance.Enabled = true
				end
			end)
		end
		perfDisabled = {}
		if perfBackup then
			Lighting.FogEnd = perfBackup.FogEnd
			Lighting.GlobalShadows = perfBackup.GlobalShadows
			Lighting.Ambient = perfBackup.Ambient
			perfBackup = nil
		end
	end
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

-- FPS / ping / clock overlay --------------------------------------------------
local overlayFrame = Instance.new("Frame")
overlayFrame.Name = "decay_overlay"
overlayFrame.Position = UDim2.fromOffset(12, 12)
overlayFrame.Size = UDim2.fromOffset(196, 58)
overlayFrame.BackgroundColor3 = Color3.fromHex("#14151B")
overlayFrame.BackgroundTransparency = 0.25
overlayFrame.BorderSizePixel = 0
overlayFrame.Visible = false
overlayFrame.Parent = gui

local overlayCorner = Instance.new("UICorner")
overlayCorner.CornerRadius = UDim.new(0, 8)
overlayCorner.Parent = overlayFrame

local overlayStroke = Instance.new("UIStroke")
overlayStroke.Color = Color3.new(1, 1, 1)
overlayStroke.Transparency = 0.9
overlayStroke.Thickness = 1
overlayStroke.Parent = overlayFrame

local overlayLabel = Instance.new("TextLabel")
overlayLabel.BackgroundTransparency = 1
overlayLabel.Size = UDim2.fromScale(1, 1)
overlayLabel.Font = Enum.Font.BuilderSansMedium
overlayLabel.TextSize = 11
overlayLabel.TextColor3 = Color3.fromHex("#F4F4F6")
overlayLabel.TextXAlignment = Enum.TextXAlignment.Left
overlayLabel.TextYAlignment = Enum.TextYAlignment.Center
overlayLabel.Text = ""
overlayLabel.Parent = overlayFrame

local overlayPadding = Instance.new("UIPadding")
overlayPadding.PaddingLeft = UDim.new(0, 8)
overlayPadding.PaddingTop = UDim.new(0, 4)
overlayPadding.Parent = overlayLabel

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
				removePlayerBill(player)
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
				removePlayerHighlight(player)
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

visuals:AddSlider({
	Name = "ESP text size",
	Min = 7,
	Max = 14,
	Step = 1,
	Default = 9,
	Callback = function(value)
		state.espTextSize = value
		refreshAllPlayers()
		clearObjectEsp()
		clearWorldEsp(nil)
		clearAllHeldModels()
		updateLosRays()
	end,
})

visuals:AddSlider({
	Name = "ESP distance",
	Min = 100,
	Max = 3000,
	Step = 50,
	Default = 600,
	Callback = function(value)
		state.espDistance = value
		refreshAllPlayers()
		clearObjectEsp()
		clearWorldEsp(nil)
		clearAllHeldModels()
		updateLosRays()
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
	Name = "Held item model (world)",
	Default = false,
	Callback = function(value)
		state.heldItemESP = value
		reconcileHeldModels()
	end,
})

visuals:AddToggle({
	Name = "Line of sight rays (enemies)",
	Default = false,
	Callback = function(value)
		state.losRays = value
		if value then
			updateLosRays()
		else
			clearAllLosRays()
		end
	end,
})

visuals:AddToggle({
	Name = "Fullbright (persistent, removes atmosphere)",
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

combat:AddToggle({
	Name = "Steady aim (no sway / recoil)",
	Default = false,
	Callback = function(value)
		if value then
			steadyAimOn()
		else
			steadyAimOff()
		end
	end,
})

combat:AddToggle({
	Name = "Skip wounded (downed)",
	Default = true,
	Callback = function(value)
		state.aimSkipWounded = value
	end,
})

combat:AddAccordion({
	Name = "Target priority",
	Options = { "Crosshair", "Lowest HP", "Closest" },
	Default = "Crosshair",
	Callback = function(value)
		state.aimPriority = value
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

-- Intel ----------------------------------------------------------------------
local intel = window:AddTab({ Name = "Intel", Icon = "Map" })
local world = window:AddTab({ Name = "World", Icon = "Box" })
local itemsTab = window:AddTab({ Name = "Items", Icon = "User" })
local inventoryTab = window:AddTab({ Name = "Inventory", Icon = "Gauge" })
local resourcesTab = window:AddTab({ Name = "Resources", Icon = "Sun" })
local lootTab = window:AddTab({ Name = "Loot", Icon = "Skull" })
local raidLootTab = window:AddTab({ Name = "Raid", Icon = "Target" })
local dataTab = window:AddTab({ Name = "Data", Icon = "Activity" })
local utility = window:AddTab({ Name = "Utility", Icon = "Settings" })

local radar = intel:AddRadar({ Title = "Radar", Size = 200 })
radar:SetRange(tostring(state.radarRange) .. "m")

intel:AddToggle({
	Name = "Radar (self-centred)",
	Default = true,
	Callback = function(value)
		state.radar = value
		if not value then
			radar.SetMarkers({})
		end
	end,
})

intel:AddSlider({
	Name = "Radar Range",
	Min = 100,
	Max = 800,
	Step = 50,
	Default = 300,
	Callback = function(value)
		state.radarRange = value
		radar:SetRange(tostring(value) .. "m")
	end,
})

local teamList = intel:AddList({ Title = "Players (team · dist · bp)", MaxRows = 14 })
intel:AddToggle({
	Name = "Players HUD (team · dist · bp)",
	Callback = function(value)
		state.teamHUD = value
		if not value then
			teamList.SetRows({})
		end
	end,
})

local survivalList = intel:AddList({ Title = "Survival", MaxRows = 8 })
intel:AddToggle({
	Name = "Survival HUD",
	Callback = function(value)
		state.survivalHUD = value
		if not value then
			survivalList.SetRows({})
		end
	end,
})

local trackerList = intel:AddList({ Title = "Trackers", MaxRows = 6 })
intel:AddToggle({
	Name = "Trackers (drop / heli / crate)",
	Callback = function(value)
		state.trackers = value
		if not value then
			trackerList.SetRows({})
		end
	end,
})

local baseList = intel:AddList({ Title = "Nearest Base", MaxRows = 16 })
intel:AddButton({
	Name = "Scan nearest base",
	Callback = function()
		baseList.SetRows(baseRows())
	end,
})


-- World ----------------------------------------------------------------------
local function deployablesRoot()
	local root = workspace:FindFirstChild("PlayerBuiltStructures")
	return root and root:FindFirstChild("Deployables")
end

local function structuresRoot()
	local root = workspace:FindFirstChild("PlayerBuiltStructures")
	return root and root:FindFirstChild("Structures")
end

-- label + grouped list for the upgraded structure ESP (reads Health / Upgrade /
-- OwnerId / DestroyTimer through gamedata.lua; source: 0163_Structures.luau and
-- tree/Workspace.md "PlayerBuiltStructures")
local function structureLabel(instance)
	local parts = { instance.Name }
	if GameData and GameData.structureInfo then
		local ok, info = pcall(GameData.structureInfo, instance)
		if ok and info then
			if info.Material then
				table.insert(parts, "(" .. shortMaterial(info.Material) .. ")")
			end
			if info.Health then
				local text = tostring(math.floor(info.Health))
				if info.Max then
					text = text .. "/" .. info.Max
				end
				table.insert(parts, text .. "hp")
			end
			if info.DestroyTimer and info.DestroyTimer > 0 then
				table.insert(parts, "decay " .. GameData.formatDuration(info.DestroyTimer))
			end
			if info.OwnerId then
				local owner = GameData.ownerLabel(info.OwnerId)
				if owner then
					table.insert(parts, "@" .. owner)
				end
			end
			if info.RecentlyDamaged then
				table.insert(parts, "DMG")
			end
			return table.concat(parts, " ")
		end
	end
	local value = instance:FindFirstChild("Upgrade", true)
	if value and value:IsA("ValueBase") then
		table.insert(parts, "(" .. shortMaterial(tostring(value.Value)) .. ")")
	end
	return table.concat(parts, " ")
end

local function structureRows()
	local groups, order = {}, {}
	local roots = {}
	local structuresRoot_ = structuresRoot()
	local deployablesRoot_ = deployablesRoot()
	if structuresRoot_ then
		table.insert(roots, structuresRoot_)
	end
	if deployablesRoot_ then
		table.insert(roots, deployablesRoot_)
	end
	for _, root in ipairs(roots) do
		if root then
			for _, child in ipairs(root:GetChildren()) do
				if child:IsA("Model") then
					local info = nil
					if GameData and GameData.structureInfo then
						local ok, result = pcall(GameData.structureInfo, child)
						if ok then
							info = result
						end
					end
					local material = info and info.Material or "?"
					local key = child.Name .. "|" .. tostring(material)
					local group = groups[key]
					if group == nil then
						group = { Name = child.Name, Material = material, Count = 0, Damaged = 0, HP = 0, Max = 0 }
						groups[key] = group
						table.insert(order, group)
					end
					group.Count += 1
					if info and info.Health and info.Max then
						group.HP += info.Health
						group.Max += info.Max
						if info.Health < info.Max then
							group.Damaged += 1
						end
					end
				end
			end
		end
	end
	table.sort(order, function(a, b)
		if a.Count ~= b.Count then
			return a.Count > b.Count
		end
		return a.Name < b.Name
	end)
	local rows = {}
	for _, group in ipairs(order) do
		local label = group.Name
		if group.Material ~= "?" then
			label ..= " (" .. shortMaterial(group.Material) .. ")"
		end
		local right = "x" .. group.Count
		if group.Damaged > 0 then
			right ..= " · " .. group.Damaged .. "dmg"
		end
		table.insert(rows, { Left = label, Right = right })
	end
	if #rows == 0 then
		table.insert(rows, { Left = "no structures", Right = "-" })
	end
	return rows
end

local STRUCTURE_NAMES = {
	-- deployables (PlayerBuiltStructures.Deployables)
	"Wooden Crate",
	"Locked Crate",
	"Sleeping Bag",
	"Base Claim",
	"Auto Turret",
	"Furnace",
	"Large Furnace",
	"Solar Panel",
	"Workbench",
	"Repair Bench",
	"Research Table",
	"Mixing Table",
	"Shotgun Trap",
	"Flame Turret",
	"Wooden Barricade",
	"Metal Door",
	"Armored Door",
	"Wooden Door",
	"Garage Door",
	"High External Stone Wall",
	"High External Stone Gate",
	"Trading Window",
	"Vending Machine",
	-- structures (PlayerBuiltStructures.Structures; names from tree/Workspace.md
	-- run_20261206_011041 -- the old "Wall"/"Frame"/"Doorway" names never matched)
	"Wall1",
	"Doorway1",
	"Doorway2",
	"Frame1",
	"HalfWall1",
	"SquareFloor",
	"SquareRoof",
	"Stairs1",
	"Stairs4",
	"TriangleFloor",
	"TriangleRoof",
	"UStairs1",
	"UStairs2",
	"UStairs3",
	"UStairs4",
}

local RESOURCE_NAMES = { "Metal Ore", "Stone", "Sulfur Ore", "Tree", "Wood", "Cloth", "Mushrooms" }
local NPC_NAMES = { "Bear", "Scientist", "NPC", "Bandit" }

-- resources / loot tab data ---------------------------------------------------
local LOOT_CONTAINER_NAMES = {
	"Wooden Crate",
	"Military Crate",
	"Food Crate",
	"Barrel",
	"Locked Crate",
	"Supply Drop",
	"Drop Stash",
}

local function resourceRoots()
	local roots = {}
	local ore = workspace:FindFirstChild("OreSpawns")
	if ore then
		table.insert(roots, ore)
	end
	local trees = workspace:FindFirstChild("TreeSpawns")
	if trees then
		table.insert(roots, trees)
	end
	return roots
end

local function resourceSummaryRows()
	local roots = resourceRoots()
	local origin = localPosition()
	local rows = {}
	for _, name in ipairs(RESOURCE_NAMES) do
		local found = {}
		local nameSet = { [name] = true }
		for _, root in ipairs(roots) do
			collectNamed(root, nameSet, found)
		end
		local nearest = nil
		local total = 0
		local hasAmount = false
		for _, instance in ipairs(found) do
			local anchor = anchorsOf(instance)
			if origin and anchor then
				local distance = (anchor.Position - origin).Magnitude
				if nearest == nil or distance < nearest then
					nearest = distance
				end
			end
			local amount = readNumber(instance, "Amount")
			if amount then
				total += amount
				hasAmount = true
			end
		end
		local right = "x" .. #found
		if nearest then
			right ..= " · " .. math.floor(nearest) .. "m"
		end
		if hasAmount then
			right ..= " · " .. math.floor(total)
		end
		table.insert(rows, {
			Left = name,
			Right = right,
			RightColor = #found > 0 and ESP_COLORS.sleeper or nil,
		})
	end
	return rows
end

local function resourceNodeRows()
	local names = state.resourceFilter ~= "All" and { state.resourceFilter } or RESOURCE_NAMES
	local entries = nearestNamed(names, resourceRoots(), 12, state.espDistance)
	local rows = {}
	for _, entry in ipairs(entries) do
		local instance = entry.Instance
		local bits = { instance.Name }
		local amount = readNumber(instance, "Amount")
		if amount then
			table.insert(bits, "x" .. math.floor(amount))
		end
		local stage = readNumber(instance, "Stage")
		if stage then
			table.insert(bits, "S" .. math.floor(stage))
		end
		local health = readNumber(instance, "Health")
		if health then
			table.insert(bits, math.floor(health) .. "hp")
		end
		table.insert(rows, {
			Left = table.concat(bits, " "),
			Right = math.floor(entry.Distance) .. "m",
		})
	end
	if #rows == 0 then
		table.insert(rows, { Left = "no resource nodes in range", Right = "-" })
	end
	return rows
end

local function lootRoots()
	local roots = {}
	local function add(name)
		local instance = workspace:FindFirstChild(name)
		if instance then
			table.insert(roots, instance)
		end
	end
	add("Airdrops")
	add("Supply Drop")
	add("PlayerBuiltStructures")
	add("GeneratedMonuments")
	add("Junkpiles")
	return roots
end

local function lootContainerRows()
	local roots = lootRoots()
	local entries = nearestNamed(LOOT_CONTAINER_NAMES, roots, 300, state.espDistance)
	local groups, order = {}, {}
	for _, entry in ipairs(entries) do
		local name = entry.Instance.Name
		local group = groups[name]
		if group == nil then
			group = {
				Name = name,
				Count = 0,
				Nearest = math.huge,
				Type = GameData and GameData.lootContainerType and GameData.lootContainerType(name) or nil,
			}
			groups[name] = group
			table.insert(order, group)
		end
		group.Count += 1
		group.Nearest = math.min(group.Nearest, entry.Distance)
	end
	table.sort(order, function(a, b)
		return a.Nearest < b.Nearest
	end)
	local rows = {}
	for _, group in ipairs(order) do
		local show = true
		if lootFilterActive() then
			show = lootFilterMatchesContainer(group.Name)
		end
		if show then
			table.insert(rows, {
				Left = group.Name,
				Right = "x" .. group.Count .. " · " .. math.floor(group.Nearest) .. "m",
				Data = { Name = group.Name, Type = group.Type },
				RightColor = lootFilterActive() and ESP_COLORS.ally or nil,
			})
		end
	end
	if #rows == 0 then
		table.insert(rows, {
			Left = lootFilterActive() and "no container type matches the selected items" or "no containers in range",
			Right = "-",
		})
	end
	return rows
end

local function lootDropRows()
	local origin = localPosition()
	local drops = GameData and GameData.droppedItems and GameData.droppedItems(origin) or {}
	local rows = {}
	for _, drop in ipairs(drops) do
		if not lootFilterActive() or lootFilterHas(drop.Name) then
			local left = drop.Name
			if drop.Amount then
				left ..= " x" .. drop.Amount
			end
			table.insert(rows, {
				Left = left,
				Right = drop.Distance and (math.floor(drop.Distance) .. "m") or "-",
				RightColor = lootFilterActive() and ESP_COLORS.ally or ESP_COLORS.loot,
				Data = drop,
			})
		end
	end
	if #rows == 0 then
		table.insert(rows, { Left = lootFilterActive() and "no dropped item matches the selected items" or "no dropped items", Right = "-" })
	end
	return rows
end

-- raid looting ---------------------------------------------------------------
local RAID_MATERIALS = { "Wood", "Stone", "Metal", "HighQualityMetal" }
local RAID_STORAGE_NAMES = {
	["Wooden Crate"] = true,
	Furnace = true,
	["Large Furnace"] = true,
	["Electric Furnace"] = true,
	Campfire = true,
	["Sleeping Bag"] = true,
	["Body Bag"] = true,
	["Base Claim"] = true,
}

local function baseCrates(base)
	local deployables = deployablesRoot()
	if deployables == nil or base == nil then
		return 0
	end
	local count = 0
	for _, child in ipairs(deployables:GetChildren()) do
		if child.Name == "Wooden Crate" and child:IsA("Model") then
			local anchor = anchorsOf(child)
			local inside = GameData and GameData.baseInsideTC and GameData.baseInsideTC(base, anchor and anchor.Position or nil) or nil
			if inside == nil or inside == true then
				count += 1
			end
		end
	end
	return count
end

local function baseDecaying(base)
	local decaying = base and base:FindFirstChild("Decaying")
	if decaying == nil then
		return false
	end
	for _, value in ipairs(decaying:GetChildren()) do
		if value:IsA("ValueBase") and value.Value == true then
			return true
		end
	end
	return false
end

local function baseInfo(base)
	local origin = localPosition()
	local anchor = anchorsOf(base)
	local distance = origin and anchor and (anchor.Position - origin).Magnitude or 0
	local counts = numberFolder(base, "Structures")
	return {
		Model = base,
		Id = readNumber(base, "Id"),
		Distance = distance,
		Health = readNumber(base, "Health"),
		Locked = readBool(base, "IsLocked") == true,
		Decaying = baseDecaying(base),
		Crates = baseCrates(base),
		Counts = {
			Wood = counts.Wood or 0,
			Stone = counts.Stone or 0,
			Metal = counts.Metal or 0,
			HQM = counts.HighQualityMetal or 0,
		},
	}
end

local function baseFilterActive()
	return next(state.baseFilter) ~= nil
end

local function baseMatchesFilter(info)
	if not baseFilterActive() then
		return true
	end
	local checks = {
		HQM = info.Counts.HQM > 0,
		Metal = info.Counts.Metal > 0,
		Stone = info.Counts.Stone > 0,
		Wood = info.Counts.Wood > 0,
		Crates = info.Crates > 0,
	}
	local anyOk, allOk = false, true
	for key, on in pairs(state.baseFilter) do
		if on then
			if checks[key] then
				anyOk = true
			else
				allOk = false
			end
		end
	end
	if state.baseFilterAll then
		return allOk
	end
	return anyOk
end

local function baseInfoBits(info)
	local bits = {}
	if info.Counts.HQM > 0 then
		table.insert(bits, "HQM" .. info.Counts.HQM)
	end
	if info.Counts.Metal > 0 then
		table.insert(bits, "M" .. info.Counts.Metal)
	end
	if info.Counts.Stone > 0 then
		table.insert(bits, "S" .. info.Counts.Stone)
	end
	if info.Counts.Wood > 0 then
		table.insert(bits, "W" .. info.Counts.Wood)
	end
	if info.Crates > 0 then
		table.insert(bits, info.Crates .. "c")
	end
	return table.concat(bits, " ")
end

local function baseClaimRows()
	local deployables = deployablesRoot()
	local rows = {}
	if deployables == nil then
		return { { Left = "no deployables folder", Right = "-" } }
	end
	local infos = {}
	for _, child in ipairs(deployables:GetChildren()) do
		if child.Name == "Base Claim" and child:IsA("Model") then
			local info = baseInfo(child)
			if info.Model == state.targetBase or baseMatchesFilter(info) then
				table.insert(infos, info)
			end
		end
	end
	table.sort(infos, function(a, b)
		return a.Distance < b.Distance
	end)
	for _, info in ipairs(infos) do
		local target = info.Model == state.targetBase
		local left = "Base Claim" .. (info.Id and (" #" .. math.floor(info.Id)) or "")
		if target then
			left = "★ " .. left
		end
		table.insert(rows, {
			Left = left,
			Right = math.floor(info.Distance) .. "m · " .. baseInfoBits(info),
			Data = info.Model,
			Selected = target,
			RightColor = target and ESP_COLORS.enemy or nil,
		})
	end
	if #rows == 0 then
		table.insert(rows, { Left = baseFilterActive() and "no base matches the filter" or "no base claims", Right = "-" })
	end
	return rows
end

local function raidBoxes(base)
	local deployables = deployablesRoot()
	local origin = localPosition()
	local boxes = {}
	if deployables == nil or base == nil then
		return boxes
	end
	for _, child in ipairs(deployables:GetChildren()) do
		if child:IsA("Model") then
			local slots = child:GetAttribute("StorageSlots")
			if RAID_STORAGE_NAMES[child.Name] or slots ~= nil then
				local anchor = anchorsOf(child)
				local inside = nil
				if GameData and GameData.baseInsideTC then
					inside = GameData.baseInsideTC(base, anchor and anchor.Position or nil)
				end
				if inside == nil or inside == true then
					local distance = origin and anchor and (anchor.Position - origin).Magnitude or 0
					table.insert(boxes, {
						Model = child,
						Name = child.Name,
						Slots = type(slots) == "number" and math.floor(slots) or 0,
						Distance = distance,
					})
				end
			end
		end
	end
	table.sort(boxes, function(a, b)
		return a.Distance < b.Distance
	end)
	return boxes
end

local function baseContentRows(base)
	if base == nil then
		return { { Left = "pick a base claim", Right = "-" } }
	end
	local rows = {}
	local health = readNumber(base, "Health")
	if health then
		table.insert(rows, { Left = "Health", Right = math.floor(health) .. " HP" })
	end
	local structures = numberFolder(base, "Structures")
	local totalStructures = 0
	for _, material in ipairs(RAID_MATERIALS) do
		local count = structures[material]
		if count and count > 0 then
			totalStructures += count
			local label = shortMaterial(material == "HighQualityMetal" and "High Quality Metal" or material)
			table.insert(rows, { Left = label .. " structures", Right = tostring(math.floor(count)) })
		end
	end
	if totalStructures > 0 then
		table.insert(rows, { Left = "Total structures", Right = tostring(totalStructures) })
	end

	local upkeep = numberFolder(base, "UpkeepRemainder")
	local upkeepBits = {}
	for _, material in ipairs(RAID_MATERIALS) do
		local value = upkeep[material]
		if value and value > 0 then
			local label = shortMaterial(material == "HighQualityMetal" and "High Quality Metal" or material)
			table.insert(upkeepBits, label .. " " .. math.floor(value))
		end
	end
	if #upkeepBits > 0 then
		table.insert(rows, { Left = "Upkeep left", Right = table.concat(upkeepBits, " ") })
	end
	local price = numberFolder(base, "Price")
	local priceBits = {}
	for _, material in ipairs(RAID_MATERIALS) do
		local value = price[material]
		if value and value > 0 then
			local label = shortMaterial(material == "HighQualityMetal" and "High Quality Metal" or material)
			table.insert(priceBits, label .. " " .. math.floor(value))
		end
	end
	if #priceBits > 0 then
		table.insert(rows, { Left = "Upkeep / day", Right = table.concat(priceBits, " ") })
	end

	local locked = readBool(base, "IsLocked")
	local hasLock = readBool(base, "HasLock")
	local code = readBool(base, "Code")
	local security = {}
	if locked then
		table.insert(security, "locked")
	end
	if hasLock then
		table.insert(security, "lock")
	end
	if code then
		table.insert(security, "code")
	end
	table.insert(rows, {
		Left = "Security",
		Right = #security > 0 and table.concat(security, " ") or "none",
		RightColor = locked and ESP_COLORS.ally or ESP_COLORS.danger,
	})

	local inside = GameData and GameData.baseInsideTC and GameData.baseInsideTC(base, localPosition()) or nil
	if inside ~= nil then
		table.insert(rows, {
			Left = "In TC range",
			Right = inside and "yes" or "no",
			RightColor = inside and ESP_COLORS.ally or ESP_COLORS.danger,
		})
	end

	local deployables = deployablesRoot()
	if deployables then
		local turrets, traps, doors = 0, 0, 0
		for _, child in ipairs(deployables:GetChildren()) do
			local anchor = anchorsOf(child)
			local inBase = GameData and GameData.baseInsideTC and GameData.baseInsideTC(base, anchor and anchor.Position or nil) or nil
			if inBase == nil or inBase == true then
				if child.Name == "Auto Turret" then
					turrets += 1
				elseif child.Name == "Shotgun Trap" or child.Name == "Flame Turret" then
					traps += 1
				elseif string.find(child.Name, "Door") then
					doors += 1
				end
			end
		end
		table.insert(rows, { Left = "Auto turrets", Right = tostring(turrets) })
		table.insert(rows, { Left = "Traps", Right = tostring(traps) })
		table.insert(rows, { Left = "Doors", Right = tostring(doors) })
	end

	-- total explosives to wipe every listed structure
	if GameData and GameData.raid then
		local c4, rockets, dynamite = 0, 0, 0
		for _, material in ipairs(RAID_MATERIALS) do
			local count = structures[material]
			if count and count > 0 then
				local ok, raid = pcall(GameData.raid, material == "HighQualityMetal" and "High Quality Metal" or material)
				if ok and raid then
					for _, entry in ipairs(raid.Explosives) do
						if entry.Item == "C4" then
							c4 += entry.Count * count
						elseif entry.Item == "Rocket" then
							rockets += entry.Count * count
						elseif entry.Item == "Dynamite" then
							dynamite += entry.Count * count
						end
					end
				end
			end
		end
		if c4 + rockets + dynamite > 0 then
			table.insert(rows, { Left = "Raid cost", Right = "C4 " .. c4 .. " · Rockets " .. rockets })
			table.insert(rows, { Left = "Raid cost (dyn)", Right = "Dynamite " .. dynamite })
		end
	end

	local decaying = base:FindFirstChild("Decaying")
	if decaying then
		local parts = {}
		for _, value in ipairs(decaying:GetChildren()) do
			if value:IsA("ValueBase") and value.Value == true then
				table.insert(parts, shortMaterial(value.Name))
			end
		end
		if #parts > 0 then
			table.insert(rows, { Left = "Decaying", Right = table.concat(parts, ", "), RightColor = ESP_COLORS.danger })
		end
	end
	return rows
end

local function boxContentRows(box)
	if box == nil then
		return { { Left = "pick a storage box", Right = "-" } }
	end
	local info = (GameData and GameData.storageContents and GameData.storageContents(box)) or { Known = false, Slots = 0, Items = {} }
	local rows = {}
	if info.Known then
		for _, item in ipairs(info.Items) do
			table.insert(rows, { Left = item.Name, Right = "x" .. item.Amount })
		end
		if #rows == 0 then
			table.insert(rows, { Left = "box is empty", Right = "-" })
		end
	else
		table.insert(rows, { Left = "contents not replicated", Right = "open once to load" })
		table.insert(rows, { Left = "slots", Right = tostring(info.Slots) })
	end
	return rows
end

-- raid ESP: every storage / loot container / dropped item on the map ----------
local raidEspBills = {}

local function clearRaidEsp()
	for instance, entry in pairs(raidEspBills) do
		if entry.bill then
			pcall(function()
				entry.bill:Destroy()
			end)
		end
	end
	raidEspBills = {}
end

local function contentsMatchFilters(items)
	if not lootFilterActive() then
		return false
	end
	for _, item in ipairs(items) do
		if state.lootFilters[item.Name] then
			return true
		end
	end
	return false
end

local function raidEspTargets()
	local origin = localPosition()
	local targets = {}
	local seen = {}
	local function add(instance, kind, label, color)
		if instance == nil or seen[instance] then
			return
		end
		local anchor = anchorsOf(instance)
		if anchor == nil then
			return
		end
		local distance = origin and (anchor.Position - origin).Magnitude or 0
		if distance > state.espDistance then
			return
		end
		seen[instance] = true
		table.insert(targets, {
			Instance = instance,
			Anchor = anchor,
			Distance = distance,
			Kind = kind,
			Label = label,
			Color = color,
		})
	end

	local deployables = deployablesRoot()
	if deployables then
		for _, child in ipairs(deployables:GetChildren()) do
			if child:IsA("Model") then
				local slots = child:GetAttribute("StorageSlots")
				if RAID_STORAGE_NAMES[child.Name] or slots ~= nil then
					local info = GameData and GameData.storageContents and GameData.storageContents(child) or nil
					local label = child.Name .. (type(slots) == "number" and (" [" .. math.floor(slots) .. " slots]") or "")
					local color = ESP_COLORS.loot
					local include = true
					if info and info.Known then
						label ..= " · " .. #info.Items .. " items"
						if contentsMatchFilters(info.Items) then
							color = ESP_COLORS.ally
							label = "★ " .. label
						elseif lootFilterActive() then
							include = false
						end
					else
						label ..= " · contents ?"
					end
					if include then
						add(child, "storage", label, color)
					end
				end
			end
		end
	end

	for _, entry in ipairs(nearestNamed(LOOT_CONTAINER_NAMES, lootRoots(), 250, state.espDistance)) do
		if lootFilterMatchesContainer(entry.Instance.Name) then
			local typeName = GameData and GameData.lootContainerType and GameData.lootContainerType(entry.Instance.Name)
			local label = entry.Instance.Name .. (typeName and (" · " .. typeName) or "")
			local match = lootFilterActive()
			add(entry.Instance, "loot", (match and "★ " or "") .. label, match and ESP_COLORS.ally or ESP_COLORS.loot)
		end
	end

	local drops = GameData and GameData.droppedItems and GameData.droppedItems(origin) or {}
	for _, drop in ipairs(drops) do
		if not lootFilterActive() or lootFilterHas(drop.Name) then
			local label = drop.Name .. (drop.Amount and (" x" .. drop.Amount) or "")
			add(drop.Model, "drop", label, lootFilterActive() and ESP_COLORS.ally or ESP_COLORS.loot)
		end
	end

	table.sort(targets, function(a, b)
		return a.Distance < b.Distance
	end)
	return targets
end

local function buildRaidEsp()
	clearRaidEsp()
	if not state.raidESP then
		return
	end
	for _, entry in ipairs(raidEspTargets()) do
		local bill = Instance.new("BillboardGui")
		bill.Name = "decay_raid_esp"
		bill.AlwaysOnTop = true
		bill.Size = UDim2.fromOffset(190, 14)
		bill.StudsOffset = Vector3.new(0, 1.8, 0)
		bill.MaxDistance = state.espDistance
		bill.LightInfluence = 0
		bill.Adornee = entry.Anchor
		bill.ResetOnSpawn = false

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.BuilderSansMedium
		label.TextSize = state.espTextSize
		label.TextColor3 = entry.Color
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.Text = entry.Label
		label.Parent = bill

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = 1
		stroke.Transparency = 0.3
		stroke.Parent = label

		bill.Parent = entry.Anchor
		raidEspBills[entry.Instance] = { bill = bill }
	end
end

-- base claim ESP + target beam ------------------------------------------------
local baseEspBills = {}

local function clearBaseEsp()
	for instance, entry in pairs(baseEspBills) do
		if entry.bill then
			pcall(function()
				entry.bill:Destroy()
			end)
		end
	end
	baseEspBills = {}
end

local function buildBaseEsp()
	clearBaseEsp()
	if not state.baseESP then
		return
	end
	local deployables = deployablesRoot()
	if deployables == nil then
		return
	end
	local infos = {}
	for _, child in ipairs(deployables:GetChildren()) do
		if child.Name == "Base Claim" and child:IsA("Model") then
			local info = baseInfo(child)
			if info.Distance <= state.espDistance and (info.Model == state.targetBase or baseMatchesFilter(info)) then
				table.insert(infos, info)
			end
		end
	end
	table.sort(infos, function(a, b)
		return a.Distance < b.Distance
	end)

	for index = 1, math.min(#infos, 40) do
		local info = infos[index]
		local target = info.Model == state.targetBase
		local parts = {
			"Base" .. (info.Id and (" #" .. math.floor(info.Id)) or ""),
			math.floor(info.Distance) .. "m",
		}
		local mats = baseInfoBits(info)
		if mats ~= "" then
			table.insert(parts, mats)
		end
		if info.Health then
			table.insert(parts, "HP" .. math.floor(info.Health))
		end
		if info.Decaying then
			table.insert(parts, "DECAY")
		end
		if target then
			table.insert(parts, "★ TARGET")
		end

		local color = ESP_COLORS.loot
		if target then
			color = ESP_COLORS.enemy
		elseif info.Decaying then
			color = ESP_COLORS.danger
		elseif info.Locked then
			color = ESP_COLORS.ally
		end

		local bill = Instance.new("BillboardGui")
		bill.Name = "decay_base_esp"
		bill.AlwaysOnTop = true
		bill.Size = UDim2.fromOffset(250, 14)
		bill.StudsOffset = Vector3.new(0, 3.2, 0)
		bill.MaxDistance = state.espDistance
		bill.LightInfluence = 0
		bill.Adornee = info.Model.PrimaryPart or info.Model:FindFirstChildWhichIsA("BasePart", true)
		bill.ResetOnSpawn = false
		if bill.Adornee then
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.Font = Enum.Font.BuilderSansMedium
			label.TextSize = state.espTextSize
			label.TextColor3 = color
			label.TextTruncate = Enum.TextTruncate.AtEnd
			label.Text = table.concat(parts, " · ")
			label.Parent = bill
			local stroke = Instance.new("UIStroke")
			stroke.Color = Color3.new(0, 0, 0)
			stroke.Thickness = 1
			stroke.Transparency = 0.3
			stroke.Parent = label
			bill.Parent = bill.Adornee
			baseEspBills[info.Model] = { bill = bill }
		end
	end
end

local targetBeamPart = nil

local function clearTargetBeam()
	if targetBeamPart then
		pcall(function()
			targetBeamPart:Destroy()
		end)
		targetBeamPart = nil
	end
end
local function updateTargetBeam()
	local base = state.targetBase
	local character = LocalPlayer.Character
	local head = character and character:FindFirstChild("Head")
	if not state.baseESP or base == nil or base.Parent == nil or head == nil then
		clearTargetBeam()
		return
	end
	local anchor = anchorsOf(base)
	if anchor == nil then
		clearTargetBeam()
		return
	end
	local origin = head.Position
	local direction = anchor.Position - origin
	local distance = direction.Magnitude
	if distance <= 0.5 then
		clearTargetBeam()
		return
	end
	if targetBeamPart == nil or targetBeamPart.Parent == nil then
		local part = Instance.new("Part")
		part.Name = "decay_base_target_beam"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = ESP_COLORS.enemy
		part.Transparency = 0.35
		part.Size = Vector3.new(0.08, 0.08, 1)
		part.Parent = workspace
		targetBeamPart = part
	end
	targetBeamPart.Size = Vector3.new(0.08, 0.08, distance)
	targetBeamPart.CFrame = CFrame.lookAt(origin + direction * 0.5, anchor.Position)
end

-- scientist / bandit folders only: never walk a whole monument (too many parts)
local function npcRoots()
	local roots = { workspace:FindFirstChild("Animals"), workspace:FindFirstChild("Junkpiles") }
	local monuments = workspace:FindFirstChild("GeneratedMonuments")
	if monuments then
		for _, monument in ipairs(monuments:GetChildren()) do
			for _, folderName in ipairs({ "Scientists", "BanditCamp", "AirfieldPuzzle" }) do
				local folder = monument:FindFirstChild(folderName)
				if folder then
					table.insert(roots, folder)
				end
			end
		end
	end
	return roots
end

local structureList = world:AddList({ Title = "Structures nearby", MaxRows = 10 })

world:AddToggle({
	Name = "Structure ESP",
	Callback = function(value)
		state.structureESP = value
		if not value then
			clearWorldEsp("structure")
			structureList.SetRows({})
		end
	end,
})

world:AddToggle({
	Name = "NPC / Animal ESP",
	Callback = function(value)
		state.npcESP = value
		if not value then
			clearWorldEsp("npc")
		end
	end,
})

world:AddToggle({
	Name = "Vehicle ESP",
	Callback = function(value)
		state.vehicleESP = value
		if not value then
			clearWorldEsp("vehicle")
		end
	end,
})

-- Items tab ------------------------------------------------------------------
-- Dedicated page: pick a target player, see every item the client can detect
-- as inventory-style slots (danger outline: red = explosives, indigo = guns),
-- click a slot for its 3D model + stats.
local DANGER_RANK = { explosive = 1, gun = 2, ammo = 3, tool = 4, other = 5 }

local function dangerOf(itemName)
	local item = GameData and GameData.getItem and GameData.getItem(itemName)
	if item and type(item.ExplosionDamage) == "number" and item.ExplosionDamage >= 50 then
		return "explosive", ESP_COLORS.danger
	end
	if item and item.Type == "Gun" then
		return "gun", Color3.fromHex("#818CF8")
	end
	if item and item.Type == "Ammo" then
		return "ammo", Color3.fromHex("#B4B8CC")
	end
	return "tool", Color3.fromHex("#7E8299")
end

itemsTab:AddLabel({
	Name = "ItemsHeader",
	Bold = true,
	Text = "Target inventory (detected from replicated data)",
})

local itemsTargetLabel = itemsTab:AddLabel({
	Name = "ItemsTarget",
	Text = "Target: none",
})

local itemTarget = nil
local itemSelectedName = nil
local itemPreview, itemDetail, itemSlots
local refreshItemsTab

local function selectItemSlot(slot)
	local entry = slot and slot.Data
	if entry == nil or entry.Name == nil or entry.Name == "none" then
		return
	end
	itemSelectedName = entry.Name
	local model = entry.Model or (GameData and GameData.itemModel and GameData.itemModel(entry.Name))
	if itemPreview then
		itemPreview:SetModel(model)
		itemPreview:SetLabel(((itemTarget and itemTarget.Name) or "?") .. " · " .. entry.Name)
	end
	local item = GameData and GameData.getItem and GameData.getItem(entry.Name)
	local kind, color = dangerOf(entry.Name)
	local rows = {
		{ Left = "Name", Right = entry.Name },
		{ Left = "Source", Right = entry.Source or "-" },
		{ Left = "Type", Right = (item and item.Type) or "-" },
		{ Left = "Danger", Right = kind, RightColor = color },
	}
	if item and item.Damage then
		table.insert(rows, { Left = "Damage", Right = tostring(item.Damage) })
	end
	if item and item.ExplosionDamage then
		table.insert(rows, { Left = "Explosion", Right = tostring(item.ExplosionDamage) .. " struct" })
	end
	if item and item.MaxAmmo then
		table.insert(rows, { Left = "Magazine", Right = tostring(item.MaxAmmo) })
	end
	if itemDetail then
		itemDetail.SetRows(rows)
	end
end

local itemTargetList = itemsTab:AddList({
	Title = "Players (click to target)",
	MaxRows = 8,
	OnClick = function(row)
		if row and row.Data then
			itemTarget = row.Data
			itemSelectedName = nil
			refreshItemsTab()
		end
	end,
})

itemSlots = itemsTab:AddSlotGrid({
	Title = "Detected items (danger outline)",
	Columns = 5,
	Cell = 54,
	OnClick = function(slot)
		selectItemSlot(slot)
	end,
})
itemPreview = itemsTab:AddModelView({ Title = "Item model", Size = 160 })
itemDetail = itemsTab:AddList({ Title = "Item info", MaxRows = 10 })

refreshItemsTab = function()
	local targetRows = playerItemsRows()
	if itemTargetList then
		itemTargetList.SetRows(targetRows)
	end

	if itemTarget == nil or itemTarget.Parent == nil then
		if itemTarget ~= nil and itemTarget.Parent == nil then
			itemTarget = nil
			itemSelectedName = nil
		end
		itemsTargetLabel.Set("Target: none")
		itemSlots.SetSlots({})
		itemPreview:Clear()
		itemDetail.SetRows({ { Left = "pick a player above", Right = "-" } })
		return
	end

	local loadout = playerLoadout(itemTarget)
	local detected = loadout and #loadout.Items or 0
	itemsTargetLabel.Set("Target: " .. itemTarget.Name .. " · " .. detected .. " detected")

	local slots = {}
	if loadout then
		for _, entry in ipairs(loadout.Items) do
			local kind, color = dangerOf(entry.Name)
			local item = GameData and GameData.getItem and GameData.getItem(entry.Name)
			local icon = item and item.Image or ""
			local assetId = type(icon) == "string" and string.match(icon, "id=(%d+)") or nil
			if assetId then
				icon = "rbxassetid://" .. assetId
			end
			table.insert(slots, {
				Name = entry.Name,
				Source = entry.Source,
				Icon = icon,
				Danger = color,
				Kind = kind,
				Data = entry,
				Selected = entry.Name == itemSelectedName,
			})
		end
	end
	table.sort(slots, function(a, b)
		if a.Kind ~= b.Kind then
			return DANGER_RANK[a.Kind] < DANGER_RANK[b.Kind]
		end
		return a.Name < b.Name
	end)

	if #slots == 0 then
		table.insert(slots, {
			Name = "no detected items",
			Kind = "other",
			Danger = Color3.fromHex("#7E8299"),
			Data = { Name = "none", Source = "-" },
		})
		itemSlots.SetSlots(slots)
		itemDetail.SetRows(loadoutDetailRows(loadout))
		itemPreview:Clear()
		return
	end

	itemSlots.SetSlots(slots)
	if itemSelectedName == nil then
		selectItemSlot(slots[1])
	end
end

itemsTab:AddButton({
	Name = "Refresh items",
	Callback = function()
		refreshItemsTab()
	end,
})
itemsTab:AddLabel({
	Name = "ItemsNote",
	Muted = true,
	Text = "กระเป๋าจริงไม่ถูก replicate — slots จาก held/skins/research/crafting · แดง=ระเบิด, ม่วง=ปืน",
})

refreshItemsTab()

-- Inventory tab --------------------------------------------------------------
local invSort = "Name A-Z"
local storageSort = "Name A-Z"
local selectedStorage = nil
local selectedInvName = nil

local function itemTypeOf(name)
	local item = GameData and GameData.getItem and GameData.getItem(name)
	return item and item.Type or "Other"
end

local function sortSlotList(slots, mode)
	local copy = {}
	for index, slot in ipairs(slots) do
		copy[index] = slot
	end
	table.sort(copy, function(a, b)
		local aType = itemTypeOf(a.Name)
		local bType = itemTypeOf(b.Name)
		if mode == "Name Z-A" then
			if a.Name ~= b.Name then
				return a.Name > b.Name
			end
		elseif mode == "Amount high-low" then
			if (a.Amount or 0) ~= (b.Amount or 0) then
				return (a.Amount or 0) > (b.Amount or 0)
			end
		elseif mode == "Amount low-high" then
			if (a.Amount or 0) ~= (b.Amount or 0) then
				return (a.Amount or 0) < (b.Amount or 0)
			end
		elseif mode == "Type" and aType ~= bType then
			return aType < bType
		end
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		return (a.Amount or 0) > (b.Amount or 0)
	end)
	return copy
end

local function slotGridRows(slots, selectedName)
	local rows = {}
	for _, slot in ipairs(slots) do
		local kind, color = dangerOf(slot.Name)
		local item = GameData and GameData.getItem and GameData.getItem(slot.Name)
		local icon = item and item.Image or ""
		local assetId = type(icon) == "string" and string.match(icon, "id=(%d+)") or nil
		if assetId then
			icon = "rbxassetid://" .. assetId
		end
		table.insert(rows, {
			Name = slot.Name,
			Icon = icon,
			Danger = color,
			Kind = kind,
			Count = slot.Amount,
			Data = slot,
			Selected = selectedName == slot.Name,
		})
	end
	return rows
end

local inventoryPreview, inventoryDetail, refreshInventoryTab

local function selectInventorySlot(slot, source)
	if slot == nil then
		return
	end
	selectedInvName = slot.Name
	inventoryPreview:SetModel(GameData and GameData.itemModel and GameData.itemModel(slot.Name) or nil)
	inventoryPreview:SetLabel((source or "inventory") .. " · " .. slot.Name)
	local item = GameData and GameData.getItem and GameData.getItem(slot.Name)
	local rows = {
		{ Left = "Item", Right = slot.Name },
		{ Left = "Amount", Right = tostring(slot.Amount or 1) },
		{ Left = "Type", Right = (item and item.Type) or "-" },
		{ Left = "Slot", Right = tostring(slot.Slot or "-") },
	}
	inventoryDetail.SetRows(rows)
end

inventoryTab:AddLabel({
	Name = "InventoryHeader",
	Bold = true,
	Text = "Sort carried inventory and opened storage (client view)",
})

local inventoryGrid = inventoryTab:AddSlotGrid({
	Title = "My inventory (sorted)",
	Columns = 6,
	Cell = 50,
	OnClick = function(slot)
		selectInventorySlot(slot and slot.Data, "inventory")
	end,
})
local inventorySummary = inventoryTab:AddLabel({ Name = "InventorySummary", Muted = true, Text = "Slots: 0" })
inventoryTab:AddSegmented({
	Title = "Inventory sort",
	Options = {
		{ Label = "A-Z", Value = "Name A-Z" },
		{ Label = "Z-A", Value = "Name Z-A" },
		{ Label = "Amt ↓", Value = "Amount high-low" },
		{ Label = "Amt ↑", Value = "Amount low-high" },
		{ Label = "Type", Value = "Type" },
	},
	Default = "Name A-Z",
	Callback = function(value)
		invSort = value
		refreshInventoryTab()
	end,
})
inventoryTab:AddButton({
	Name = "Refresh inventory",
	Callback = function()
		refreshInventoryTab()
	end,
})

local storageList = inventoryTab:AddList({
	Title = "Opened storages (click)",
	MaxRows = 6,
	OnClick = function(row)
		if row and row.Data then
			selectedStorage = row.Data
			selectedInvName = nil
			refreshInventoryTab()
		end
	end,
})
local storageGrid = inventoryTab:AddSlotGrid({
	Title = "Storage slots (sorted)",
	Columns = 6,
	Cell = 50,
	OnClick = function(slot)
		selectInventorySlot(slot and slot.Data, "storage")
	end,
})
local storageSummary = inventoryTab:AddLabel({ Name = "StorageSummary", Muted = true, Text = "Storage: none" })
inventoryTab:AddSegmented({
	Title = "Storage sort",
	Options = {
		{ Label = "A-Z", Value = "Name A-Z" },
		{ Label = "Z-A", Value = "Name Z-A" },
		{ Label = "Amt ↓", Value = "Amount high-low" },
		{ Label = "Amt ↑", Value = "Amount low-high" },
		{ Label = "Type", Value = "Type" },
	},
	Default = "Name A-Z",
	Callback = function(value)
		storageSort = value
		refreshInventoryTab()
	end,
})
inventoryTab:AddButton({
	Name = "Refresh storage",
	Callback = function()
		refreshInventoryTab()
	end,
})

inventoryPreview = inventoryTab:AddModelView({ Title = "Item model", Size = 160 })
inventoryDetail = inventoryTab:AddList({ Title = "Item info", MaxRows = 8 })

refreshInventoryTab = function()
	if GameData == nil or GameData.inventory == nil then
		inventorySummary.Set("gamedata.lua missing")
		return
	end
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local inventory = GameData.inventory(playerGui)
	local slots = sortSlotList(inventory.Slots or {}, invSort)
	local gridRows = slotGridRows(slots, selectedInvName)
	inventoryGrid.SetSlots(gridRows)
	local gridFrame = inventoryGrid.Object and inventoryGrid.Object:FindFirstChild("Grid")
	if gridFrame then
		for _, c in ipairs(gridFrame:GetChildren()) do
		end
	end
	local total = 0
	for _, slot in ipairs(slots) do
		total += slot.Amount or 0
	end
	inventorySummary.Set(("Slots: %d · Items: %d · sort: %s"):format(#slots, total, invSort))

	local views = GameData.storageViews and GameData.storageViews(playerGui) or {}
	local storageRows = {}
	for _, view in ipairs(views) do
		table.insert(storageRows, {
			Left = tostring(view.Key),
			Right = #view.Slots .. " slots",
			Data = view,
			RightColor = selectedStorage and selectedStorage.Key == view.Key and ESP_COLORS.ally or nil,
		})
	end
	if #storageRows == 0 then
		table.insert(storageRows, { Left = "no opened storage", Right = "open a box first" })
	end
	storageList.SetRows(storageRows)

	if selectedStorage ~= nil then
		local found = nil
		for _, view in ipairs(views) do
			if view.Key == selectedStorage.Key then
				found = view
			end
		end
		selectedStorage = found
	end

	if selectedStorage then
		local sorted = sortSlotList(selectedStorage.Slots, storageSort)
		storageGrid.SetSlots(slotGridRows(sorted, selectedInvName))
		storageSummary.Set(("Storage %s · %d slots · sort: %s"):format(selectedStorage.Key, #sorted, storageSort))
	else
		storageGrid.SetSlots({})
		storageSummary.Set("Storage: none")
	end
end

inventoryTab:AddLabel({
	Name = "InventoryNote",
	Muted = true,
	Text = "sort เป็นมุมมอง client (ไม่ยิง remote) — inventory/storage จริงยังเป็น server-side",
})

refreshInventoryTab()

-- Resources tab --------------------------------------------------------------
local resourceFilterOptions = { "All" }
for _, name in ipairs(RESOURCE_NAMES) do
	table.insert(resourceFilterOptions, name)
end

resourcesTab:AddToggle({
	Name = "Resource ESP (all resources)",
	Callback = function(value)
		state.resourceESP = value
		if not value then
			clearWorldEsp("resource")
		end
	end,
})
resourcesTab:AddAccordion({
	Name = "Resource filter",
	Options = resourceFilterOptions,
	Default = "All",
	Callback = function(value)
		state.resourceFilter = value
		clearWorldEsp("resource")
	end,
})
local resourceList = resourcesTab:AddList({ Title = "Resources nearby (x · nearest)", MaxRows = 12 })
local resourceNodeList = resourcesTab:AddList({ Title = "Nearest nodes", MaxRows = 12 })
resourceList.SetRows(resourceSummaryRows())
resourceNodeList.SetRows(resourceNodeRows())
resourcesTab:AddButton({
	Name = "Scan resources",
	Callback = function()
		resourceList.SetRows(resourceSummaryRows())
		resourceNodeList.SetRows(resourceNodeRows())
	end,
})
resourcesTab:AddLabel({
	Name = "ResourceNote",
	Muted = true,
	Text = "ESP distance ปรับได้ที่ Visuals → ESP distance",
})

-- Loot tab -------------------------------------------------------------------
lootTab:AddToggle({
	Name = "Loot ESP (containers / drops)",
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
local lootFilterLabel = lootTab:AddLabel({ Name = "LootFilter", Text = "Tracking: all loot" })
local refreshLootTab
lootTab:AddSearchBar({
	Title = "Search items",
	Placeholder = "Search items (e.g. rope, signs)...",
	Callback = function(text)
		state.lootSearch = text
		refreshLootTab()
	end,
})
local lootItemSlots = lootTab:AddSlotGrid({
	Title = "Pick an item to find",
	Columns = 6,
	Cell = 50,
	OnClick = function(slot)
		local name = slot and slot.Name
		if type(name) == "string" and name ~= "" then
			if state.lootFilters[name] then
				state.lootFilters[name] = nil
			else
				state.lootFilters[name] = true
			end
		end
		lootFilterLabel.Set(lootFilterText())
		if state.lootESP then
			clearObjectEsp()
			buildObjectEsp("loot", ESP_COLORS.loot)
		end
		refreshLootTab()
	end,
})
lootTab:AddButton({
	Name = "Select all shown items",
	Callback = function()
		if GameData == nil or GameData.lootItemNames == nil then
			return
		end
		local query = string.lower(state.lootSearch or "")
		for _, name in ipairs(GameData.lootItemNames()) do
			if query == "" or string.find(string.lower(name), query, 1, true) then
				state.lootFilters[name] = true
			end
		end
		lootFilterLabel.Set(lootFilterText())
		if state.lootESP then
			clearObjectEsp()
			buildObjectEsp("loot", ESP_COLORS.loot)
		end
		refreshLootTab()
	end,
})
lootTab:AddButton({
	Name = "Clear loot filter",
	Callback = function()
		state.lootFilters = {}
		lootFilterLabel.Set(lootFilterText())
		if state.lootESP then
			clearObjectEsp()
			buildObjectEsp("loot", ESP_COLORS.loot)
		end
		refreshLootTab()
	end,
})
local lootTableList = lootTab:AddList({ Title = "Loot table (click a container)", MaxRows = 14 })
local lootContainerList = lootTab:AddList({
	Title = "Containers nearby (click for loot)",
	MaxRows = 12,
	OnClick = function(row)
		local data = row and row.Data
		if data == nil then
			return
		end
		if data.Type == nil then
			lootTableList.SetRows({ { Left = "no replicated loot table for " .. tostring(data.Name), Right = "-" } })
			return
		end
		local table_ = GameData and GameData.lootTable and GameData.lootTable(data.Type) or nil
		if table_ == nil then
			lootTableList.SetRows({ { Left = "loot data unavailable", Right = "-" } })
			return
		end
		local rows = {}
		for _, entry in ipairs(table_.Rows) do
			local tracked = state.lootFilters[entry.Item] == true
			local amount = entry.Min == entry.Max and tostring(entry.Min) or (entry.Min .. "-" .. entry.Max)
			table.insert(rows, {
				Left = (tracked and "★ " or "") .. entry.Item .. " ×" .. amount,
				Right = entry.Chance .. "%",
				RightColor = tracked and ESP_COLORS.ally or nil,
			})
		end
		if #rows == 0 then
			table.insert(rows, { Left = "empty loot table", Right = "-" })
		end
		lootTableList.SetRows(rows)
	end,
})
local lootDropList = lootTab:AddList({ Title = "Dropped items nearby", MaxRows = 12 })

refreshLootTab = function()
	if GameData == nil then
		return
	end
	lootFilterLabel.Set(lootFilterText())
	if GameData.lootItemNames then
		local slots = {}
		local query = string.lower(state.lootSearch or "")
		for _, name in ipairs(GameData.lootItemNames()) do
			if query == "" or string.find(string.lower(name), query, 1, true) then
				local kind, color = dangerOf(name)
				local item = GameData.getItem and GameData.getItem(name) or nil
				local icon = item and item.Image or ""
				local assetId = type(icon) == "string" and string.match(icon, "id=(%d+)") or nil
				if assetId then
					icon = "rbxassetid://" .. assetId
				end
				table.insert(slots, {
					Name = name,
					Icon = icon,
					Danger = color,
					Kind = kind,
					Data = { Name = name, Source = "loot" },
					Selected = state.lootFilters[name] == true,
				})
			end
		end
		lootItemSlots.SetSlots(slots)
	end
	lootContainerList.SetRows(lootContainerRows())
	lootDropList.SetRows(lootDropRows())
end

refreshLootTab()

-- Raid tab -------------------------------------------------------------------
local RaidUI = {}
local function buildRaidTab()
-- map-wide box scan (cards) ----------------------------------------------------
local function itemIcon(name)
	local item = GameData and GameData.getItem and GameData.getItem(name)
	local image = item and item.Image or ""
	local assetId = type(image) == "string" and string.match(image, "id=(%d+)") or nil
	if assetId then
		return "rbxassetid://" .. assetId
	end
	return image
end

local function allBoxInfos()
	local deployables = deployablesRoot()
	local origin = localPosition()
	local infos = {}
	local seen = {}
	local bases = {}
	if deployables then
		for _, child in ipairs(deployables:GetChildren()) do
			if child.Name == "Base Claim" and child:IsA("Model") then
				table.insert(bases, child)
			end
		end
	end
	local function baseOf(anchor)
		if anchor == nil or GameData == nil or GameData.baseInsideTC == nil then
			return nil
		end
		for _, base in ipairs(bases) do
			if GameData.baseInsideTC(base, anchor.Position) == true then
				return base
			end
		end
		return nil
	end
	if deployables then
		for _, child in ipairs(deployables:GetChildren()) do
			if child:IsA("Model") and child.Name ~= "Base Claim" then
				local slots = child:GetAttribute("StorageSlots")
				if RAID_STORAGE_NAMES[child.Name] or slots ~= nil then
					local anchor = anchorsOf(child)
					local distance = origin and anchor and (anchor.Position - origin).Magnitude or 0
					local contents = GameData and GameData.storageContents and GameData.storageContents(child) or nil
					table.insert(infos, {
						Kind = "storage",
						Model = child,
						Name = child.Name,
						Distance = distance,
						Slots = contents and contents.Slots or 0,
						Contents = contents,
						Base = baseOf(anchor),
					})
					seen[child] = true
				end
			end
		end
	end
	for _, entry in ipairs(nearestNamed(LOOT_CONTAINER_NAMES, lootRoots(), 400, math.huge)) do
		if not seen[entry.Instance] then
			seen[entry.Instance] = true
			local typeName = GameData and GameData.lootContainerType and GameData.lootContainerType(entry.Instance.Name) or nil
			table.insert(infos, {
				Kind = "loot",
				Model = entry.Instance,
				Name = entry.Instance.Name,
				Distance = entry.Distance,
				ContainerType = typeName,
			})
		end
	end
	local drops = GameData and GameData.droppedItems and GameData.droppedItems(origin) or {}
	for _, drop in ipairs(drops) do
		table.insert(infos, {
			Kind = "drop",
			Model = drop.Model,
			Name = drop.Name,
			Distance = drop.Distance or 0,
			Amount = drop.Amount,
		})
	end
	table.sort(infos, function(a, b)
		return a.Distance < b.Distance
	end)
	return infos
end

local function boxInfoMatches(info)
	if not lootFilterActive() then
		return true
	end
	if info.Kind == "drop" then
		return lootFilterHas(info.Name)
	end
	if info.Kind == "loot" then
		return info.ContainerType == nil
			or (GameData and GameData.lootContains and GameData.lootContains(info.ContainerType, next(state.lootFilters)))
			or lootFilterMatchesContainer(info.Name)
	end
	if info.Kind == "storage" then
		if info.Contents and info.Contents.Known then
			return contentsMatchFilters(info.Contents.Items)
		end
		return true
	end
	return true
end

local function baseCards()
	local cards = {}
	for _, row in ipairs(baseClaimRows()) do
		if row.Data ~= nil then
			local info = baseInfo(row.Data)
			local target = info.Model == state.targetBase
			table.insert(cards, {
				Title = (target and "★ " or "") .. "Base Claim" .. (info.Id and (" #" .. math.floor(info.Id)) or ""),
				Subtitle = baseInfoBits(info),
				Meta = math.floor(info.Distance) .. "m",
				Hint = info.Decaying and "DECAYING" or (info.Locked and "locked" or "open"),
				Icon = itemIcon("Base Claim"),
				Danger = info.Decaying and ESP_COLORS.danger or nil,
				Data = { Kind = "base", Model = info.Model, Info = info },
				Selected = target,
			})
		end
	end
	return cards
end

local function boxCards()
	local cards = {}
	for _, info in ipairs(allBoxInfos()) do
		if boxInfoMatches(info) then
			local title, subtitle, hint, danger, icon
			if info.Kind == "storage" then
				title = info.Name
				subtitle = (info.Slots > 0 and (info.Slots .. " slots") or "storage") .. (info.Base and " · in base" or "")
				icon = itemIcon(info.Name)
				if info.Contents and info.Contents.Known then
					subtitle ..= " · " .. #info.Contents.Items .. " items"
					if contentsMatchFilters(info.Contents.Items) then
						hint = "★ contains tracked item"
						danger = ESP_COLORS.ally
					else
						hint = "contents loaded"
					end
				else
					hint = "contents ? · open once to load"
				end
			elseif info.Kind == "loot" then
				title = info.Name
				subtitle = info.ContainerType or "loot container"
				icon = itemIcon(info.Name)
				if lootFilterActive() and lootFilterMatchesContainer(info.Name) then
					hint = "★ may contain tracked item"
					danger = ESP_COLORS.ally
				else
					hint = info.ContainerType and ("loot table: " .. info.ContainerType) or "unknown loot table"
				end
			else
				title = info.Name .. (info.Amount and (" x" .. info.Amount) or "")
				subtitle = "dropped item"
				icon = itemIcon(info.Name)
				if lootFilterHas(info.Name) then
					hint = "★ tracked"
					danger = ESP_COLORS.ally
				else
					hint = "on the ground"
				end
			end
			table.insert(cards, {
				Title = title,
				Subtitle = subtitle,
				Meta = math.floor(info.Distance) .. "m",
				Hint = hint,
				Icon = icon,
				Danger = danger,
				Data = info,
				Selected = state.raidBoxModel == info.Model,
			})
		end
	end
	local total = #cards
	while #cards > 80 do
		table.remove(cards)
	end
	return cards, total
end

raidLootTab:AddLabel({
	Name = "RaidHeader",
	Bold = true,
	Text = "Raid looting (base claim target)",
})
local raidTargetLabel = raidLootTab:AddLabel({ Name = "RaidTarget", Text = "Target: none" })
local raidBase = nil
local raidBox = nil
local refreshRaidLootTab
local refreshRaidFilterGrid

raidLootTab:AddToggle({
	Name = "Base Claim ESP (range + materials)",
	Default = false,
	Callback = function(value)
		state.baseESP = value
		if value then
			buildBaseEsp()
			updateTargetBeam()
		else
			clearBaseEsp()
			clearTargetBeam()
		end
	end,
})

local baseFilterChips = raidLootTab:AddChipRow({
	Title = "Base filter (any selected material / crates)",
	Options = { "HQM", "Metal", "Stone", "Wood", "Crates" },
	OnClick = function(_, _, selectedSet)
		state.baseFilter = {}
		for name, on in pairs(selectedSet) do
			if on then
				state.baseFilter[name] = true
			end
		end
		refreshRaidLootTab()
		buildBaseEsp()
	end,
})
raidLootTab:AddToggle({
	Name = "Base filter: require all selected",
	Default = false,
	Callback = function(value)
		state.baseFilterAll = value
		refreshRaidLootTab()
		buildBaseEsp()
	end,
})
raidLootTab:AddButton({
	Name = "Clear base filter",
	Callback = function()
		state.baseFilter = {}
		baseFilterChips.SetSelected({})
		refreshRaidLootTab()
		buildBaseEsp()
	end,
})
raidLootTab:AddButton({
	Name = "Next nearest base target",
	Callback = function()
		local rows = baseClaimRows()
		local bases = {}
		for _, row in ipairs(rows) do
			if row.Data ~= nil then
				table.insert(bases, row.Data)
			end
		end
		if #bases == 0 then
			return
		end
		local nextBase = bases[1]
		if state.targetBase ~= nil then
			for index, base in ipairs(bases) do
				if base == state.targetBase then
					nextBase = bases[(index % #bases) + 1]
					break
				end
			end
		end
		state.targetBase = nextBase
		raidBase = nextBase
		raidBox = nil
		refreshRaidLootTab()
		buildBaseEsp()
		updateTargetBeam()
	end,
})
raidLootTab:AddButton({
	Name = "Clear base target",
	Callback = function()
		state.targetBase = nil
		raidBase = nil
		raidBox = nil
		refreshRaidLootTab()
		buildBaseEsp()
		clearTargetBeam()
	end,
})

raidLootTab:AddToggle({
	Name = "Raid ESP (all storage / loot in map)",
	Default = false,
	Callback = function(value)
		state.raidESP = value
		if value then
			buildRaidEsp()
		else
			clearRaidEsp()
		end
	end,
})

local raidFilterLabel = raidLootTab:AddLabel({ Name = "RaidFilter", Text = "Tracking: all loot" })
raidLootTab:AddSearchBar({
	Title = "Search raid items",
	Placeholder = "Search items (e.g. crate, hqm)...",
	Callback = function(text)
		state.raidSearch = text
		refreshRaidFilterGrid()
	end,
})
local raidFilterGrid = raidLootTab:AddSlotGrid({
	Title = "Items to find (multi-select)",
	Columns = 6,
	Cell = 50,
	OnClick = function(slot)
		local name = slot and slot.Name
		if type(name) == "string" and name ~= "" then
			if state.lootFilters[name] then
				state.lootFilters[name] = nil
			else
				state.lootFilters[name] = true
			end
		end
		refreshRaidFilterGrid()
		if state.raidESP then
			buildRaidEsp()
		end
		if state.lootESP then
			clearObjectEsp()
			buildObjectEsp("loot", ESP_COLORS.loot)
		end
		refreshLootTab()
	end,
})
raidLootTab:AddButton({
	Name = "Select all shown raid items",
	Callback = function()
		if GameData == nil or GameData.lootItemNames == nil then
			return
		end
		local query = string.lower(state.raidSearch or "")
		for _, name in ipairs(GameData.lootItemNames()) do
			if query == "" or string.find(string.lower(name), query, 1, true) then
				state.lootFilters[name] = true
			end
		end
		refreshRaidFilterGrid()
		if state.raidESP then
			buildRaidEsp()
		end
		if state.lootESP then
			clearObjectEsp()
			buildObjectEsp("loot", ESP_COLORS.loot)
		end
		refreshLootTab()
	end,
})
raidLootTab:AddButton({
	Name = "Clear raid item filter",
	Callback = function()
		state.lootFilters = {}
		refreshRaidFilterGrid()
		if state.raidESP then
			buildRaidEsp()
		end
		if state.lootESP then
			clearObjectEsp()
			buildObjectEsp("loot", ESP_COLORS.loot)
		end
		refreshLootTab()
	end,
})

local function raidFilterNames()
	local set, names = {}, {}
	local function add(name)
		if type(name) == "string" and name ~= "" and not set[name] then
			set[name] = true
			table.insert(names, name)
		end
	end
	if GameData and GameData.lootItemNames then
		for _, name in ipairs(GameData.lootItemNames()) do
			add(name)
		end
	end
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local views = GameData and GameData.storageViews and GameData.storageViews(playerGui) or {}
	for _, view in ipairs(views) do
		for _, slot in ipairs(view.Slots) do
			add(slot.Name)
		end
	end
	local origin = localPosition()
	local drops = GameData and GameData.droppedItems and GameData.droppedItems(origin) or {}
	for _, drop in ipairs(drops) do
		add(drop.Name)
	end
	table.sort(names)
	return names
end

refreshRaidFilterGrid = function()
	if GameData == nil then
		return
	end
	raidFilterLabel.Set(lootFilterText())
	local slots = {}
	local query = string.lower(state.raidSearch or "")
	for _, name in ipairs(raidFilterNames()) do
		if query == "" or state.lootFilters[name] or string.find(string.lower(name), query, 1, true) then
			local kind, color = dangerOf(name)
			local item = GameData.getItem and GameData.getItem(name) or nil
			local icon = item and item.Image or ""
			local assetId = type(icon) == "string" and string.match(icon, "id=(%d+)") or nil
			if assetId then
				icon = "rbxassetid://" .. assetId
			end
			table.insert(slots, {
				Name = name,
				Icon = icon,
				Danger = color,
				Kind = kind,
				Data = { Name = name, Source = "raid" },
				Selected = state.lootFilters[name] == true,
			})
		end
	end
	raidFilterGrid.SetSlots(slots)
end

local showHoverCard
local raidPreview, raidHoverInfo, raidBaseCards, raidBoxCards

raidBaseCards = raidLootTab:AddCardGrid({
	Title = "Base claims (hover details, click target)",
	CardHeight = 66,
	OnHover = function(card)
		showHoverCard(card)
	end,
	OnClick = function(card)
		state.targetBase = card.Data.Model
		state.raidBoxModel = nil
		refreshRaidLootTab()
		showHoverCard(card)
		buildBaseEsp()
		updateTargetBeam()
	end,
})
raidBoxCards = raidLootTab:AddCardGrid({
	Title = "Boxes in map (nearest 80 · hover items)",
	CardHeight = 66,
	OnHover = function(card)
		showHoverCard(card)
	end,
	OnClick = function(card)
		state.raidBoxModel = card.Data.Model
		refreshRaidLootTab()
		showHoverCard(card)
	end,
})
raidPreview = raidLootTab:AddModelView({ Title = "Hovered box / base model", Size = 160 })
raidHoverInfo = raidLootTab:AddList({ Title = "Hovered details", MaxRows = 14 })
raidLootTab:AddButton({
	Name = "Scan raid targets",
	Callback = function()
		refreshRaidLootTab()
	end,
})
raidLootTab:AddLabel({
	Name = "RaidNote",
	Muted = true,
	Text = "กล่องของฐานอื่นจะรู้ของข้างในหลังเปิดกล่องครั้งเดียว (เกมไม่ replicate ก่อนเปิด)",
})

showHoverCard = function(card)
	local data = card and card.Data
	if data == nil then
		return
	end
	if data.Kind == "base" then
		local info = data.Info or baseInfo(data.Model)
		raidPreview:SetModel(data.Model)
		raidPreview:SetLabel("Base Claim" .. (info.Id and (" #" .. math.floor(info.Id)) or "") .. " · " .. math.floor(info.Distance) .. "m")
		local rows = baseContentRows(data.Model)
		local boxes = {}
		for _, box in ipairs(allBoxInfos()) do
			if box.Base == data.Model then
				table.insert(boxes, box)
			end
		end
		if #boxes > 0 then
			table.insert(rows, { Left = "Boxes in base", Right = tostring(#boxes) })
			for index = 1, math.min(#boxes, 6) do
				local box = boxes[index]
				local text = box.Name
				if box.Contents and box.Contents.Known then
					text ..= " (" .. #box.Contents.Items .. " items)"
				else
					text ..= " (?)"
				end
				table.insert(rows, { Left = "• " .. text, Right = "" })
			end
		end
		raidHoverInfo.SetRows(rows)
	elseif data.Kind == "storage" then
		raidPreview:SetModel(data.Model)
		raidPreview:SetLabel(data.Name .. " · " .. math.floor(data.Distance) .. "m")
		raidHoverInfo.SetRows(boxContentRows(data.Model))
	elseif data.Kind == "loot" then
		raidPreview:SetModel(data.Model)
		raidPreview:SetLabel(data.Name .. " · " .. (data.ContainerType or "loot"))
		local rows = {}
		local table_ = GameData and GameData.lootTable and data.ContainerType and GameData.lootTable(data.ContainerType) or nil
		if table_ then
			for index = 1, math.min(#table_.Rows, 10) do
				local row = table_.Rows[index]
				local amount = row.Min == row.Max and tostring(row.Min) or (row.Min .. "-" .. row.Max)
				table.insert(rows, {
					Left = row.Item .. " ×" .. amount,
					Right = row.Chance .. "%",
					RightColor = state.lootFilters[row.Item] and ESP_COLORS.ally or nil,
				})
			end
		else
			table.insert(rows, { Left = "no loot table", Right = "-" })
		end
		raidHoverInfo.SetRows(rows)
	else
		raidPreview:SetModel(GameData and GameData.itemModel and GameData.itemModel(data.Name) or nil)
		raidPreview:SetLabel(data.Name .. (data.Amount and (" x" .. data.Amount) or ""))
		raidHoverInfo.SetRows({
			{ Left = "Dropped item", Right = data.Name },
			{ Left = "Amount", Right = tostring(data.Amount or 1) },
			{ Left = "Range", Right = string.format("%.0fm", data.Distance or 0) },
		})
	end
end

refreshRaidLootTab = function()
	if GameData == nil then
		return
	end
	raidBaseCards.SetCards(baseCards())
	local boxList, boxTotal = boxCards()
	raidBoxCards.SetCards(boxList, boxTotal)

	local base = state.targetBase
	if base == nil or base.Parent == nil then
		if base ~= nil and base.Parent == nil then
			state.targetBase = nil
			state.raidBoxModel = nil
		end
		raidTargetLabel.Set("Target: none")
	else
		local info = baseInfo(base)
		raidTargetLabel.Set("★ Target: Base Claim" .. (info.Id and (" #" .. math.floor(info.Id)) or "") .. " · " .. math.floor(info.Distance) .. "m · " .. baseInfoBits(info))
		if state.raidBoxModel == nil then
			showHoverCard({ Data = { Kind = "base", Model = base, Info = info } })
		end
	end

	if state.raidBoxModel ~= nil then
		local found = nil
		for _, info in ipairs(allBoxInfos()) do
			if info.Model == state.raidBoxModel then
				found = info
			end
		end
		if found then
			showHoverCard({ Data = found })
		else
			state.raidBoxModel = nil
		end
	end
	refreshRaidFilterGrid()
end

refreshRaidFilterGrid()
refreshRaidLootTab()

RaidUI.refresh = refreshRaidLootTab
end

buildRaidTab()

-- Data tab --------------------------------------------------------------------
local function buildDataTab()
-- Raid calculator + item / recipe / research / loot database. Everything is
-- read from ReplicatedStorage.ItemData and LootSettings through gamedata.lua;
-- only the structure HP table is mirrored from ReplicatedStorage.Structures.
local dataStatus = dataTab:AddLabel({
	Name = "DataStatus",
	Bold = true,
	Text = "Data: not loaded — press Load data",
})
dataTab:AddLabel({
	Name = "DataSource",
	Muted = true,
	Text = "ItemData · LootSettings (dump run_20261206_011041)",
})

local RAID_MATERIALS = { "Twig", "Wood", "Stone", "Metal", "High Quality Metal" }
local ITEM_CATEGORIES = {
	"All",
	"Gun",
	"Ammo",
	"Tool",
	"Deployable",
	"Clothes",
	"Resource",
	"Component",
	"Attachment",
	"Food",
	"Drink",
	"Backpack",
}

local raidState = { material = "Stone" }
local recipeState = { category = "All", page = 1, selected = nil, totalPages = 1 }
local researchState = { tier = "Tier 1" }
local lootState = { container = nil }

local refreshRaid, refreshRecipes, refreshDetail, refreshResearch
local refreshCraftable, refreshLoot, loadGameData, buildLootUi
local lootList, lootAccordion, monumentList

local function inventoryCounts()
	if GameData == nil then
		return {}
	end
	local gui = LocalPlayer:FindFirstChild("PlayerGui")
	local ok, inventory = pcall(GameData.inventory, gui)
	if ok and type(inventory) == "table" and type(inventory.Counts) == "table" then
		return inventory.Counts
	end
	return {}
end

dataTab:AddButton({
	Name = "Load item / loot data",
	Callback = function()
		loadGameData()
	end,
})

dataTab:AddAccordion({
	Name = "Raid target",
	Options = RAID_MATERIALS,
	Default = "Stone",
	Callback = function(value)
		raidState.material = value
		refreshRaid()
	end,
})

local raidExplosiveList = dataTab:AddList({ Title = "Raid · explosives", MaxRows = 6 })
local raidToolList = dataTab:AddList({ Title = "Raid · tool hits", MaxRows = 8 })
local raidNote = dataTab:AddLabel({ Name = "RaidNote", Text = "Raid: press Load data" })

refreshRaid = function()
	if GameData == nil then
		raidExplosiveList.SetRows({ { Left = "gamedata.lua missing", Right = "-" } })
		raidToolList.SetRows({})
		raidNote.Set("Raid: gamedata.lua missing")
		return
	end
	local ok, raid = pcall(GameData.raid, raidState.material)
	if not ok or raid == nil then
		raidExplosiveList.SetRows({ { Left = "ItemData not loaded", Right = "press Load data" } })
		raidToolList.SetRows({})
		raidNote.Set("Raid: ItemData unavailable")
		return
	end
	local rows = {}
	for _, entry in ipairs(raid.Explosives) do
		local left = entry.Item .. " x" .. entry.Count
		if entry.Sulfur then
			left ..= " — " .. math.ceil(entry.Sulfur) .. " sulfur"
		end
		table.insert(rows, {
			Left = left,
			Right = entry.Damage .. " dmg",
			RightColor = ESP_COLORS.loot,
		})
	end
	if #rows == 0 then
		table.insert(rows, { Left = "no explosive data", Right = "-" })
	end
	raidExplosiveList.SetRows(rows)

	local toolRows = {}
	for _, tool in ipairs(raid.Tools) do
		local hits = {}
		if tool.SoftHits then
			table.insert(hits, "soft " .. tool.SoftHits)
		end
		if tool.HardHits then
			table.insert(hits, "hard " .. tool.HardHits)
		end
		table.insert(toolRows, { Left = tool.Item, Right = table.concat(hits, " · ") })
	end
	if #toolRows == 0 then
		table.insert(toolRows, { Left = "no tool data", Right = "-" })
	end
	raidToolList.SetRows(toolRows)
	raidNote.Set(("Raid: %s %d HP · sulfur via Gunpowder recipe"):format(raid.Material, raid.HP))
end

dataTab:AddAccordion({
	Name = "Item category",
	Options = ITEM_CATEGORIES,
	Default = "All",
	Callback = function(value)
		recipeState.category = value
		recipeState.page = 1
		refreshRecipes()
	end,
})

local recipeList = dataTab:AddList({
	Title = "Items (click a row)",
	MaxRows = 10,
	OnClick = function(row)
		recipeState.selected = row.Data or row.Left
		refreshRecipes()
		refreshDetail()
	end,
})

dataTab:AddSlider({
	Name = "Item page",
	Min = 1,
	Max = 20,
	Step = 1,
	Default = 1,
	Callback = function(value)
		recipeState.page = math.floor(value)
		refreshRecipes()
	end,
})

local recipeDetail = dataTab:AddList({ Title = "Item detail", MaxRows = 16 })
local craftableList = dataTab:AddList({ Title = "Craftable now (carried)", MaxRows = 10 })
dataTab:AddButton({
	Name = "Scan craftable now",
	Callback = function()
		refreshCraftable()
	end,
})

refreshRecipes = function()
	if GameData == nil then
		recipeList.SetRows({ { Left = "gamedata.lua missing", Right = "-" } })
		return
	end
	local items = GameData.items()
	if items == nil then
		recipeList.SetRows({ { Left = "ItemData not loaded", Right = "press Load data" } })
		return
	end
	local filtered = {}
	for _, name in ipairs(GameData.itemNames()) do
		local item = items[name]
		if item and (recipeState.category == "All" or item.Type == recipeState.category) then
			table.insert(filtered, name)
		end
	end
	recipeState.totalPages = math.max(1, math.ceil(#filtered / 10))
	local page = math.clamp(recipeState.page, 1, recipeState.totalPages)
	recipeState.page = page
	local rows = {}
	local first = (page - 1) * 10 + 1
	for index = first, math.min(#filtered, first + 9) do
		local name = filtered[index]
		local item = items[name]
		local right = "WB" .. tostring(item.WorkbenchLevel or "-")
		if item.CraftingTime then
			right ..= " · " .. math.floor(item.CraftingTime) .. "s"
		end
		table.insert(rows, {
			Left = name,
			Right = right,
			Data = name,
			Selected = name == recipeState.selected,
		})
	end
	if #rows == 0 then
		table.insert(rows, { Left = "no items in this filter", Right = "-" })
	end
	recipeList.SetRows(rows)
end

refreshDetail = function()
	if GameData == nil then
		recipeDetail.SetRows({ { Left = "gamedata.lua missing", Right = "-" } })
		return
	end
	local name = recipeState.selected
	if name == nil then
		recipeDetail.SetRows({ { Left = "click an item above", Right = "-" } })
		return
	end
	local recipe = GameData.recipeOf(name)
	if recipe == nil then
		recipeDetail.SetRows({ { Left = "unknown item: " .. tostring(name), Right = "-" } })
		return
	end
	local rows = {
		{
			Left = tostring(recipe.Type or "?") .. " · " .. tostring(recipe.Category or "?"),
			Right = recipe.Workbench and ("WB " .. recipe.Workbench) or "",
		},
	}
	if recipe.Time then
		table.insert(rows, { Left = "Craft time", Right = math.floor(recipe.Time) .. "s" })
	end
	table.insert(rows, { Left = "Yields", Right = "x" .. recipe.CraftAmount })
	if recipe.Research then
		local researched = GameData.researched(LocalPlayer)[name] == true
		table.insert(rows, {
			Left = "Research",
			Right = recipe.Research .. " scrap" .. (researched and " ✓" or ""),
			RightColor = researched and ESP_COLORS.ally or nil,
		})
	end
	local counts = inventoryCounts()
	local result = GameData.canCraft(name, counts)
	if result then
		table.insert(rows, {
			Left = "Craftable now",
			Right = tostring(result.Crafts),
			RightColor = result.Crafts > 0 and ESP_COLORS.ally or ESP_COLORS.danger,
		})
		for _, row in ipairs(recipe.Craft) do
			local have = counts[row.Item] or 0
			table.insert(rows, {
				Left = "• " .. row.Item,
				Right = have .. "/" .. row.Amount,
				RightColor = have >= row.Amount and ESP_COLORS.ally or ESP_COLORS.danger,
			})
		end
		for _, row in ipairs(recipe.Recycle) do
			table.insert(rows, { Left = "↺ " .. row.Item, Right = "x" .. row.Amount })
		end
		local item = recipe.Item
		if item.Damage then
			table.insert(rows, { Left = "Damage", Right = tostring(item.Damage) })
		end
		if item.ExplosionDamage then
			table.insert(rows, { Left = "Explosion", Right = tostring(item.ExplosionDamage) .. " struct" })
		end
		if item.MaxAmmo then
			table.insert(rows, { Left = "Magazine", Right = tostring(item.MaxAmmo) })
		end
		if type(item.StructureDamage) == "table" then
			for _, material in ipairs({ "Twig", "Wood", "Stone", "Metal", "High Quality Metal" }) do
				local damage = item.StructureDamage[material]
				if damage then
					table.insert(rows, {
						Left = "dmg " .. shortMaterial(material),
						Right = tostring(damage.Softside or 0) .. "/" .. tostring(damage.Hardside or 0),
					})
				end
			end
		end
	else
		table.insert(rows, { Left = "Not craftable", Right = "-" })
	end
	recipeDetail.SetRows(rows)
end

refreshCraftable = function()
	if GameData == nil then
		craftableList.SetRows({ { Left = "gamedata.lua missing", Right = "-" } })
		return
	end
	local items = GameData.items()
	if items == nil then
		craftableList.SetRows({ { Left = "ItemData not loaded", Right = "press Load data" } })
		return
	end
	local counts = inventoryCounts()
	local rows = {}
	for name in pairs(items) do
		local result = GameData.canCraft(name, counts)
		if result and result.Crafts > 0 then
			table.insert(rows, {
				Left = name .. " x" .. result.Produced,
				Right = result.Crafts .. " craft",
				RightColor = ESP_COLORS.ally,
			})
		end
	end
	table.sort(rows, function(a, b)
		return a.Left < b.Left
	end)
	if #rows == 0 then
		table.insert(rows, { Left = "nothing craftable now", Right = "-" })
	end
	craftableList.SetRows(rows)
end

dataTab:AddAccordion({
	Name = "Research tier",
	Options = { "Tier 1", "Tier 2" },
	Default = "Tier 1",
	Callback = function(value)
		researchState.tier = value
		refreshResearch()
	end,
})
local researchList = dataTab:AddList({ Title = "Research (unresearched first)", MaxRows = 16 })

refreshResearch = function()
	if GameData == nil then
		researchList.SetRows({ { Left = "gamedata.lua missing", Right = "-" } })
		return
	end
	local tech = GameData.techTree()
	local tier = researchState.tier == "Tier 2" and tech.Tier2 or tech.Tier1
	if tier == nil or #tier == 0 then
		researchList.SetRows({ { Left = "ItemData not loaded", Right = "press Load data" } })
		return
	end
	local researched = GameData.researched(LocalPlayer)
	local rows = {}
	for _, group in ipairs(tier) do
		local items = {}
		for _, item in ipairs(group.Items) do
			table.insert(items, item)
		end
		table.sort(items, function(a, b)
			local aDone = researched[a.Name] and 1 or 0
			local bDone = researched[b.Name] and 1 or 0
			if aDone ~= bDone then
				return aDone < bDone
			end
			return a.Name < b.Name
		end)
		for _, item in ipairs(items) do
			local done = researched[item.Name] == true
			table.insert(rows, {
				Left = (done and "✓ " or "• ") .. item.Name,
				Right = item.Research and (item.Research .. " scrap") or "-",
				LeftColor = done and ESP_COLORS.ally or nil,
			})
		end
	end
	researchList.SetRows(rows)
end

buildLootUi = function()
	if lootList ~= nil or GameData == nil then
		return
	end
	local containers = GameData.lootContainers()
	if #containers == 0 then
		return
	end
	lootState.container = containers[1]
	lootAccordion = dataTab:AddAccordion({
		Name = "Loot container",
		Options = containers,
		Default = containers[1],
		Callback = function(value)
			lootState.container = value
			refreshLoot()
		end,
	})
	lootList = dataTab:AddList({ Title = "Loot table", MaxRows = 14 })
	monumentList = dataTab:AddList({ Title = "Monuments (nearest)", MaxRows = 12 })
	refreshLoot()
end

refreshLoot = function()
	if lootList == nil then
		return
	end
	if GameData == nil then
		lootList.SetRows({ { Left = "gamedata.lua missing", Right = "-" } })
		return
	end
	local loot = GameData.lootTable(lootState.container)
	if loot == nil then
		lootList.SetRows({ { Left = "loot data unavailable", Right = "-" } })
	else
		local rows = {}
		for _, row in ipairs(loot.Rows) do
			local amount = row.Min == row.Max and tostring(row.Min) or (row.Min .. "-" .. row.Max)
			table.insert(rows, {
				Left = row.Item .. " ×" .. amount,
				Right = row.Chance .. "%",
				RightColor = row.Chance >= 25 and ESP_COLORS.ally or nil,
			})
		end
		if #rows == 0 then
			table.insert(rows, { Left = "no loot rows", Right = "-" })
		end
		lootList.SetRows(rows)
	end
	if monumentList == nil then
		return
	end
	local rows = {}
	for _, monument in ipairs(GameData.monuments(localPosition())) do
		local info = monument.Info
		local bits = {}
		if info then
			if info.Crates then
				table.insert(bits, info.Crates .. "c")
			end
			if info.MilitaryCrates then
				table.insert(bits, info.MilitaryCrates .. "mil")
			end
			if info.GreenKeycard then
				table.insert(bits, "green")
			end
			if info.BlueKeycard then
				table.insert(bits, "blue")
			end
			if info.RedKeycard then
				table.insert(bits, "red")
			end
		end
		local left = monument.Name
		if #bits > 0 then
			left ..= " (" .. table.concat(bits, " ") .. ")"
		end
		table.insert(rows, {
			Left = left,
			Right = monument.Distance and (math.floor(monument.Distance) .. "m") or "-",
		})
	end
	if #rows == 0 then
		table.insert(rows, { Left = "no monuments", Right = "-" })
	end
	monumentList.SetRows(rows)
end

loadGameData = function()
	if GameData == nil then
		dataStatus.Set("Data: gamedata.lua missing — reload bootstrap")
		return
	end
	local ok, status = pcall(GameData.statusText)
	dataStatus.Set("Data: " .. tostring(ok and status or "load failed"))
	pcall(refreshRaid)
	pcall(refreshRecipes)
	pcall(refreshDetail)
	pcall(refreshResearch)
	pcall(buildLootUi)
	pcall(refreshLoot)
end

end

buildDataTab()
-- Utility --------------------------------------------------------------------
utility:AddToggle({
	Name = "Performance pack (fog / particles)",
	Callback = function(value)
		state.perf = value
		setPerformance(value)
	end,
})

utility:AddToggle({
	Name = "FPS / Ping / Clock overlay",
	Callback = function(value)
		state.overlay = value
		overlayFrame.Visible = value
	end,
})

utility:AddLabel({
	Name = "ItemDataNote",
	Muted = true,
	Text = "Item / recipe / loot data is in the Data tab",
})

-- dump feed (decayfeed contract v1) -------------------------------------------
-- remotespy / solara-dumper publish here when a dump finishes; this card shows
-- what arrived, when it arrived and how big it was, and a notice pops when
-- something new shows up. Full contract: datafeed.lua header.
local feed = (genv and genv().DecayFeed) or nil
local feedHandle = nil

-- notifications go through the window toast stack (Linear system), not a
-- one-off frame with its own palette
local function showFeedNotice(text)
	print("[decayfeed] " .. text)
	if window and type(window.Notify) == "function" then
		pcall(function()
			window:Notify({ Title = "decayfeed", Text = tostring(text), Color = Color3.fromHex(THEME.AccentGreen) })
		end)
	end
end

local feedStatusLabel = utility:AddLabel({
	Name = "FeedStatus",
	Bold = true,
	Text = "Dump feed: ...",
})
local feedList = utility:AddList({ Title = "Dump feed (newest first)", MaxRows = 8 })
local feedDataLabel = utility:AddLabel({
	Name = "DataStatus",
	Text = "Data: ...",
})

local function refreshFeed()
	if feed == nil then
		return
	end
	pcall(function()
		feedStatusLabel.Set("Dump feed: " .. tostring(feed.statusText()))
		feedList.SetRows(feed.rows(8))
		if type(feed.dataStatusText) == "function" then
			feedDataLabel.Set("Data: " .. tostring(feed.dataStatusText()))
		end
	end)
end

if feed == nil then
	feedStatusLabel.Set("Dump feed: no datafeed.lua (getgenv().DecayFeed missing)")
else
	refreshFeed()
	local unseen = {}
	if type(feed.unseen) == "function" then
		local okUnseen, result = pcall(feed.unseen)
		if okUnseen and type(result) == "table" then
			unseen = result
		end
	end
	if #unseen > 0 then
		local newest = unseen[1]
		showFeedNotice(string.format("มี dump ใหม่ %d รายการ · %s: %s", #unseen, newest.source, newest.summary))
	end
	if type(feed.locate) == "function" and feed.locate() == nil then
		showFeedNotice("ยังไม่มีข้อมูลดัมป์ — วางโฟลเดอร์ decay-dump ไว้ใน workspace ของ executor หรือตั้ง getgenv().DECAY_DATA_ROOT")
	end
	if type(feed.onChanged) == "function" then
		feedHandle = feed.onChanged(function(entry)
			refreshFeed()
			if entry then
				showFeedNotice(string.format("ข้อมูลใหม่จาก %s · %s", entry.source, entry.summary))
			end
		end)
	end
end

utility:AddButton({
	Name = "Refresh dump feed",
	Callback = function()
		if feed and type(feed.rescan) == "function" then
			pcall(feed.rescan)
		end
		refreshFeed()
	end,
})

utility:AddButton({
	Name = "Locate dump data",
	Callback = function()
		if feed and type(feed.locate) == "function" then
			pcall(feed.locate, true)
		end
		refreshFeed()
		if feed and type(feed.dataStatusText) == "function" then
			showFeedNotice("ข้อมูล: " .. tostring(feed.dataStatusText()))
		end
	end,
})

utility:AddButton({
	Name = "Mark dump feed seen",
	Callback = function()
		if feed and type(feed.markSeen) == "function" then
			pcall(feed.markSeen)
		end
		refreshFeed()
	end,
})

utility:AddButton({
	Name = "Unload client",
	Callback = function()
		if genv and genv().DecayClient then
			genv().DecayClient.Unload()
		end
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
	pcall(function()
		clearWorldEsp(nil)
	end)
	pcall(clearAllHeldModels)
	pcall(clearAllLosRays)
	pcall(clearRaidEsp)
	pcall(clearBaseEsp)
	pcall(clearTargetBeam)
	pcall(steadyAimOff)
	if state.perf then
		pcall(setPerformance, false)
	end

	if state.fullbright then
		pcall(setFullbright, false)
	end

	if feedHandle and type(feedHandle.disconnect) == "function" then
		pcall(function()
			feedHandle:disconnect()
		end)
		feedHandle = nil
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
	genv().DecayClient = { Unload = Unload, Feed = feed }
end

-- runtime loops --------------------------------------------------------------
-- CharacterAdded / PlayerAdded are only hints now; reconcilePlayerEsp +
-- reconcileHeldModels run on a timer and fix joins, respawns and streaming.
track(Players.PlayerAdded:Connect(function(player)
	track(player.CharacterAdded:Connect(function()
		task.delay(0.6, reconcilePlayerEsp)
		task.delay(0.6, reconcileHeldModels)
	end))
	if state.playerESP or state.highlight then
		task.defer(buildPlayerEsp, player)
	end
	task.delay(0.6, reconcilePlayerEsp)
	task.delay(0.6, reconcileHeldModels)
end))

track(Players.PlayerRemoving:Connect(function(player)
	removePlayerEsp(player)
	clearHeldModel(player)
	clearLosRay(player)
	for instance, entry in pairs(objectBills) do
		if entry.gui and entry.gui.Parent == nil then
			objectBills[instance] = nil
		end
	end
end))

for _, player in ipairs(Players:GetPlayers()) do
	if player ~= LocalPlayer then
		track(player.CharacterAdded:Connect(function()
			task.delay(0.6, reconcilePlayerEsp)
			task.delay(0.6, reconcileHeldModels)
		end))
	end
end

local textAccumulator = 0
local objectAccumulator = 0
local refreshAccumulator = 0
local hudAccumulator = 0
local worldAccumulator = 0
local overlayAccumulator = 0
local feedAccumulator = 0
local espAccumulator = 0
local heldAccumulator = 0
local losAccumulator = 0
local fpsSmooth = 60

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
					if isWounded(player) then
						table.insert(parts, ('<font color="%s">DOWN</font>'):format("#818CF8"))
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
							local hpColor = hp > 60 and THEME.AccentGreen or (hp > 30 and "#818CF8" or THEME.AccentRed)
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

	-- player ESP reconcile ~1.5 Hz (join / respawn / stream-in recovery)
	espAccumulator = espAccumulator + dt
	if espAccumulator >= 1.5 then
		espAccumulator = 0
		reconcilePlayerEsp()
	end

	-- held item models ~0.5 Hz (tool swap / respawn / stream-in recovery)
	heldAccumulator = heldAccumulator + dt
	if heldAccumulator >= 2 then
		heldAccumulator = 0
		reconcileHeldModels()
	end

	-- line of sight rays ~5 Hz
	losAccumulator = losAccumulator + dt
	if losAccumulator >= 0.2 then
		losAccumulator = 0
		updateLosRays()
		updateTargetBeam()
	end

	-- intel HUDs ~2 Hz
	hudAccumulator = hudAccumulator + dt
	if hudAccumulator >= 0.5 then
		hudAccumulator = 0
		if state.radar then
			radar.SetMarkers(radarMarkers(state.radarRange))
		end
		if state.teamHUD then
			teamList.SetRows(teamRows())
		end
		if state.survivalHUD then
			survivalList.SetRows(survivalRows())
		end
		if state.trackers then
			trackerList.SetRows(trackerRows())
		end
	end

	-- world ESP rebuild ~ every 3s (capped to nearest targets)
	worldAccumulator = worldAccumulator + dt
	if worldAccumulator >= 3 then
		worldAccumulator = 0
		local deployables = deployablesRoot()
		local structures = structuresRoot()

		if state.structureESP and (deployables or structures) then
			local structureRoots = {}
			if deployables then
				table.insert(structureRoots, deployables)
			end
			if structures then
				table.insert(structureRoots, structures)
			end
			buildWorldEsp(
				"structure",
				STRUCTURE_NAMES,
				structureRoots,
				ESP_COLORS.loot,
				70,
				structureLabel,
				280
			)
			structureList.SetRows(structureRows())
		end

		if state.resourceESP then
			local resourceNames = state.resourceFilter ~= "All" and { state.resourceFilter } or RESOURCE_NAMES
			buildWorldEsp("resource", resourceNames, resourceRoots(), ESP_COLORS.sleeper, 60, function(instance)
				local stage = readNumber(instance, "Stage")
				local health = readNumber(instance, "Health")
				local amount = readNumber(instance, "Amount")
				local parts = { instance.Name }
				if stage then
					table.insert(parts, "S" .. math.floor(stage))
				end
				if health then
					table.insert(parts, math.floor(health) .. "hp")
				end
				if amount then
					table.insert(parts, "x" .. math.floor(amount))
				end
				return table.concat(parts, " ")
			end)
		end

		if state.npcESP then
			buildWorldEsp(
				"npc",
				NPC_NAMES,
				npcRoots(),
				ESP_COLORS.danger,
				40,
				function(instance)
					local humanoid = instance:FindFirstChildOfClass("Humanoid")
					local health = humanoid and humanoid.Health or readNumber(instance, "Health")
					local parts = { instance.Name }
					if health then
						table.insert(parts, math.floor(health) .. "hp")
					end
					local harvest = readAttribute(instance, "HarvestLeft")
					if readAttribute(instance, "Corpse") == true and type(harvest) == "number" then
						table.insert(parts, "corpse " .. math.floor(harvest))
					end
					return table.concat(parts, " ")
				end
			)
		end

		if state.vehicleESP then
			buildWorldEsp("vehicle", { "Boat" }, { workspace }, ESP_COLORS.ally, 10, nil)
		end

		if state.raidESP then
			buildRaidEsp()
		else
			clearRaidEsp()
		end

		if state.baseESP then
			buildBaseEsp()
		else
			clearBaseEsp()
		end

		local activeName = window and window.ActiveTab and window.ActiveTab.Name or nil
		if activeName == "Items" then
			refreshItemsTab()
		elseif activeName == "Inventory" then
			refreshInventoryTab()
		elseif activeName == "Resources" then
			resourceList.SetRows(resourceSummaryRows())
			resourceNodeList.SetRows(resourceNodeRows())
		elseif activeName == "Loot" then
			lootContainerList.SetRows(lootContainerRows())
			lootDropList.SetRows(lootDropRows())
		elseif activeName == "Raid" then
			if RaidUI.refresh then
				RaidUI.refresh()
			end
		end
	end

	-- dump feed 5 s: pick up records written by other scripts or earlier sessions
	-- (in-session publishers arrive instantly through feed.onChanged instead)
	feedAccumulator = feedAccumulator + dt
	if feedAccumulator >= 5 then
		feedAccumulator = 0
		if feed and type(feed.rescan) == "function" then
			pcall(feed.rescan)
		end
	end

	-- overlay 1 Hz
	overlayAccumulator = overlayAccumulator + dt
	fpsSmooth = fpsSmooth + ((1 / math.max(dt, 0.001)) - fpsSmooth) * 0.1
	if overlayAccumulator >= 1 then
		overlayAccumulator = 0
		if state.overlay then
			local ping = "?"
			local ok, stats = pcall(function()
				return game:GetService("Stats")
			end)
			if ok and stats then
				local network = stats:FindFirstChild("Network")
				local serverStats = network and network:FindFirstChild("ServerStatsItem")
				local pingItem = serverStats and serverStats:FindFirstChild("Data Ping")
				if pingItem then
					ping = tostring(math.floor(pingItem:GetValue()))
				end
			end
			overlayLabel.Text = string.format(
				"FPS %d   PING %s ms\n%d players   %s",
				math.floor(fpsSmooth + 0.5),
				ping,
				#Players:GetPlayers(),
				os.date("%H:%M:%S")
			)
		end
	end
end))

return {
	Window = window,
	Unload = Unload,
}
