-- mock Roblox datamodel + a tiny Fusion 0.3 stand-in for the UI smoke test.
-- It is intentionally permissive: every Instance gets signals on demand and
-- properties are stored in a bag, which is enough to run ui_lib.lua + main.lua.

-- signals ---------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal
local function newSignal()
	return setmetatable({ handlers = {} }, Signal)
end
function Signal:Connect(fn)
	table.insert(self.handlers, fn)
	return {
		Disconnect = function() end,
		disconnect = function() end,
	}
end
function Signal:Once(fn)
	return self:Connect(fn)
end
function Signal:Fire(...)
	for _, fn in ipairs(self.handlers) do
		fn(...)
	end
end

-- enums -----------------------------------------------------------------------
local enumCache = {}
local function enumItem(key)
	local item = enumCache[key]
	if item == nil then
		item = { Name = key:match("([^%.]+)$") or key, EnumType = key }
		enumCache[key] = item
	end
	return item
end
Enum = setmetatable({}, {
	__index = function(_, enumType)
		return setmetatable({}, {
			__index = function(_, name)
				return enumItem(enumType .. "." .. name)
			end,
		})
	end,
})

-- datatypes --------------------------------------------------------------------
UDim = {}
function UDim.new(scale, offset)
	return setmetatable({ Scale = scale or 0, Offset = offset or 0 }, UDim)
end

UDim2 = {}
local udim2Meta = {
	__add = function(a, b)
		return UDim2.new(
			a.X.Scale + b.X.Scale,
			a.X.Offset + b.X.Offset,
			a.Y.Scale + b.Y.Scale,
			a.Y.Offset + b.Y.Offset
		)
	end,
}
local function makeUDim2(xs, xo, ys, yo)
	return setmetatable({ X = UDim.new(xs, xo), Y = UDim.new(ys, yo) }, udim2Meta)
end
function UDim2.new(xs, xo, ys, yo)
	return makeUDim2(xs or 0, xo or 0, ys or 0, yo or 0)
end
function UDim2.fromOffset(x, y)
	return makeUDim2(0, x or 0, 0, y or 0)
end
function UDim2.fromScale(x, y)
	return makeUDim2(x or 0, 0, y or 0, 0)
end

Vector2 = {}
local v2meta = {
	__add = function(a, b)
		return Vector2.new(a.X + b.X, a.Y + b.Y)
	end,
	__sub = function(a, b)
		return Vector2.new(a.X - b.X, a.Y - b.Y)
	end,
	__index = function(self, key)
		if key == "Magnitude" then
			return math.sqrt(self.X * self.X + self.Y * self.Y)
		end
		return nil
	end,
}
function Vector2.new(x, y)
	return setmetatable({ X = x or 0, Y = y or 0 }, v2meta)
end

Vector3 = {}
local v3meta = {}
local function makeV3(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, v3meta)
end
function Vector3.new(x, y, z)
	return makeV3(x or 0, y or 0, z or 0)
end
function v3meta:__add(other)
	return makeV3(self.X + other.X, self.Y + other.Y, self.Z + other.Z)
end
function v3meta:__sub(other)
	return makeV3(self.X - other.X, self.Y - other.Y, self.Z - other.Z)
end
function v3meta:__mul(value)
	if type(value) == "number" then
		return makeV3(self.X * value, self.Y * value, self.Z * value)
	end
	return makeV3(self.X * value.X, self.Y * value.Y, self.Z * value.Z)
end
function v3meta:__div(value)
	return makeV3(self.X / value, self.Y / value, self.Z / value)
end
function v3meta:__index(key)
	if key == "Magnitude" then
		return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
	elseif key == "Unit" then
		local magnitude = math.max(self.Magnitude, 1e-9)
		return makeV3(self.X / magnitude, self.Y / magnitude, self.Z / magnitude)
	elseif key == "Dot" then
		return function(a, b)
			return a.X * b.X + a.Y * b.Y + a.Z * b.Z
		end
	elseif key == "Cross" then
		return function(a, b)
			return makeV3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
		end
	elseif key == "Lerp" then
		return function(a, b, alpha)
			return makeV3(
				a.X + (b.X - a.X) * alpha,
				a.Y + (b.Y - a.Y) * alpha,
				a.Z + (b.Z - a.Z) * alpha
			)
		end
	end
	return nil
end

