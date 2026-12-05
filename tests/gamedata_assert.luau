-- assertions for gamedata.lua (run after the mock + wrapped module)
local checks = 0
local failures = 0

local function check(condition, message)
	checks += 1
	if not condition then
		failures += 1
		print("FAIL: " .. tostring(message))
	end
end

local function eq(got, want, message)
	checks += 1
	if got ~= want then
		failures += 1
		print(string.format("FAIL: %s (got %s, want %s)", tostring(message), tostring(got), tostring(want)))
	end
end

-- materials / structure health -------------------------------------------------
eq(GameData.materialName("High Quality Metal"), "High Quality Metal", "material HQM")
eq(GameData.materialName("hqm"), "High Quality Metal", "material hqm alias")
eq(GameData.materialName("HighQualityMetal"), "High Quality Metal", "material no-space alias")
eq(GameData.materialName("Wood"), "Wood", "material Wood")
eq(GameData.materialName(""), nil, "material empty")
eq(GameData.structureHP("Stone"), 500, "HP Stone")
eq(GameData.structureHP("Twig"), 25, "HP Twig")
eq(GameData.structureHP("Tier"), nil, "HP unknown")

-- module load ------------------------------------------------------------------
check(GameData.items() ~= nil, "items() loads ItemData")
local names = GameData.itemNames()
check(#names > 0, "itemNames not empty")
local sorted = true
for index = 2, #names do
	if names[index - 1] > names[index] then
		sorted = false
	end
end
check(sorted, "itemNames sorted")

-- recipe -----------------------------------------------------------------------
local c4 = GameData.recipeOf("C4")
check(c4 ~= nil, "recipeOf C4")
eq(#c4.Craft, 3, "C4 has 3 ingredients")
eq(c4.Workbench, 2, "C4 workbench 2")
eq(c4.Research, 250, "C4 research 250")
eq(c4.CraftAmount, 1, "C4 craft amount 1")
eq(GameData.recipeOf("Missing Item"), nil, "recipeOf missing")

-- recursive cost (C4 -> gunpowder -> sulfur/charcoal) --------------------------
local gunpowder = GameData.unitCost("Gunpowder")
eq(gunpowder.Sulfur, 2, "1 gunpowder = 2 sulfur (20 per 10)")
eq(gunpowder.Charcoal, 2, "1 gunpowder = 2 charcoal")
local c4Unit = GameData.unitCost("C4")
eq(c4Unit.Sulfur, 400, "1 C4 = 400 sulfur")
eq(c4Unit.Fuel, 30, "1 C4 = 30 fuel")
eq(c4Unit["High Quality Metal Bar"], 2, "1 C4 = 2 HQM bars")
local twoC4 = GameData.craftCost("C4", 2)
eq(twoC4.Sulfur, 800, "2 C4 = 800 sulfur")
eq(GameData.unitCost("Missing Item"), nil, "unitCost missing")

-- inventory --------------------------------------------------------------------
local inventory = GameData.inventory(fixtures.playerGui)
eq(inventory.Counts.Wood, 150, "inventory Wood")
eq(inventory.Counts.Gunpowder, 260, "inventory Gunpowder")
eq(inventory.Counts.Dynamite, 2, "inventory Dynamite")
eq(inventory.Counts.Scrap, 40, "inventory Scrap")
eq(inventory.Counts.Rope, 4, "inventory Rope")
eq(inventory.Counts["Military Vest"], 1, "inventory armor")
eq(inventory.Counts[""], nil, "inventory ignores empty slot")
eq(#inventory.Slots, 6, "inventory slot count")
local noGui = GameData.inventory(nil)
eq(#noGui.Slots, 0, "inventory nil playerGui")

-- craftable now ----------------------------------------------------------------
local dynamite = GameData.canCraft("Dynamite", inventory.Counts)
check(dynamite ~= nil, "canCraft Dynamite")
eq(dynamite.Crafts, 2, "can craft 2 dynamite")
eq(dynamite.Produced, 2, "dynamite produced 2")
check(dynamite.Ok, "dynamite missing none")
local poor = GameData.canCraft("Dynamite", { Gunpowder = 100, Rope = 4 })
eq(poor.Crafts, 0, "cannot craft dynamite with 100 gunpowder")
eq(#poor.Missing, 1, "one missing ingredient")
eq(poor.Missing[1].Item, "Gunpowder", "missing Gunpowder")
eq(poor.Missing[1].Need, 125, "missing need 125")
eq(poor.Missing[1].Have, 100, "missing have 100")
eq(GameData.canCraft("Scrap", inventory.Counts), nil, "no recipe -> nil")

-- raid math --------------------------------------------------------------------
local stone = GameData.raid("Stone")
check(stone ~= nil, "raid Stone")
eq(stone.HP, 500, "stone HP 500")
local byName = {}
for _, entry in ipairs(stone.Explosives) do
	byName[entry.Item] = entry
end
eq(byName.C4.Count, 2, "stone: 2 C4")
eq(byName.C4.Sulfur, 800, "stone: 800 sulfur for C4")
eq(byName.Dynamite.Count, 5, "stone: 5 dynamite")
eq(byName.Dynamite.Sulfur, 1250, "stone: 1250 sulfur for dynamite")
eq(byName.Rocket.Count, 4, "stone: 4 rockets")
eq(byName.Rocket.Sulfur, 1000, "stone: 1000 sulfur for rockets")
local hqm = GameData.raid("HQM")
eq(hqm.HP, 2000, "HQM HP 2000")
local hqmByName = {}
for _, entry in ipairs(hqm.Explosives) do
	hqmByName[entry.Item] = entry
end
eq(hqmByName.C4.Count, 7, "HQM: 7 C4")
eq(hqmByName.Dynamite.Count, 20, "HQM: 20 dynamite")
local rockFound = false
for _, tool in ipairs(stone.Tools) do
	if tool.Item == "Rock" then
		rockFound = true
		eq(tool.SoftHits, 500, "rock softside hits stone")
	end
end
check(rockFound, "rock listed for stone")
eq(GameData.raid("Nope"), nil, "raid unknown material")

-- loot -------------------------------------------------------------------------
local containers = GameData.lootContainers()
eq(#containers, 2, "loot container count")
eq(containers[1], "Barrel", "loot containers sorted")
local crate = GameData.lootTable("Crate")
check(crate ~= nil, "lootTable Crate")
eq(crate.Rows[1].Item, "Road Signs", "crate top chance item")
eq(crate.Rows[1].Chance, 15, "crate top chance 15")
eq(crate.Rows[2].Item, "Metal Hatchet", "crate second item")
eq(GameData.lootTable("Missing"), nil, "lootTable missing")

-- monuments --------------------------------------------------------------------
local monuments = GameData.monuments(vec3(0, 0, 0))
eq(#monuments, 2, "monument count")
eq(monuments[1].Name, "Gas Station", "nearest monument first")
eq(monuments[1].Info.Crates, 5, "monument crates")
eq(math.floor(monuments[1].Distance + 0.5), 14, "monument distance rounded")

-- tech tree / research ---------------------------------------------------------
local tech = GameData.techTree()
eq(#tech.Tier1, 2, "tier 1 groups")
eq(tech.Tier1[1].Items[1].Research, 125, "tier 1 research cost")
eq(tech.Tier2[1].Items[1].Name, "C4", "tier 2 first item")
local researched = GameData.researched(fixtures.Tester)
check(researched.Dynamite == true, "researched Dynamite")
check(researched.C4 == nil, "C4 not researched")

-- structure info ---------------------------------------------------------------
local info = GameData.structureInfo(fixtures.wall)
eq(info.Material, "Stone", "structure material")
eq(info.Health, 320, "structure health")
eq(info.Max, 500, "structure max health")
eq(info.DestroyTimer, 3600, "structure destroy timer")
eq(info.Stability, 100, "structure stability")
eq(info.OwnerId, 555, "structure owner id")
check(info.RecentlyDamaged == true, "structure recently damaged")
eq(GameData.structureInfo(nil), nil, "structureInfo nil")

-- base TC range ----------------------------------------------------------------
check(GameData.baseInsideTC(fixtures.baseClaim, vec3(0, 0, 0)) == true, "inside TC")
check(GameData.baseInsideTC(fixtures.baseClaim, vec3(200, 0, 0)) == false, "outside TC")
eq(GameData.baseInsideTC(nil, vec3(0, 0, 0)), nil, "no base TC")

-- heli / owner / duration ------------------------------------------------------
local heli = GameData.heliInfo()
check(heli ~= nil, "heli info")
check(heli.Active == true, "heli active")
eq(heli.Heading, 90, "heli heading")
check(typeof(heli.Position) == "Vector3", "heli position type")
eq(GameData.ownerLabel(555), "Tester", "owner label known")
eq(GameData.ownerLabel(999), "uid:999", "owner label unknown")
eq(GameData.ownerLabel(0), nil, "owner label zero")
eq(GameData.formatDuration(90061), "1d 1h", "format days")
eq(GameData.formatDuration(3720), "1h 02m", "format hours")
eq(GameData.formatDuration(90), "1m", "format minutes")
check(string.find(GameData.peekStatus(), "ItemData", 1, true) ~= nil, "peekStatus has ItemData")

-- failure path -----------------------------------------------------------------
fixtures.ReplicatedStorage:Remove(fixtures.itemModule)
GameData.reset()
local missing, err = GameData.itemData()
check(missing == nil, "itemData nil when module missing")
check(type(err) == "string" and #err > 0, "itemData error text")
fixtures.ReplicatedStorage:Add(fixtures.itemModule)
GameData.reset()
check(GameData.items() ~= nil, "items reload after reset")

if failures > 0 then
	error(string.format("gamedata tests: %d/%d checks failed", failures, checks), 0)
end
print(string.format("gamedata tests: %d checks passed", checks))
