--!nonstrict
--[[
	decayclient -- gamedata.lua
	Data layer behind the Intel / Raid / Items cards.

	Everything here is READ-ONLY and comes from things the client already has:
	  * ReplicatedStorage.ItemData      (items, recipes, research, explosive stats)
	  * ReplicatedStorage.LootSettings  (monument + container loot tables)
	  * workspace.GeneratedMonuments    (positions for the monument list)
	  * LocalPlayer.PlayerGui.Inventory (carried items: Slot.ItemName / Slot.Amount)

	No game remote is fired by this module. Requiring ItemData reuses the module
	the game itself already loaded at boot (InventoryScript requires it).

	Source snapshot: decay-dump run_20261206_011041 (place 97393041934796,
	captured 2026-12-06 01:19): scripts/ReplicatedStorage/0110_ItemData.luau,
	0147_LootSettings.luau, 0163_Structures.luau, 0164_TC.luau.
]]

local GameData = {}
GameData.VERSION = 1

-- HP per material, from ReplicatedStorage.Structures (0163_Structures.luau:
-- StructureHealth = { Twig = 25, Wood = 250, Stone = 500, Metal = 1000,
--                     ["High Quality Metal"] = 2000 })
GameData.STRUCTURE_HEALTH = {
	Twig = 25,
	Wood = 250,
	Stone = 500,
	Metal = 1000,
	["High Quality Metal"] = 2000,
}

-- LootTables keys from 0147_LootSettings.luau (fallback if the module is missing)
GameData.LOOT_CONTAINERS = {
	"Barrel",
	"FuelBarrel",
	"Crate",
	"HelicopterCrate",
	"MilitaryCrate",
	"FoodCrate",
	"RoadScientist",
	"MonumentScientist",
}

local cache = {
	items = nil,
	itemsErr = nil,
	loot = nil,
	lootErr = nil,
	names = nil,
}

local function service(name)
	local ok, result = pcall(function()
		return game:GetService(name)
	end)
	if ok then
		return result
	end
	return nil
end

local function requireModule(name)
	local replicated = service("ReplicatedStorage")
	local module = replicated and replicated:FindFirstChild(name)
	if module == nil then
		return nil, name .. " not found in ReplicatedStorage"
	end
	local ok, data = pcall(require, module)
	if not ok then
		return nil, name .. " require failed: " .. tostring(data)
	end
	if type(data) ~= "table" then
		return nil, name .. " did not return a table"
	end
	return data
end

local function valueOf(instance, name)
	if instance == nil then
		return nil
	end
	local child = instance:FindFirstChild(name)
	if child == nil then
		child = instance:FindFirstChild(name, true)
	end
	if child and child:IsA("ValueBase") then
		return child.Value
	end
	return nil
end

-- server time is queried per structure; cache it briefly (0.5 s)
local serverNowCache = { at = 0, value = nil }
local function serverNow()
	local now = os.clock()
	if serverNowCache.value ~= nil and now - serverNowCache.at < 0.5 then
		return serverNowCache.value
	end
	local workspace_ = service("Workspace")
	local value = nil
	if workspace_ then
		local ok, result = pcall(function()
			return workspace_:GetServerTimeNow()
		end)
		if ok and type(result) == "number" then
			value = result
		end
	end
	serverNowCache.at = now
	serverNowCache.value = value
	return value
end

local function attributeOf(instance, name)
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

function GameData.reset()
	cache.items = nil
	cache.itemsErr = nil
	cache.loot = nil
	cache.lootErr = nil
	cache.names = nil
end

-- modules ---------------------------------------------------------------------

function GameData.itemData(force)
	if cache.items and not force then
		return cache.items
	end
	if cache.itemsErr and not force then
		return nil, cache.itemsErr
	end
	local data, err = requireModule("ItemData")
	if type(data) == "table" and type(data.Items) == "table" then
		cache.items = data
		cache.itemsErr = nil
		return data
	end
	cache.itemsErr = tostring(err or "ItemData has no Items table")
	return nil, cache.itemsErr
end

function GameData.items()
	local data = GameData.itemData()
	return data and data.Items or nil