Color3 = {}
function Color3.new(r, g, b)
	return { R = r or 0, G = g or 0, B = b or 0 }
end
function Color3.fromRGB(r, g, b)
	return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end
function Color3.fromHex(hex)
	local cleaned = tostring(hex):gsub("#", "")
	local value = tonumber(cleaned, 16) or 0
	return Color3.new(
		(bit32.extract(value, 16, 8)) / 255,
		(bit32.extract(value, 8, 8)) / 255,
		(bit32.extract(value, 0, 8)) / 255
	)
end

CFrame = {}
function CFrame.lookAt(position, lookAt) return CFrame.new(position, lookAt) end
function CFrame.new(position, lookAt)
	local look = Vector3.new(0, 0, -1)
	if lookAt ~= nil then
		look = (lookAt - position).Unit
	end
	local right = look:Cross(Vector3.new(0, 1, 0)).Unit
	if right.Magnitude < 0.001 then
		right = Vector3.new(1, 0, 0)
	end
	local up = right:Cross(look).Unit
	local cframe = {
		Position = position,
		LookVector = look,
		RightVector = right,
		UpVector = up,
	}
	function cframe:Lerp(other, alpha)
		return CFrame.new(self.Position:Lerp(other.Position, alpha), other.Position)
	end
	return cframe
end

RaycastParams = { new = function()
	return {}
end }

TweenInfo = {
	new = function(time, style, direction)
		return { Time = time, EasingStyle = style, EasingDirection = direction }
	end,
}

NumberSequenceKeypoint = {
	new = function(time, value)
		return { Time = time, Value = value }
	end,
}

NumberSequence = {
	new = function(points)
		return { Keypoints = points }
	end,
}

-- instances --------------------------------------------------------------------
local ClassParents = {
	TextLabel = "GuiObject",
	TextButton = "GuiObject",
	ImageLabel = "GuiObject",
	ImageButton = "GuiObject",
	Frame = "GuiObject",
	ScrollingFrame = "GuiObject",
	ScreenGui = "LayerCollector",
	BillboardGui = "LayerCollector",
	UICorner = "UIComponent",
	UIStroke = "UIComponent",
	UIListLayout = "UIComponent",
	UIPadding = "UIComponent",
	UIScale = "UIComponent",
	UITextSizeConstraint = "UIComponent",
	UIAspectRatioConstraint = "UIComponent",
	UIGridLayout = "UIComponent",
	UIGradient = "UIComponent",
	TextBox = "GuiObject",
	CanvasGroup = "GuiObject",
	ViewportFrame = "GuiObject",
	WorldModel = "Instance",
	Tool = "Model",
	Model = "PVInstance",
	Part = "BasePart",
	MeshPart = "BasePart",
	UnionOperation = "BasePart",
	StringValue = "ValueBase",
	NumberValue = "ValueBase",
	IntValue = "ValueBase",
	BoolValue = "ValueBase",
	Vector3Value = "ValueBase",
	ObjectValue = "ValueBase",
	Folder = "Instance",
	Camera = "Instance",
	Humanoid = "Instance",
	ModuleScript = "Instance",
	Highlight = "Instance",
	ParticleEmitter = "Instance",
	Smoke = "Instance",
	Fire = "Instance",
	Trail = "Instance",
	Sound = "Instance",
}

local instanceMethods = {}
local instanceMeta = {}

local function classMatches(className, target)
	local current = className
	local guard = 0
	while current and guard < 20 do
		if current == target then
			return true
		end
		current = ClassParents[current]
		guard += 1
	end
	return false
end

function instanceMethods:GetChildren()
	local out = {}
	for index, child in ipairs(self._children) do
		out[index] = child
	end
	return out
end

function instanceMethods:Add(child)
	child.Parent = self
	return child
end

function instanceMethods:Remove(child)
	for index, other in ipairs(self._children) do
		if other == child then
			table.remove(self._children, index)
			return true
		end
	end
	return false
end

function instanceMethods:FindFirstChild(name, recursive)
	for _, child in ipairs(self._children) do
		if child.Name == name then
			return child
		end
	end
	if recursive then
		for _, child in ipairs(self._children) do
			local found = child:FindFirstChild(name, true)
			if found then
				return found
			end
		end
	end
	return nil
end

