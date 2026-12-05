-- mock game / executor environment for gamedata.lua (luau CLI, no Roblox)
-- Every instance is a small table with the methods gamedata.lua uses.

local PARENTS = {
	StringValue = "ValueBase",
	NumberValue = "ValueBase",
	IntValue = "ValueBase",
	BoolValue = "ValueBase",
	Vector3Value = "ValueBase",
	ObjectValue = "ValueBase",
	Folder = "Instance",
	Model = "PVInstance",
	Part = "BasePart",
	ModuleScript = "Instance",
	ScreenGui = "LayerCollector",
	Frame = "GuiBase2d",
	PlayerGui = "Instance",
}

local function newInstance(className, name, props)
	local inst = {
		ClassName = className,
		Name = name or className,
		_children = {},
		_attrs = {},
	}
	for key, value in pairs(props or {}) do
		inst[key] = value
	end
	function inst:IsA(target)
		local cls = self.ClassName
		local guard = 0
		while cls and guard < 12 do
			if cls == target then
				return true
			end
			cls = PARENTS[cls]
			guard += 1
		end
		return target == "Instance"
	end
	function inst:FindFirstChild(childName, recursive)
		for _, child in ipairs(self._children) do
			if child.Name == childName then
				return child
			end
		end
		if recursive then
			for _, child in ipairs(self._children) do
				local found = child:FindFirstChild(childName, true)
				if found then
					return found
				end
			end
		end
		return nil
	end
	function inst:FindFirstChildWhichIsA(className, recursive)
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
	function inst:GetChildren()
		local out = {}
		for index, child in ipairs(self._children) do
			out[index] = child
		end
		return out
	end
	function inst:GetDescendants()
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
	function inst:GetAttribute(attrName)
		return self._attrs[attrName]
	end
	function inst:SetAttribute(attrName, value)
		self._attrs[attrName] = value
	end
	function inst:Add(child)
		table.insert(self._children, child)
		child.Parent = self
		return child
	end
	function inst:Remove(child)
		for index, other in ipairs(self._children) do
			if other == child then
				table.remove(self._children, index)
				return true
			end
		end
		return false
	end
	function inst:GetPivot()
		return self._pivot
	end
	return inst
end

-- Vector3 stand-in (typeof() returns "Vector3", supports - and .Magnitude)
local vec3
local vecMeta = {
	__sub = function(a, b)
		return vec3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
	end,
	__index = function(self, key)
		if key == "Magnitude" then
			return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
		end
		return nil
	end,
}
function vec3(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z, __type = "Vector3" }, vecMeta)
end

function typeof(value)
	if type(value) == "table" and value.__type then
		return value.__type
	end
	return type(value)
end

-- module objects ---------------------------------------------------------------
local function moduleScript(name, payload)
	local module = newInstance("ModuleScript", name)
	module.__payload = payload
	return module
end

local ReplicatedStorage = newInstance("Folder", "ReplicatedStorage")
local Workspace = newInstance("Folder", "Workspace")
Workspace.GetServerTimeNow = function()
	return 1000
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
		["Semi-Automatic Pistol"] = { Type = "Gun", Damage = 20, MaxStack = 1 },
	},
	TechTree1 = {
		{ Name = "Weapons / PvP", Items = { "Dynamite" } },
		{ Name = "Building", Items = { "Stone Hatchet" } },
	},
	TechTree2 = {
		{ Name = "Weapons / PvP", Items = { "C4" } },
	},
	Skins = {},
}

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
	},
}

local itemModule = moduleScript("ItemData", ItemData)
local lootModule = moduleScript("LootSettings", LootSettings)
ReplicatedStorage:Add(itemModule)
ReplicatedStorage:Add(lootModule)

-- live intel fixtures ----------------------------------------------------------
local PatrolHeli = newInstance("Folder", "PatrolHeli")
PatrolHeli:SetAttribute("HeliActive", true)
PatrolHeli:SetAttribute("HeliPosition", vec3(100, 50, 200))
PatrolHeli:SetAttribute("HeliHeading", 90)
ReplicatedStorage:Add(PatrolHeli)