end

function GameData.getItem(name)
	local items = GameData.items()
	return items and items[name] or nil
end

function GameData.itemNames()
	if cache.names then
		return cache.names
	end
	local items = GameData.items()
	if items == nil then
		return {}
	end
	local names = {}
	for name in pairs(items) do
		table.insert(names, name)
	end
	table.sort(names)
	cache.names = names
	return names
end

function GameData.lootSettings(force)
	if cache.loot and not force then
		return cache.loot
	end
	if cache.lootErr and not force then
		return nil, cache.lootErr
	end
	local data, err = requireModule("LootSettings")
	if type(data) == "table" then
		cache.loot = data
		cache.lootErr = nil
		return data
	end
	cache.lootErr = tostring(err or "LootSettings is not a table")
	return nil, cache.lootErr
end

-- materials / structure health ------------------------------------------------

function GameData.materialName(value)
	local text = tostring(value or "")
	local key = text:lower():gsub("[%s_%-]", "")
	if key == "twig" then
		return "Twig"
	elseif key == "wood" then
		return "Wood"
	elseif key == "stone" then
		return "Stone"
	elseif key == "metal" then
		return "Metal"
	elseif key == "highqualitymetal" or key == "highqualitymetalbar" or key == "hqm" then
		return "High Quality Metal"
	end
	return text ~= "" and text or nil
end

function GameData.structureHP(value)
	local material = GameData.materialName(value)
	return material and GameData.STRUCTURE_HEALTH[material] or nil
end

function GameData.structureInfo(instance)
	if instance == nil then
		return nil
	end
	local material = GameData.materialName(valueOf(instance, "Upgrade"))
	local health = valueOf(instance, "Health")
	if type(health) ~= "number" then
		health = nil
	end
	local destroyTimer = valueOf(instance, "DestroyTimer")
	local stability = valueOf(instance, "Stability")
	local ownerId = valueOf(instance, "OwnerId")
	local locked = valueOf(instance, "IsLocked")
	local hasLock = valueOf(instance, "HasLock")
	local damagedUntil = attributeOf(instance, "RecentlyDamagedUntil")
	local damaged = false
	if type(damagedUntil) == "number" then
		local now = serverNow()
		if now == nil then
			now = os.clock()
		end
		damaged = damagedUntil > now
	end
	return {
		Material = material,
		Health = health,
		Max = material and GameData.STRUCTURE_HEALTH[material] or nil,
		DestroyTimer = type(destroyTimer) == "number" and destroyTimer or nil,
		Stability = type(stability) == "number" and stability or nil,
		OwnerId = type(ownerId) == "number" and ownerId or nil,
		Locked = locked == true,
		HasLock = hasLock == true,
		RecentlyDamaged = damaged,
	}
end

-- recipes / crafting -----------------------------------------------------------

function GameData.recipeOf(name)
	local item = GameData.getItem(name)
	if item == nil then
		return nil
	end
	local craft = {}
	for _, row in ipairs(type(item.Crafting) == "table" and item.Crafting or {}) do
		if type(row) == "table" and type(row.Item) == "string" then
			table.insert(craft, { Item = row.Item, Amount = tonumber(row.Amount) or 0 })
		end
	end
	local recycle = {}
	for _, row in ipairs(type(item.Recycle) == "table" and item.Recycle or {}) do
		if type(row) == "table" and type(row.Item) == "string" then
			table.insert(recycle, { Item = row.Item, Amount = tonumber(row.Amount) or 0 })
		end
	end
	return {
		Name = name,
		Item = item,
		Type = item.Type,
		Category = item.CraftingCategory or item.Type,
		Craft = craft,
		Recycle = recycle,
		CraftAmount = math.max(1, tonumber(item.CraftAmount) or 1),
		Time = tonumber(item.CraftingTime),
		Workbench = tonumber(item.WorkbenchLevel),
		Research = tonumber(item.ResearchCost),
		Description = item.Description,
		MaxStack = tonumber(item.MaxStack),
	}
end