function instanceMethods:FindFirstChildOfClass(className)
	for _, child in ipairs(self._children) do
		if child.ClassName == className then
			return child
		end
	end
	return nil
end

function instanceMethods:FindFirstChildWhichIsA(className, recursive)
	for _, child in ipairs(self._children) do
		if child:IsA(className) then
			return child
		end
	end
	if recursive then
		for _, child in ipairs(self._children) do
			local found = child:FindFirstChildWhichIsA(className, true)
			if found then
				return found
			end
		end
	end
	return nil
end

function instanceMethods:GetDescendants()
	local out = {}
	local function walk(node)
		for _, child in ipairs(node._children) do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end

function instanceMethods:IsA(className)
	return classMatches(self.ClassName, className)
end

function instanceMethods:Destroy()
	self._destroyed = true
	self.Parent = nil
end

function instanceMethods:GetAttribute(name)
	return self._attrs[name]
end

function instanceMethods:SetAttribute(name, value)
	self._attrs[name] = value
end

function instanceMethods:GetPropertyChangedSignal(name)
	return self:__signal("Changed:" .. tostring(name))
end

function instanceMethods:WaitForChild(name)
	local child = self:FindFirstChild(name)
	if child then
		return child
	end
	local created = Instance.new("Folder")
	created.Name = name
	created.Parent = self
	return created
end

function instanceMethods:GetPivot()
	return CFrame.new(self._pivotPosition or Vector3.new(0, 0, 0))
end

function instanceMethods:Clone()
	local copy = Instance.new(self.ClassName)
	copy.Name = self.Name
	for key, value in pairs(self._props) do
		if key ~= "Parent" then
			copy._props[key] = value
		end
	end
	for key, value in pairs(self._attrs) do
		copy._attrs[key] = value
	end
	for _, child in ipairs(self._children) do
		local childCopy = child:Clone()
		childCopy.Parent = copy
	end
	return copy
end

function instanceMethods:__signal(name)
	local signal = self._signals[name]
	if signal == nil then
		signal = newSignal()
		self._signals[name] = signal
	end
	return signal
end

signalNames = {
	Activated = true,
	InputBegan = true,
	InputEnded = true,
	InputChanged = true,
	MouseEnter = true,
	MouseLeave = true,
	MouseButton1Down = true,
	MouseButton1Up = true,
	ChildAdded = true,
	ChildRemoved = true,
	Changed = true,
	AncestryChanged = true,
	DescendantAdded = true,
	Touched = true,
	Destroying = true,
	CharacterAdded = true,
	CharacterRemoving = true,
	Died = true,
	HealthChanged = true,
}

instanceMeta.__index = function(self, key)
	if instanceMethods[key] then
		return instanceMethods[key]
	end
	if signalNames[key] then
		return self:__signal(key)
	end
	return self._props[key]
end

instanceMeta.__newindex = function(self, key, value)
	if key == "Parent" then
		local old = self._props.Parent
		if old ~= nil and old ~= value then
			local children = rawget(old, "_children")
			for index, child in ipairs(children) do
				if child == self then
					table.remove(children, index)
					break
				end
			end
		end
		self._props.Parent = value
		if value ~= nil then
			table.insert(rawget(value, "_children"), self)
		end
		return
	end
	local old = self._props[key]
	self._props[key] = value
	if old ~= value then
		local signals = rawget(self, "_signals")
		local signal = signals and signals["Changed:" .. tostring(key)]
		if signal then
			signal:Fire(value)
		end
	end
end

Instance = {}
local function makeValue(className, name, value)
	local inst = Instance.new(className)
	inst.Name = name
	inst.Value = value
	return inst
end

function Instance.new(className)
	return setmetatable({
		ClassName = className,
		Name = className,
		_props = {
			Visible = true,
			Text = "",
			AbsolutePosition = Vector2.new(0, 0),
			AbsoluteSize = Vector2.new(100, 10),
		},
		_children = {},
		_signals = {},
		_attrs = {},
	}, instanceMeta)
end

-- tiny Fusion stand-in ---------------------------------------------------------
MOCK_FUSION = { version = { major = 0, minor = 3 } }

local function isState(value)
	return type(value) == "table" and value.__state == true
end
local function isComputed(value)
	return type(value) == "table" and value.__computed == true
end

local function peekValue(value)
	if isState(value) then
		return value.value
	end
	if isComputed(value) then
		return value.computed(function(inner)
			return peekValue(inner)
		end)
	end
	return value