-- monuments --------------------------------------------------------------------
local monumentsFolder = newInstance("Folder", "GeneratedMonuments")
local gasStation = newInstance("Model", "Gas Station")
gasStation._pivot = { Position = vec3(10, 0, 10) }
local factory = newInstance("Model", "Factory")
factory._pivot = { Position = vec3(20, 0, 20) }
monumentsFolder:Add(gasStation)
monumentsFolder:Add(factory)
Workspace:Add(monumentsFolder)

-- player / inventory -----------------------------------------------------------
local playerGui = newInstance("PlayerGui", "PlayerGui")
local inventoryScreen = newInstance("ScreenGui", "Inventory")
local inventory = newInstance("Frame", "Inventory")
local hotbar = newInstance("Frame", "Hotbar")
local backpackItems = newInstance("Frame", "BackpackItems")
local armor = newInstance("Frame", "Armor")
inventoryScreen:Add(inventory)
inventoryScreen:Add(hotbar)
inventoryScreen:Add(backpackItems)
inventoryScreen:Add(armor)
playerGui:Add(inventoryScreen)

local function slot(parent, slotName, itemName, amount)
	local frame = newInstance("Frame", slotName)
	frame:Add(newInstance("StringValue", "ItemName", { Value = itemName }))
	frame:Add(newInstance("NumberValue", "Amount", { Value = amount }))
	parent:Add(frame)
	return frame
end

slot(inventory, "Slot1", "Wood", 150)
slot(inventory, "Slot2", "Gunpowder", 260)
slot(hotbar, "Slot25", "Dynamite", 2)
slot(backpackItems, "Slot1", "Scrap", 40)
slot(backpackItems, "Slot2", "Rope", 4)
slot(armor, "Slot31", "Military Vest", 1)
slot(inventory, "Slot3", "", 0) -- empty slot must be ignored

-- player with blueprints -------------------------------------------------------
local Tester = newInstance("Player", "Tester", { UserId = 555 })
local blueprints = newInstance("Folder", "Blueprints")
blueprints:Add(newInstance("StringValue", "Dynamite", { Value = "" }))
Tester:Add(blueprints)

local PlayerService = {
	GetPlayers = function()
		return { Tester }
	end,
	GetPlayerByUserId = function(_, userId)
		if userId == 555 then
			return Tester
		end
		return nil
	end,
}

-- structure / base fixtures ----------------------------------------------------
local wall = newInstance("Model", "Wall1")
wall:Add(newInstance("StringValue", "Upgrade", { Value = "Stone" }))
wall:Add(newInstance("NumberValue", "Health", { Value = 320 }))
wall:Add(newInstance("NumberValue", "DestroyTimer", { Value = 3600 }))
wall:Add(newInstance("NumberValue", "Stability", { Value = 100 }))
wall:Add(newInstance("NumberValue", "OwnerId", { Value = 555 }))
wall:SetAttribute("RecentlyDamagedUntil", 1010)
local baseClaim = newInstance("Model", "Base Claim")
local system = newInstance("Folder", "System")
system:Add(newInstance("Vector3Value", "Top", { Value = vec3(100, 100, 100) }))
system:Add(newInstance("Vector3Value", "Bot", { Value = vec3(-100, -100, -100) }))
baseClaim:Add(system)

-- services ---------------------------------------------------------------------
local services = {
	ReplicatedStorage = ReplicatedStorage,
	Workspace = Workspace,
	Players = PlayerService,
}

local game = {
	GetService = function(_, name)
		return services[name]
	end,
}

local function require(module)
	if type(module) == "table" and module.__payload then
		return module.__payload
	end
	error("mock require: no payload for " .. tostring(module and module.Name or module), 0)
end

-- keep fixtures referenced so the assert file can use them
local fixtures = {
	playerGui = playerGui,
	wall = wall,
	baseClaim = baseClaim,
	Tester = Tester,
	itemModule = itemModule,
	lootModule = lootModule,
	ReplicatedStorage = ReplicatedStorage,
}