-- unit cost of an item in base materials (recursive, e.g. C4 -> Gunpowder ->
-- Sulfur + Charcoal; 10 Gunpowder per craft, so 1 unit = 2 Sulfur + 2 Charcoal)
local function unitCost(items, name, seen)
	local item = items[name]
	seen = seen or {}
	if item == nil or type(item.Crafting) ~= "table" or #item.Crafting == 0 or seen[name] then
		return { [name] = 1 }
	end
	seen[name] = true
	local total = {}
	local yields = math.max(1, tonumber(item.CraftAmount) or 1)
	for _, row in ipairs(item.Crafting) do
		if type(row) == "table" and type(row.Item) == "string" then
			local child = unitCost(items, row.Item, seen)
			local amount = tonumber(row.Amount) or 0
			for key, value in pairs(child) do
				total[key] = (total[key] or 0) + value * amount
			end
		end
	end
	seen[name] = nil
	for key, value in pairs(total) do
		total[key] = value / yields
	end
	return total
end

function GameData.unitCost(name)
	local items = GameData.items()
	if items == nil or items[name] == nil then
		return nil
	end
	return unitCost(items, name)
end

function GameData.craftCost(name, count)
	local unit = GameData.unitCost(name)
	if unit == nil then
		return nil
	end
	local total = {}
	for key, value in pairs(unit) do
		total[key] = math.ceil(value * (count or 1) - 1e-9)
	end
	return total
end

function GameData.inventory(playerGui)
	local counts, slots = {}, {}
	if playerGui == nil then
		return { Counts = counts, Slots = slots }
	end
	local screen = playerGui:FindFirstChild("Inventory")
	if screen == nil then
		return { Counts = counts, Slots = slots }
	end
	local seen = {}
	for _, containerName in ipairs({ "Inventory", "Hotbar", "BackpackItems", "Armor" }) do
		local container = screen:FindFirstChild(containerName)
		if container then
			for _, child in ipairs(container:GetDescendants()) do
				if not seen[child] and string.match(child.Name, "^Slot%d+$") then
					local itemName = child:FindFirstChild("ItemName")
					local amount = child:FindFirstChild("Amount")
					if itemName and itemName:IsA("ValueBase") and amount and amount:IsA("ValueBase") then
						local name = tostring(itemName.Value)
						local count = math.floor(tonumber(amount.Value) or 0)
						if name ~= "" and count > 0 then
							seen[child] = true
							counts[name] = (counts[name] or 0) + count
							table.insert(slots, { Name = name, Amount = count, Slot = child.Name })
						end
					end
				end
			end
		end
	end
	return { Counts = counts, Slots = slots }
end

function GameData.canCraft(name, counts)
	local recipe = GameData.recipeOf(name)
	if recipe == nil or #recipe.Craft == 0 then
		return nil
	end
	counts = counts or {}
	local missing = {}
	local crafts = nil
	for _, row in ipairs(recipe.Craft) do
		local have = counts[row.Item] or 0
		if have < row.Amount then
			table.insert(missing, { Item = row.Item, Need = row.Amount, Have = have })
		end
		local fits = 0
		if row.Amount > 0 then
			fits = math.floor(have / row.Amount)
		end
		crafts = crafts and math.min(crafts, fits) or fits
	end
	crafts = crafts or 0
	return {
		Crafts = crafts,
		Produced = crafts * recipe.CraftAmount,
		Missing = missing,
		Ok = #missing == 0,
		Recipe = recipe,
	}
end

-- raid math --------------------------------------------------------------------