end

MOCK_FUSION.peek = peekValue

local Scope = {}
Scope.__index = Scope

function Scope:Value(initial)
	local state = { __state = true, value = initial }
	function state:set(value)
		self.value = value
	end
	function state:get()
		return self.value
	end
	return state
end

function Scope:Spring(goal)
	return goal
end

function Scope:Tween(goal)
	return goal
end

function Scope:Computed(fn)
	return { __computed = true, computed = fn }
end

function Scope:New(className)
	return function(props)
		local instance = Instance.new(className)
		for key, value in pairs(props or {}) do
			if key == self.Children then
				for _, child in ipairs(value) do
					child.Parent = instance
				end
			elseif type(key) == "table" and key.__onEvent then
				instance:__signal(key.name):Connect(value)
			end
		end
		for key, value in pairs(props or {}) do
			if key ~= "Parent" and key ~= self.Children and not (type(key) == "table" and key.__onEvent) then
				instance[key] = peekValue(value)
			end
		end
		if props ~= nil and props.Parent ~= nil then
			instance.Parent = props.Parent
		end
		return instance
	end
end

function Scope.OnEvent(name)
	return { __onEvent = true, name = name }
end

function Scope:Observer() end
function Scope:doCleanup() end

function MOCK_FUSION.scoped()
	local scope = setmetatable({ Children = { __children = true } }, Scope)
	return scope
end

function MOCK_FUSION.OnEvent(name)
	return { __onEvent = true, name = name }
end

-- executor + services ----------------------------------------------------------
warn = function(...)
	print("[warn]", ...)
end

task = {
	spawn = function(fn, ...)
		local co = coroutine.create(fn)
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			error(err, 0)
		end
		return co
	end,
	defer = function(fn, ...)
		local co = coroutine.create(fn)
		coroutine.resume(co, ...)
	end,
	wait = function(seconds)
		coroutine.yield(seconds)
	end,
	delay = function(_, fn, ...)
		local co = coroutine.create(fn)
		coroutine.resume(co, ...)
	end,
}

local genv = {
	Fusion = MOCK_FUSION,
}
function getgenv()
	return genv
end
function gethui()
	return nil
end

local function wrapService(service)
	return service
end

-- game services ----------------------------------------------------------------
local ReplicatedStorage = Instance.new("Folder")
ReplicatedStorage.Name = "ReplicatedStorage"

local function moduleScript(name, payload)
	local module = Instance.new("ModuleScript")
	module.Name = name
	module.__payload = payload
	module.Parent = ReplicatedStorage
	return module
end

local ItemData = {
	Items = {
		Scrap = { ItemId = 1001, Type = "Resource" },
		Wood = { ItemId = 1003, Type = "Resource" },
		Sulfur = { Type = "Resource" },
		Charcoal = { Type = "Resource" },
		Fuel = { Type = "Resource" },
		Rope = { Type = "Resource" },
		["Metal Pipe"] = { Type = "Resource" },
		["Metal Bar"] = { Type = "Resource" },
		["High Quality Metal Bar"] = { Type = "Resource" },
		Gunpowder = {
			Type = "Resource",
			CraftAmount = 10,
			Crafting = { { Item = "Sulfur", Amount = 20 }, { Item = "Charcoal", Amount = 20 } },
			ResearchCost = 20,
			WorkbenchLevel = 1,
			CraftingTime = 2,
		},
		Dynamite = {
			Type = "Deployable",
			ExplosionDamage = 100,
			ResearchCost = 125,
			WorkbenchLevel = 1,
			CraftingTime = 12,
			Crafting = { { Item = "Gunpowder", Amount = 125 }, { Item = "Rope", Amount = 2 } },
			Recycle = { { Item = "Gunpowder", Amount = 20 } },
		},
		C4 = {
			Type = "Deployable",
			ExplosionDamage = 300,
			ResearchCost = 250,
			WorkbenchLevel = 2,
			CraftingTime = 16,
			Crafting = {
				{ Item = "Gunpowder", Amount = 200 },
				{ Item = "Fuel", Amount = 30 },
				{ Item = "High Quality Metal Bar", Amount = 2 },
			},
		},
		Rocket = {
			Type = "Ammo",
			ExplosionDamage = 125,
			CraftAmount = 1,
			Crafting = { { Item = "Gunpowder", Amount = 125 }, { Item = "Metal Pipe", Amount = 2 } },
		},
		Rock = {
			Type = "Tool",
			Damage = 10,
			StructureDamage = {
				Twig = { Softside = 5, Hardside = 1 },
				Wood = { Softside = 1, Hardside = 0 },
				Stone = { Softside = 1, Hardside = 0 },
			},
		},
		["Stone Hatchet"] = {
			Type = "Tool",
			StructureDamage = {
				Twig = { Softside = 10, Hardside = 5 },
				Wood = { Softside = 5, Hardside = 2 },
			},
		},
		["Semi-Automatic Pistol"] = { Type = "Gun", Damage = 20, MaxStack = 1, MaxAmmo = 12 },
		MP5 = { Type = "Gun", Damage = 15, MaxAmmo = 30 },
	},
	TechTree1 = {
		{ Name = "Weapons / PvP", Items = { "Dynamite", "Rocket" } },
		{ Name = "Building", Items = { "Stone Hatchet" } },
	},
	TechTree2 = {
		{ Name = "Weapons / PvP", Items = { "C4" } },
	},
	Skins = {},
}
moduleScript("ItemData", ItemData)

