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
	npcESP = false,
	vehicleESP = false,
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
local function nearestNamed(names, roots, limit)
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
			table.insert(scored, {
				Instance = instance,
				Anchor = anchor,
				Distance = origin and (anchor.Position - origin).Magnitude or 0,
			})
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

local function buildWorldEsp(category, names, roots, color, limit, labeler)
	clearWorldEsp(category)
	local targets = nearestNamed(names, roots, limit)
	for _, entry in ipairs(targets) do
		local bill = Instance.new("BillboardGui")
		bill.Name = "decay_" .. category
		bill.AlwaysOnTop = true
		bill.Size = UDim2.fromOffset(170, 16)
		bill.StudsOffset = Vector3.new(0, 1.7, 0)
		bill.MaxDistance = 1200
		bill.LightInfluence = 0
		bill.Adornee = entry.Anchor
		bill.ResetOnSpawn = false

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.BuilderSansMedium
		label.TextSize = 11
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
	local rows = {}
	local myRoot = localPosition()
	for _, player in ipairs(Players:GetPlayers()) do
		local alive, character = isAlive(player)
		local same = sameTeam(player)
		local distance = nil
		if myRoot and character then
			local root = character:FindFirstChild("HumanoidRootPart")
			if root then
				distance = math.floor((root.Position - myRoot).Magnitude)
			end
		end
		local leader = readBool(player, "Leader")
		local name = (leader and "* " or "") .. player.Name .. ((player == LocalPlayer) and " (you)" or "")
		local right = (alive and "alive" or "down") .. (distance and (" | " .. distance .. "m") or "")
		table.insert(rows, {
			Left = name,
			Right = right,
			LeftColor = same and ESP_COLORS.ally or Color3.fromHex(THEME.TextPrimary),
		})
	end
	table.sort(rows, function(a, b)
		return a.Left < b.Left
	end)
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
	local locked = readBool(best, "IsLocked")
	table.insert(rows, {
		Left = "Locked",
		Right = locked and "yes" or "no",
		RightColor = locked and ESP_COLORS.ally or ESP_COLORS.danger,
	})
	local hasLock = readBool(best, "HasLock")
	if hasLock ~= nil then
		table.insert(rows, { Left = "Has lock", Right = hasLock and "yes" or "no" })
	end

	local authorized = best:FindFirstChild("AuthorizedPlayers")
	if authorized then
		table.insert(rows, { Left = "Authorized", Right = tostring(#authorized:GetChildren()) })
	end

	local structures = best:FindFirstChild("Structures")
	if structures then
		local total = 0
		for _, value in ipairs(structures:GetChildren()) do
			if value:IsA("ValueBase") and type(value.Value) == "number" then
				total = total + value.Value
			end
		end
		table.insert(rows, { Left = "Structures", Right = tostring(total) })
	end

	local decaying = best:FindFirstChild("Decaying")
	if decaying then
		local parts = {}
		for _, value in ipairs(decaying:GetChildren()) do
			if value:IsA("ValueBase") and value.Value == true then
				table.insert(parts, value.Name)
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

-- item / blueprint data -------------------------------------------------------
local function itemValueRows()
	local rows = {}
	local replicated = game:GetService("ReplicatedStorage")
	local module = replicated:FindFirstChild("ItemData")
	if module == nil then
		return { { Left = "ItemData module missing", Right = "-" } }
	end
	local ok, data = pcall(require, module)
	if not ok or type(data) ~= "table" then
		return { { Left = "ItemData failed to load", Right = "-" } }
	end

	local fields = { "Value", "Price", "SellPrice", "Sell", "Worth", "BuyPrice" }
	local entries = {}
	for key, entry in pairs(data) do
		if type(entry) == "table" then
			local value = nil
			for _, field in ipairs(fields) do
				if type(entry[field]) == "number" then
					value = entry[field]
					break
				end
			end
			if value then
				local name = type(entry.Name) == "string" and entry.Name or tostring(key)
				table.insert(entries, { Name = name, Value = value })
			end
		end
	end
	table.sort(entries, function(a, b)
		return a.Value > b.Value
	end)
	for index = 1, math.min(#entries, 15) do
		table.insert(rows, { Left = entries[index].Name, Right = tostring(entries[index].Value) })
	end
	if #rows == 0 then
		table.insert(rows, { Left = "no numeric value fields found", Right = "-" })
	end
	return rows
end

local function blueprintRows()
	local rows = {}
	local folder = LocalPlayer:FindFirstChild("Blueprints")
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			if child:IsA("StringValue") then
				local text = child.Value ~= "" and child.Value or child.Name
				table.insert(rows, { Left = text, Right = "" })
			end
		end
	end
	table.sort(rows, function(a, b)
		return a.Left < b.Left
	end)
	if #rows == 0 then
		table.insert(rows, { Left = "no blueprints", Right = "-" })
	end
	return rows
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
overlayFrame.BackgroundColor3 = Color3.fromHex("#121214")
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
overlayLabel.TextColor3 = Color3.fromHex("#F5F5F7")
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

-- Intel ----------------------------------------------------------------------
local intel = window:AddTab({ Name = "Intel", Icon = "Map" })
local world = window:AddTab({ Name = "World", Icon = "Box" })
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

local teamList = intel:AddList({ Title = "Team", MaxRows = 12 })
intel:AddToggle({
	Name = "Team HUD",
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

local baseList = intel:AddList({ Title = "Nearest Base", MaxRows = 8 })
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

local STRUCTURE_NAMES = {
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
	"Wooden Barricade",
	"Wall",
	"Frame",
	"SquareFloor",
	"SquareRoof",
	"TriangleFloor",
	"TriangleRoof",
	"Doorway",
	"Window",
	"HalfWall",
	"Metal Door",
	"Armored Door",
	"Wooden Door",
	"Garage Door",
	"High External Stone Wall",
	"High External Stone Gate",
}

local RESOURCE_NAMES = { "Metal Ore", "Stone", "Sulfur Ore", "Tree", "Wood", "Cloth", "Mushrooms" }
local NPC_NAMES = { "Bear", "Scientist", "NPC", "Bandit" }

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
	Name = "Resource ESP (ore / trees)",
	Callback = function(value)
		state.resourceESP = value
		if not value then
			clearWorldEsp("resource")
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

local itemList = utility:AddList({ Title = "Item values", MaxRows = 10 })
utility:AddButton({
	Name = "Scan item values",
	Callback = function()
		itemList.SetRows(itemValueRows())
	end,
})

local blueprintList = utility:AddList({ Title = "Blueprints", MaxRows = 10 })
utility:AddButton({
	Name = "List blueprints",
	Callback = function()
		blueprintList.SetRows(blueprintRows())
	end,
})

-- dump feed (decayfeed contract v1) -------------------------------------------
-- remotespy / solara-dumper publish here when a dump finishes; this card shows
-- what arrived, when it arrived and how big it was, and a notice pops when
-- something new shows up. Full contract: datafeed.lua header.
local feed = (genv and genv().DecayFeed) or nil
local feedHandle = nil
local feedNoticeFrame = nil
local feedNoticeLabel = nil
local feedNoticeToken = 0

local function hideFeedNotice(token)
	if feedNoticeFrame == nil or token ~= feedNoticeToken then
		return
	end
	feedNoticeFrame.Visible = false
end

local function showFeedNotice(text)
	if feedNoticeFrame == nil then
		local frame = Instance.new("Frame")
		frame.Name = "decayFeedNotice"
		frame.AnchorPoint = Vector2.new(0.5, 0)
		frame.Position = UDim2.new(0.5, 0, 0, 12)
		frame.Size = UDim2.fromOffset(380, 34)
		frame.BackgroundColor3 = Color3.fromRGB(28, 28, 30)
		frame.BackgroundTransparency = 0.12
		frame.BorderSizePixel = 0
		frame.Visible = false
		frame.ZIndex = 40

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = frame

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromHex(THEME.AccentGreen)
		stroke.Thickness = 1
		stroke.Transparency = 0.45
		stroke.Parent = frame

		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(10, 0)
		label.Size = UDim2.new(1, -20, 1, 0)
		label.Font = Enum.Font.GothamMedium
		label.TextSize = 13
		label.TextColor3 = Color3.fromHex(THEME.TextPrimary)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.Text = ""
		label.Parent = frame

		local ok = pcall(function()
			frame.Parent = gui
		end)
		if not ok then
			frame:Destroy()
			return
		end
		feedNoticeFrame = frame
		feedNoticeLabel = label
	end

	feedNoticeToken += 1
	feedNoticeLabel.Text = text
	feedNoticeFrame.Visible = true
	task.delay(7, hideFeedNotice, feedNoticeToken)
	print("[decayfeed] " .. text)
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
local hudAccumulator = 0
local worldAccumulator = 0
local overlayAccumulator = 0
local feedAccumulator = 0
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

		if state.structureESP and deployables then
			buildWorldEsp(
				"structure",
				STRUCTURE_NAMES,
				{ deployables, structures },
				ESP_COLORS.loot,
				70,
				function(instance)
					local upgrade = nil
					local value = instance:FindFirstChild("Upgrade", true)
					if value and value:IsA("ValueBase") then
						upgrade = tostring(value.Value)
					end
					return upgrade and (instance.Name .. " (" .. upgrade .. ")") or instance.Name
				end
			)
			structureList.SetRows(countNames(STRUCTURE_NAMES, { deployables, structures }))
		end

		if state.resourceESP then
			buildWorldEsp("resource", RESOURCE_NAMES, { workspace:FindFirstChild("OreSpawns"), workspace:FindFirstChild("TreeSpawns") }, ESP_COLORS.sleeper, 60, function(instance)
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
					if humanoid then
						return instance.Name .. " " .. math.floor(humanoid.Health) .. "hp"
					end
					return instance.Name
				end
			)
		end

		if state.vehicleESP then
			buildWorldEsp("vehicle", { "Boat" }, { workspace }, ESP_COLORS.ally, 10, nil)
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