function GameData.raid(upgrade)
	local material = GameData.materialName(upgrade)
	local hp = material and GameData.STRUCTURE_HEALTH[material] or nil
	if hp == nil then
		return nil
	end
	local items = GameData.items()
	local explosives = {}
	if items then
		for _, name in ipairs({ "C4", "Dynamite", "Rocket" }) do
			local item = items[name]
			local damage = item and tonumber(item.ExplosionDamage)
			if damage and damage > 0 then
				local count = math.ceil(hp / damage)
				local cost = GameData.craftCost(name, count) or {}
				table.insert(explosives, {
					Item = name,
					Damage = damage,
					Count = count,
					Cost = cost,
					Sulfur = cost["Sulfur"],
				})
			end
		end
	end

	local tools = {}
	if items then
		for name, item in pairs(items) do
			local table_ = type(item.StructureDamage) == "table" and item.StructureDamage[material] or nil
			if table_ then
				local soft = tonumber(table_.Softside)
				local hard = tonumber(table_.Hardside)
				if (soft and soft > 0) or (hard and hard > 0) then
					table.insert(tools, {
						Item = name,
						Soft = soft,
						Hard = hard,
						SoftHits = soft and soft > 0 and math.ceil(hp / soft) or nil,
						HardHits = hard and hard > 0 and math.ceil(hp / hard) or nil,
					})
				end
			end
		end
	end
	table.sort(tools, function(a, b)
		local aHits = a.SoftHits or math.huge
		local bHits = b.SoftHits or math.huge
		if aHits ~= bHits then
			return aHits < bHits
		end
		return a.Item < b.Item
	end)
	return { Material = material, HP = hp, Explosives = explosives, Tools = tools }
end

-- loot -------------------------------------------------------------------------

function GameData.lootContainers()
	local loot = GameData.lootSettings()
	local names = {}
	if loot and type(loot.LootTables) == "table" then
		for name in pairs(loot.LootTables) do
			table.insert(names, name)
		end
		table.sort(names)
	end
	if #names == 0 then
		for _, name in ipairs(GameData.LOOT_CONTAINERS) do
			table.insert(names, name)
		end
	end
	return names
end

function GameData.lootTable(name)
	local loot = GameData.lootSettings()
	local table_ = loot and type(loot.LootTables) == "table" and loot.LootTables[name] or nil
	if table_ == nil then
		return nil
	end
	local rows = {}
	for _, row in ipairs(type(table_.LootTable) == "table" and table_.LootTable or {}) do
		if type(row) == "table" and type(row.Item) == "string" then
			table.insert(rows, {
				Item = row.Item,
				Chance = tonumber(row.Chance) or 0,
				Min = tonumber(row.MinAmount) or 1,
				Max = tonumber(row.MaxAmount) or 1,
			})
		end
	end
	table.sort(rows, function(a, b)
		if a.Chance ~= b.Chance then
			return a.Chance > b.Chance
		end
		return a.Item < b.Item
	end)
	return { Name = name, Rows = rows, Rolls = table_.LootRolls }
end

-- container instance name -> LootSettings.LootTables key (only the ones the tree
-- proves; unknown containers stay nil instead of guessing)
GameData.CONTAINER_TYPES = {
	["Wooden Crate"] = "Crate",
	["Military Crate"] = "MilitaryCrate",
	["Food Crate"] = "FoodCrate",
	Barrel = "Barrel",
	["Fuel Barrel"] = "FuelBarrel",
}

function GameData.lootContainerType(instanceName)
	return GameData.CONTAINER_TYPES[instanceName]
end

function GameData.lootContains(typeName, itemName)
	local table_ = GameData.lootTable(typeName)
	if table_ == nil or itemName == nil then
		return false
	end
	for _, row in ipairs(table_.Rows) do
		if row.Item == itemName then
			return true
		end
	end
	return false
end

function GameData.lootItemNames()
	local loot = GameData.lootSettings()
	local seen, names = {}, {}
	if loot and type(loot.LootTables) == "table" then
		for _, table_ in pairs(loot.LootTables) do
			for _, row in ipairs(type(table_.LootTable) == "table" and table_.LootTable or {}) do
				local item = type(row) == "table" and row.Item or nil
				if type(item) == "string" and not seen[item] then
					seen[item] = true
					table.insert(names, item)
				end
			end
		end
	end
	table.sort(names)
	return names
end