local LootSettings = {
	Monuments = {
		["Gas Station"] = { Crates = 5, MilitaryCrates = 1, GreenKeycard = true, Description = "basic loot" },
		Factory = { Crates = 11, MilitaryCrates = 3, BlueKeycard = true, Description = "industrial" },
	},
	LootTables = {
		Barrel = {
			LootTable = {
				{ Item = "Road Signs", Chance = 10, MinAmount = 2, MaxAmount = 2 },
				{ Item = "Rope", Chance = 13, MinAmount = 2, MaxAmount = 3 },
			},
		},
		Crate = {
			LootRolls = { { Count = 1, Chance = 93 } },
			LootTable = {
				{ Item = "Metal Hatchet", Chance = 4, MinAmount = 1, MaxAmount = 1 },
				{ Item = "Road Signs", Chance = 15, MinAmount = 2, MaxAmount = 2 },
			},
		},
		MilitaryCrate = {
			LootRolls = { { Count = 1, Chance = 93 } },
			LootTable = {
				{ Item = "Rope", Chance = 20, MinAmount = 1, MaxAmount = 2 },
			},
		},
	},
}
moduleScript("LootSettings", LootSettings)

-- replication tool models (what the server uses for third-person held items) --
local Replication = Instance.new("Folder")
Replication.Name = "Replication"
Replication.Parent = ReplicatedStorage
local replicationTools = Instance.new("Folder")
replicationTools.Name = "Tools"
replicationTools.Parent = Replication
local c4Model = Instance.new("Tool")
c4Model.Name = "C4"
local c4Part = Instance.new("Part")
c4Part.Name = "Main"
c4Part.Size = Vector3.new(1, 1, 1)
c4Part.Position = Vector3.new(0, 0, 0)
c4Part.Parent = c4Model
c4Model.Parent = replicationTools

local function addToolModel(name)
	local model = Instance.new("Tool")
	model.Name = name
	local part = Instance.new("Part")
	part.Name = "Handle"
	part.Size = Vector3.new(2, 1, 1)
	part.Position = Vector3.new(0, 0, 0)
	part.Parent = model
	model.Parent = replicationTools
	return model
end

addToolModel("MP5")
addToolModel("Dynamite")

-- workspace --------------------------------------------------------------------
local Workspace = Instance.new("Folder")
Workspace.Name = "Workspace"
local camera = Instance.new("Camera")
camera.Name = "Camera"
camera.CFrame = CFrame.new(Vector3.new(0, 10, 30))
camera.ViewportSize = Vector2.new(1280, 720)
camera.Parent = Workspace
Workspace.CurrentCamera = camera
function Workspace:GetServerTimeNow()
	return 1000
end
function Workspace:Raycast()
	if Workspace.mockHit then
		return { Instance = Workspace.mockHit, Position = Vector3.new(0, 0, 0) }
	end
	return nil
end

-- resource / loot fixtures ------------------------------------------------------
local function makeModel(name, position)
	local model = Instance.new("Model")
	model.Name = name
	local part = Instance.new("Part")
	part.Name = "Core"
	part.Size = Vector3.new(2, 2, 2)
	part.Position = position
	part.Parent = model
	model.Parent = Workspace
	return model