-- Dropped items are direct Workspace Models with ItemName/Amount StringValues
-- (tree/Workspace.md: "Semi-Automatic Pistol [Model]", "Torch [Model]", ...).
function GameData.droppedItems(origin)
	local workspace_ = service("Workspace")
	local out = {}
	if workspace_ == nil then
		return out
	end
	local function addModel(model)
		local itemName = model:FindFirstChild("ItemName")
		if itemName == nil or not itemName:IsA("ValueBase") or type(itemName.Value) ~= "string" then
			return
		end
		if itemName.Value == "" or itemName.Value == "Backpack" then
			return
		end
		local amount = model:FindFirstChild("Amount")
		local position = nil
		local ok, pivot = pcall(function()
			return model:GetPivot()
		end)
		if ok and pivot then
			position = pivot.Position
		else
			local part = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
			position = part and part.Position or nil
		end
		local distance = nil
		if origin and position then
			distance = (position - origin).Magnitude
		end
		table.insert(out, {
			Name = itemName.Value,
			Amount = amount and type(amount.Value) == "number" and math.floor(amount.Value) or nil,
			Model = model,
			Position = position,
			Distance = distance,
		})
	end
	for _, child in ipairs(workspace_:GetChildren()) do
		if child:IsA("Model") then
			addModel(child)
		end
	end
	local backpacks = workspace_:FindFirstChild("DroppedBackpacks")
	if backpacks then
		for _, child in ipairs(backpacks:GetChildren()) do
			if child:IsA("Model") then
				addModel(child)
			end
		end
	end
	table.sort(out, function(a, b)
		if a.Distance and b.Distance and a.Distance ~= b.Distance then
			return a.Distance < b.Distance
		end
		return a.Name < b.Name
	end)
	return out
end

function GameData.monuments(origin)
	local loot = GameData.lootSettings()
	local defs = loot and type(loot.Monuments) == "table" and loot.Monuments or {}
	local workspace_ = service("Workspace")
	local folder = workspace_ and workspace_:FindFirstChild("GeneratedMonuments")
	local rows = {}
	if folder then
		for _, model in ipairs(folder:GetChildren()) do
			local position = nil
			local ok, pivot = pcall(function()
				return model:GetPivot()
			end)
			if ok and pivot then
				position = pivot.Position
			else
				local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
				position = primary and primary.Position or nil
			end
			local distance = nil
			if origin and position then
				distance = (position - origin).Magnitude
			end
			table.insert(rows, {
				Name = model.Name,
				Info = defs[model.Name],
				Position = position,
				Distance = distance,
			})
		end
	end
	table.sort(rows, function(a, b)
		if a.Distance and b.Distance and a.Distance ~= b.Distance then
			return a.Distance < b.Distance
		end
		return a.Name < b.Name
	end)
	return rows
end

-- research ---------------------------------------------------------------------

function GameData.techTree()
	local data = GameData.itemData()
	if data == nil then
		return {}
	end
	local function tier(list)
		local out = {}
		for _, group in ipairs(type(list) == "table" and list or {}) do
			local items = {}
			for _, name in ipairs(type(group.Items) == "table" and group.Items or {}) do
				local item = data.Items[name]
				table.insert(items, {
					Name = name,
					Research = item and tonumber(item.ResearchCost) or nil,
					Workbench = item and tonumber(item.WorkbenchLevel) or nil,
				})
			end
			table.insert(out, { Name = group.Name, Items = items })
		end
		return out
	end
	return {
		Tier1 = tier(data.TechTree1),
		Tier2 = tier(data.TechTree2),
	}
end

function GameData.researched(player)
	local set = {}
	if player == nil then
		return set
	end
	local folder = player:FindFirstChild("Blueprints")
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			set[child.Name] = true
		end
	end
	return set
end

-- live intel -------------------------------------------------------------------

function GameData.turretState(instance)
	local state = attributeOf(instance, "TurretState")
	return type(state) == "string" and state or "Off"
end