end

local oreSpawns = Instance.new("Folder")
oreSpawns.Name = "OreSpawns"
oreSpawns.Parent = Workspace
local metalOre = makeModel("Metal Ore", Vector3.new(10, 0, 0))
metalOre.Parent = oreSpawns
local stoneOre = makeModel("Stone", Vector3.new(12, 0, 0))
stoneOre.Parent = oreSpawns

local treeSpawns = Instance.new("Folder")
treeSpawns.Name = "TreeSpawns"
treeSpawns.Parent = Workspace
local tree = makeModel("Tree", Vector3.new(-10, 0, 0))
tree.Parent = treeSpawns

local playerBuilt = Instance.new("Folder")
playerBuilt.Name = "PlayerBuiltStructures"
playerBuilt.Parent = Workspace
local deployables = Instance.new("Folder")
deployables.Name = "Deployables"
deployables.Parent = playerBuilt
local crate = makeModel("Wooden Crate", Vector3.new(5, 0, 5))
crate.Parent = deployables
crate:SetAttribute("StorageSlots", 12)
crate:SetAttribute("StorageKey", "crate1")

local baseClaim = makeModel("Base Claim", Vector3.new(0, 0, 0))
baseClaim.Parent = deployables
baseClaim:SetAttribute("StorageSlots", 10)
baseClaim:SetAttribute("StorageKey", "base1")
baseClaim:Add(makeValue("IntValue", "Id", 7))
baseClaim:Add(makeValue("NumberValue", "Health", 5000))
baseClaim:Add(makeValue("BoolValue", "IsLocked", true))
baseClaim:Add(makeValue("BoolValue", "HasLock", true))
baseClaim:Add(makeValue("BoolValue", "Code", true))
local structures = makeValue("Folder", "Structures", nil)
structures:Add(makeValue("IntValue", "Wood", 10))
structures:Add(makeValue("IntValue", "Stone", 3))
structures:Add(makeValue("IntValue", "Metal", 5))
structures:Add(makeValue("IntValue", "HighQualityMetal", 2))
baseClaim:Add(structures)
local upkeep = makeValue("Folder", "UpkeepRemainder", nil)
upkeep:Add(makeValue("NumberValue", "Wood", 500))
upkeep:Add(makeValue("NumberValue", "Metal", 120))
baseClaim:Add(upkeep)
local price = makeValue("Folder", "Price", nil)
price:Add(makeValue("NumberValue", "Wood", 50))
price:Add(makeValue("NumberValue", "Metal", 10))
baseClaim:Add(price)
local decaying = makeValue("Folder", "Decaying", nil)
decaying:Add(makeValue("BoolValue", "Wood", false))
decaying:Add(makeValue("BoolValue", "Metal", true))
baseClaim:Add(decaying)
local system = makeValue("Folder", "System", nil)
system:Add(makeValue("Vector3Value", "Top", Vector3.new(100, 100, 100)))
system:Add(makeValue("Vector3Value", "Bot", Vector3.new(-100, -100, -100)))
baseClaim:Add(system)
local authorized = makeValue("Folder", "AuthorizedPlayers", nil)
authorized:Add(makeValue("NumberValue", "555", 555))
baseClaim:Add(authorized)

-- second base claim without HQM / crates (base filter test)
local baseClaim2 = makeModel("Base Claim", Vector3.new(20, 0, 20))
baseClaim2.Parent = deployables
baseClaim2:Add(makeValue("IntValue", "Id", 8))
baseClaim2:Add(makeValue("NumberValue", "Health", 1000))
local structures2 = makeValue("Folder", "Structures", nil)
structures2:Add(makeValue("IntValue", "Wood", 1))
baseClaim2:Add(structures2)
local system2 = makeValue("Folder", "System", nil)
system2:Add(makeValue("Vector3Value", "Top", Vector3.new(30, 100, 30)))
system2:Add(makeValue("Vector3Value", "Bot", Vector3.new(10, -100, 10)))
baseClaim2:Add(system2)

local militaryCrate = makeModel("Military Crate", Vector3.new(30, 0, 30))
militaryCrate.Parent = playerBuilt