-- What the client can actually know about another player's items:
--   * equipped tool  (ServerSettings.ReplicatingTool, or a Tool in the character)
--   * crafting queue (Player.CraftingQueue.Items: StringValue + Amount/Time)
--   * researched     (Player.Blueprints)
--   * owned skins    (Player.Skins weapon folders)
-- The carried inventory itself is NOT replicated by this game, so this is the
-- honest cut of "what they have".
function GameData.playerLoadout(player)
	local out = {
		Equipped = nil,
		EquippedTool = nil,
		Crafting = {},
		Blueprints = {},
		Skins = {},
		Using = nil,
		Items = {},
	}
	if player == nil then
		return out
	end

	local settings = player:FindFirstChild("ServerSettings")
	local replicating = settings and settings:FindFirstChild("ReplicatingTool")
	if replicating and replicating:IsA("ObjectValue") then
		local tool = replicating.Value
		if tool ~= nil then
			out.Equipped = tool.Name
			out.EquippedTool = tool
		end
	end
	if out.Equipped == nil and player.Character ~= nil then
		local tool = player.Character:FindFirstChildOfClass("Tool")
		if tool ~= nil then
			out.Equipped = tool.Name
			out.EquippedTool = tool
		end
	end

	local queue = player:FindFirstChild("CraftingQueue")
	local items = queue and queue:FindFirstChild("Items")
	if items then
		for _, child in ipairs(items:GetChildren()) do
			local itemName = nil
			if child:IsA("ValueBase") and type(child.Value) == "string" then
				itemName = child.Value
			elseif child:FindFirstChild("ItemName") then
				itemName = tostring(child.ItemName.Value)
			end
			if itemName ~= nil and itemName ~= "" then
				local amount = child:FindFirstChild("Amount")
				local text = itemName
				if amount and type(amount.Value) == "number" then
					text = text .. " x" .. math.floor(amount.Value)
				end
				table.insert(out.Crafting, text)
			end
		end
	end

	local blueprints = player:FindFirstChild("Blueprints")
	if blueprints then
		for _, child in ipairs(blueprints:GetChildren()) do
			table.insert(out.Blueprints, child.Name)
		end
		table.sort(out.Blueprints)
	end

	local skins = player:FindFirstChild("Skins")
	if skins then
		for _, child in ipairs(skins:GetChildren()) do
			table.insert(out.Skins, child.Name)
		end
		table.sort(out.Skins)
	end

	local using = player:FindFirstChild("Using")
	if using and using:IsA("ValueBase") then
		out.Using = tostring(using.Value)
	end

	out.Items = GameData.detectItems(player)
	return out
end

-- Resolve a 3D model for an item without cloning it.
function GameData.itemModel(name, skin)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	local replicated = service("ReplicatedStorage")
	if replicated == nil then
		return nil
	end
	local replication = replicated:FindFirstChild("Replication")
	if replication then
		local skins = replication:FindFirstChild("SkinTemplates")
		if skin ~= nil and skins then
			local weapon = skins:FindFirstChild(name)
			local skinTool = weapon and weapon:FindFirstChild(skin)
			if skinTool then
				return skinTool
			end
		end
		local tools = replication:FindFirstChild("Tools")
		local model = tools and tools:FindFirstChild(name)
		if model then
			return model
		end
	end
	local gunSystem = replicated:FindFirstChild("GunSystem")
	local gunModels = gunSystem and gunSystem:FindFirstChild("Models")
	local gunModel = gunModels and gunModels:FindFirstChild(name)
	if gunModel then
		return gunModel
	end
	local toolSystem = replicated:FindFirstChild("ToolSystem")
	local toolFolder = toolSystem and toolSystem:FindFirstChild("Tools")
	local toolModel = toolFolder and toolFolder:FindFirstChild(name)
	if toolModel then
		return toolModel
	end
	return nil
end

local function isWeaponName(name, items)
	local item = items and items[name]
	if item == nil then
		return false
	end
	if item.Type == "Gun" or item.Type == "Tool" then
		return true
	end
	if item.ExplosionDamage ~= nil then
		return true
	end
	if item.Type == "Ammo" and item.AmmoFor == "Rocket" then
		return true
	end
	return false
end