local torchDrop = Instance.new("Model")
torchDrop.Name = "Torch"
local torchPart = Instance.new("Part")
torchPart.Name = "Core"
torchPart.Position = Vector3.new(3, 0, 3)
torchPart.Parent = torchDrop
local torchName = Instance.new("StringValue")
torchName.Name = "ItemName"
torchName.Value = "Torch"
torchName.Parent = torchDrop
local torchAmount = Instance.new("NumberValue")
torchAmount.Name = "Amount"
torchAmount.Value = 2
torchAmount.Parent = torchDrop
torchDrop.Parent = Workspace

-- characters -------------------------------------------------------------------
local function makeCharacter(name, position)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = position
	root.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Position = position + Vector3.new(0, 2, 0)
	head.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Health = 100
	humanoid.Parent = model
	model.Parent = Workspace
	return model
end

local function makeInventoryGui()
	local playerGui = Instance.new("PlayerGui")
	playerGui.Name = "PlayerGui"
	local screen = Instance.new("ScreenGui")
	screen.Name = "Inventory"
	screen.Parent = playerGui
	local inventory = Instance.new("Frame")
	inventory.Name = "Inventory"
	inventory.Parent = screen
	local hotbar = Instance.new("Frame")
	hotbar.Name = "Hotbar"
	hotbar.Parent = screen
	local function slot(parent, slotName, itemName, amount)
		local frame = Instance.new("Frame")
		frame.Name = slotName
		frame.Parent = parent
		local nameValue = Instance.new("StringValue")
		nameValue.Name = "ItemName"
		nameValue.Value = itemName
		nameValue.Parent = frame
		local amountValue = Instance.new("NumberValue")
		amountValue.Name = "Amount"
		amountValue.Value = amount
		amountValue.Parent = frame
	end
	slot(inventory, "Slot1", "Wood", 150)
	slot(inventory, "Slot2", "Gunpowder", 260)
	slot(inventory, "Slot3", "Rope", 4)
	slot(hotbar, "Slot25", "Dynamite", 2)
	return playerGui
end

local function makePlayer(name, userId, position)
	local player = Instance.new("Player")
	player.Name = name
	player.UserId = userId
	player.Character = makeCharacter(name, position)
	local playerGui = makeInventoryGui()
	playerGui.Parent = player
	player.PlayerGui = playerGui
	local team = Instance.new("NumberValue")
	team.Name = "CustomTeam"
	team.Value = 0
	team.Parent = player
	local blueprints = Instance.new("Folder")
	blueprints.Name = "Blueprints"
	blueprints.Parent = player
	local blueprint = Instance.new("StringValue")
	blueprint.Name = "Dynamite"
	blueprint.Value = ""
	blueprint.Parent = blueprints
	return player
end

local LocalPlayer = makePlayer("Tester", 555, Vector3.new(0, 0, 0))
local Enemy = makePlayer("Enemy", 777, Vector3.new(50, 0, 50))

local headBob = Instance.new("LocalScript")
headBob.Name = "HeadBob"
headBob.Disabled = false
headBob.Parent = LocalPlayer.Character

-- steady-aim viewmodel (attributes live on camera descendants)
local viewModel = Instance.new("Model")
viewModel.Name = "ViewModel"
viewModel.Parent = camera
local viewModelHandle = Instance.new("Part")
viewModelHandle.Name = "Handle"
viewModelHandle.Parent = viewModel
viewModel:SetAttribute("ScopeSwayAmount", 0.35)
viewModel:SetAttribute("ScopeSwaySpeed", 0.9)
viewModel:SetAttribute("ScopeSwayMoveMultiplier", 3)
viewModel:SetAttribute("RecoilMultiplier", 1)

-- StorageViews: the crate contents are known after (mock) opening it
local storageViews = Instance.new("Folder")
storageViews.Name = "StorageViews"
storageViews.Parent = LocalPlayer.PlayerGui
local crateView = Instance.new("Folder")
crateView.Name = "crate1"
crateView.Parent = storageViews
local crateStorage = Instance.new("Folder")
crateStorage.Name = "Storage"
crateStorage.Parent = crateView
local crateSlot = Instance.new("StringValue")
crateSlot.Name = "Slot1"
crateSlot.Parent = crateStorage
crateSlot:Add(makeValue("StringValue", "ItemName", "Rifle Bullet"))
crateSlot:Add(makeValue("NumberValue", "Amount", 50))