-- Everything the client can prove this player has or researched, as item names:
--   held tool, Using/DamagedBy strings, crafting queue, owned skin weapons,
--   researched blueprints. Each entry carries a model when the game has one.
function GameData.detectItems(player)
	local out = {}
	local seen = {}
	local items = GameData.items()
	if player == nil then
		return out
	end

	local function add(name, source)
		if type(name) ~= "string" or name == "" or seen[name] then
			return
		end
		if not isWeaponName(name, items) and not (items == nil) then
			return
		end
		local model = GameData.itemModel(name)
		if model == nil and items == nil then
			return
		end
		seen[name] = true
		table.insert(out, {
			Name = name,
			Source = source,
			Item = items and items[name] or nil,
			Model = model,
		})
	end

	local settings = player:FindFirstChild("ServerSettings")
	local replicating = settings and settings:FindFirstChild("ReplicatingTool")
	if replicating and replicating:IsA("ObjectValue") then
		local tool = replicating.Value
		if tool ~= nil then
			local skin = tool:FindFirstChild("Skin")
			local skinValue = skin and skin:IsA("ValueBase") and type(skin.Value) == "string" and skin.Value or nil
			local name = tool.Name
			local model = GameData.itemModel(name, skinValue)
			if model ~= nil and not seen[name] then
				seen[name] = true
				table.insert(out, {
					Name = name,
					Source = "held",
					Item = items and items[name] or nil,
					Model = model,
				})
			end
		end
	end

	local using = player:FindFirstChild("Using")
	if using and using:IsA("ValueBase") and type(using.Value) == "string" then
		add(using.Value, "using")
	end
	local damagedBy = player:FindFirstChild("DamagedBy")
	if damagedBy and damagedBy:IsA("ValueBase") and type(damagedBy.Value) == "string" then
		add(damagedBy.Value, "damaged")
	end

	local queue = player:FindFirstChild("CraftingQueue")
	local queueItems = queue and queue:FindFirstChild("Items")
	if queueItems then
		for _, child in ipairs(queueItems:GetChildren()) do
			local name = nil
			if child:IsA("ValueBase") and type(child.Value) == "string" then
				name = child.Value
			elseif child:FindFirstChild("ItemName") then
				name = tostring(child.ItemName.Value)
			end
			add(name, "crafting")
		end
	end

	local skins = player:FindFirstChild("Skins")
	if skins then
		for _, child in ipairs(skins:GetChildren()) do
			add(child.Name, "skin")
		end
	end

	local blueprints = player:FindFirstChild("Blueprints")
	if blueprints then
		for _, child in ipairs(blueprints:GetChildren()) do
			add(child.Name, "research")
		end
	end

	return out
end

-- Storage contents are only replicated after the local client opens a storage
-- (PlayerGui.StorageViews); before that we only know the slot count attribute.
function GameData.storageContents(instance)
	local out = { Known = false, Slots = 0, Items = {} }
	if instance == nil then
		return out
	end
	local slots = instance:GetAttribute("StorageSlots")
	if type(slots) == "number" then
		out.Slots = math.floor(slots)
	end
	local players = service("Players")
	local localPlayer = players and players.LocalPlayer
	local gui = localPlayer and localPlayer:FindFirstChild("PlayerGui")
	local views = gui and gui:FindFirstChild("StorageViews")
	local key = instance:GetAttribute("StorageKey")
	if views and key ~= nil then
		local view = views:FindFirstChild(tostring(key))
		local storage = view and view:FindFirstChild("Storage")
		if storage then
			out.Known = true
			for _, slot in ipairs(storage:GetChildren()) do
				local itemName = slot:FindFirstChild("ItemName")
				local amount = slot:FindFirstChild("Amount")
				if itemName and itemName:IsA("ValueBase") and type(itemName.Value) == "string" and itemName.Value ~= "" then
					table.insert(out.Items, {
						Name = itemName.Value,
						Amount = amount and type(amount.Value) == "number" and math.floor(amount.Value) or 1,
					})
				end
			end
			table.sort(out.Items, function(a, b)
				return a.Name < b.Name
			end)
		end
	end
	return out
end