-- Enemy loadout: equipped C4, crafting Dynamite x3, MP5 skin, blueprints ------
local enemySettings = Instance.new("Folder")
enemySettings.Name = "ServerSettings"
enemySettings.Parent = Enemy
local replicatingTool = Instance.new("ObjectValue")
replicatingTool.Name = "ReplicatingTool"
replicatingTool.Value = c4Model
replicatingTool.Parent = enemySettings

local enemyQueue = Instance.new("Folder")
enemyQueue.Name = "CraftingQueue"
enemyQueue.Parent = Enemy
local enemyQueueItems = Instance.new("Folder")
enemyQueueItems.Name = "Items"
enemyQueueItems.Parent = enemyQueue
local crafting = Instance.new("StringValue")
crafting.Name = "1"
crafting.Value = "Dynamite"
crafting.Parent = enemyQueueItems
local craftingAmount = Instance.new("NumberValue")
craftingAmount.Name = "Amount"
craftingAmount.Value = 3
craftingAmount.Parent = crafting

local enemySkins = Instance.new("Folder")
enemySkins.Name = "Skins"
enemySkins.Parent = Enemy
local mp5Skin = Instance.new("Folder")
mp5Skin.Name = "MP5"
mp5Skin.Parent = enemySkins

local Players = Instance.new("Folder")
Players.Name = "Players"
Players.LocalPlayer = LocalPlayer
Players.PlayerAdded = newSignal()
Players.PlayerRemoving = newSignal()

local playerList = { LocalPlayer, Enemy }
for _, player in ipairs(playerList) do
	player.Parent = Players
end

function Players:GetPlayers()
	local out = {}
	for index, player in ipairs(playerList) do
		out[index] = player
	end
	return out
end
function Players:GetPlayerByUserId(userId)
	for _, player in ipairs(playerList) do
		if player.UserId == userId then
			return player
		end
	end
	return nil
end
function Players:GetNameFromUserIdAsync(userId)
	return "user" .. tostring(userId)
end

local function addMockPlayer(name, userId, position)
	local player = makePlayer(name, userId, position)
	player.Parent = Players
	table.insert(playerList, player)
	Players.PlayerAdded:Fire(player)
	return player
end

local Lighting = Instance.new("Lighting")
Lighting.FogEnd = 10000
Lighting.FogStart = 0
Lighting.FogColor = Color3.new(1, 1, 1)
Lighting.ClockTime = 14
Lighting.GlobalShadows = true
Lighting.Ambient = Color3.new(0, 0, 0)
Lighting.OutdoorAmbient = Color3.new(0, 0, 0)
Lighting.Brightness = 1
Lighting.EnvironmentDiffuseScale = 1
Lighting.EnvironmentSpecularScale = 1
Lighting.ExposureCompensation = 0

local UserInputService = Instance.new("Folder")
UserInputService.InputBegan = newSignal()
UserInputService.InputChanged = newSignal()
UserInputService.InputEnded = newSignal()
function UserInputService:GetMouseLocation()
	return Vector2.new(640, 360)
end
function UserInputService:GetLastInputType()
	return Enum.UserInputType.MouseMovement
end

local RunService = Instance.new("Folder")
RunService.Heartbeat = newSignal()
function RunService:BindToRenderStep() end
function RunService:UnbindFromRenderStep() end

local CoreGui = Instance.new("Folder")
CoreGui.Name = "CoreGui"

local Stats = Instance.new("Folder")

local services = {
	Players = Players,
	ReplicatedStorage = ReplicatedStorage,
	Workspace = Workspace,
	Lighting = Lighting,
	UserInputService = UserInputService,
	RunService = RunService,
	CoreGui = CoreGui,
	Stats = Stats,
}

local function require(module)
	if type(module) == "table" and module.__payload then
		return module.__payload
	end
	error("mock require: no payload", 0)
end

workspace = Workspace

local function httpGet(_, url)
	if type(url) == "string" and url:find("fusion-0.3-bundle", 1, true) then
		return "return MOCK_FUSION"
	end
	if type(url) == "string" and url:find("ui_lib", 1, true) then
		return __UI_LIB_SOURCE
	end
	return ""
end

game = {
	GetService = function(_, name)
		return services[name]
	end,
	HttpGet = httpGet,
	PlaceId = 97393041934796,
	JobId = "mock",
}