-- Opened storage views (PlayerGui.StorageViews): each child is keyed by the
-- storage's StorageKey attribute; Storage/SlotN/ItemName/Amount is what the game
-- received when that storage was opened.
function GameData.storageViews(playerGui)
	local views = {}
	if playerGui == nil then
		return views
	end
	local folder = playerGui:FindFirstChild("StorageViews")
	if folder == nil then
		return views
	end
	for _, view in ipairs(folder:GetChildren()) do
		local storage = view:FindFirstChild("Storage")
		if storage then
			local slots = {}
			for _, slot in ipairs(storage:GetChildren()) do
				local itemName = slot:FindFirstChild("ItemName")
				local amount = slot:FindFirstChild("Amount")
				if itemName and itemName:IsA("ValueBase") and type(itemName.Value) == "string" and itemName.Value ~= "" then
					table.insert(slots, {
						Slot = slot.Name,
						Name = itemName.Value,
						Amount = amount and math.floor(tonumber(amount.Value) or 0) or 1,
					})
				end
			end
			table.insert(views, {
				Key = view.Name,
				Slots = slots,
				Object = view,
			})
		end
	end
	table.sort(views, function(a, b)
		return a.Key < b.Key
	end)
	return views
end

function GameData.heliInfo()	local replicated = service("ReplicatedStorage")
	local heli = replicated and replicated:FindFirstChild("PatrolHeli")
	if heli == nil then
		return nil
	end
	local active = attributeOf(heli, "HeliActive") == true
	local position = attributeOf(heli, "HeliPosition")
	local heading = attributeOf(heli, "HeliHeading")
	return {
		Active = active,
		Position = typeof(position) == "Vector3" and position or nil,
		Heading = type(heading) == "number" and heading or nil,
	}
end

function GameData.baseInsideTC(base, position)
	if base == nil or position == nil then
		return nil
	end
	local system = base:FindFirstChild("System")
	local top = system and system:FindFirstChild("Top")
	local bottom = system and system:FindFirstChild("Bot")
	if top == nil or bottom == nil then
		return nil
	end
	local topValue, bottomValue = top.Value, bottom.Value
	if typeof(topValue) ~= "Vector3" or typeof(bottomValue) ~= "Vector3" then
		return nil
	end
	return position.X < topValue.X
		and position.Z < topValue.Z
		and position.Y < topValue.Y
		and position.X > bottomValue.X
		and position.Z > bottomValue.Z
		and position.Y > bottomValue.Y
end

-- players / names --------------------------------------------------------------

function GameData.ownerLabel(userId, players)
	if type(userId) ~= "number" or userId <= 0 then
		return nil
	end
	players = players or service("Players")
	if players then
		local player = players:GetPlayerByUserId(userId)
		if player then
			return player.Name
		end
		for _, other in ipairs(players:GetPlayers()) do
			if other.UserId == userId then
				return other.Name
			end
		end
	end
	return "uid:" .. tostring(userId)
end

-- formatting / status ----------------------------------------------------------

function GameData.formatDuration(seconds)
	local total = math.max(0, math.floor(tonumber(seconds) or 0))
	local days = total // 86400
	local hours = (total % 86400) // 3600
	local minutes = (total % 3600) // 60
	if days > 0 then
		return string.format("%dd %dh", days, hours)
	end
	if hours > 0 then
		return string.format("%dh %02dm", hours, minutes)
	end
	return string.format("%dm", minutes)
end

function GameData.peekStatus()
	local parts = {}
	if cache.items then
		local count = 0
		for _ in pairs(cache.items.Items) do
			count = count + 1
		end
		table.insert(parts, "ItemData " .. count .. " items")
	else
		table.insert(parts, cache.itemsErr and "ItemData error" or "ItemData not loaded")
	end
	if cache.loot then
		table.insert(parts, "LootSettings ok")
	else
		table.insert(parts, cache.lootErr and "LootSettings error" or "LootSettings not loaded")
	end
	return table.concat(parts, " · ")
end

function GameData.statusText()
	local _, itemErr = GameData.itemData()
	local _, lootErr = GameData.lootSettings()
	local text = GameData.peekStatus()
	if itemErr then
		return text .. " · " .. itemErr
	end
	if lootErr then
		return text .. " · " .. lootErr
	end
	return text
end

return GameData
