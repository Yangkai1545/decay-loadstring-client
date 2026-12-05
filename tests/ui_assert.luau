-- UI smoke test: build the real ui_lib + main.lua on the mock datamodel,
-- exercise the Data tab, ESP toggles and the heartbeat, then unload.

local checks = 0
local function check(condition, message)
	checks += 1
	if not condition then
		error("FAIL: " .. tostring(message), 0)
	end
end

local function walk(root, fn)
	fn(root)
	for _, child in ipairs(root:GetChildren()) do
		walk(child, fn)
	end
end

local function findByText(text)
	local found = nil
	walk(CoreGui, function(instance)
		if found == nil and instance.Text == text then
			found = instance
		end
	end)
	return found
end

local function findByName(name)
	local found = nil
	walk(CoreGui, function(instance)
		if found == nil and instance.Name == name then
			found = instance
		end
	end)
	return found
end

local function findLabelStarting(prefix)
	local found = nil
	walk(CoreGui, function(instance)
		if found == nil and type(instance.Text) == "string" and string.sub(instance.Text, 1, #prefix) == prefix then
			found = instance
		end
	end)
	return found
end

local function findIn(root, predicate)
	local found = nil
	walk(root, function(instance)
		if found == nil and predicate(instance) then
			found = instance
		end
	end)
	return found
end

local function countIn(root, predicate)
	local count = 0
	walk(root, function(instance)
		if predicate(instance) then
			count += 1
		end
	end)
	return count
end

local function fireButton(text)
	local label = findByText(text)
	check(label ~= nil, "button label: " .. text)
	local card = label.Parent
	check(card ~= nil, "button card: " .. text)
	card.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
	return card
end

local function rowCount(card)
	local count = 0
	if card == nil then
		return 0
	end
	for _, instance in ipairs(card:GetDescendants()) do
		if string.match(instance.Name, "^Row%d+$") then
			count += 1
		end
	end
	return count
end

local function activateOption(accordionTitle, optionText)
	local label = findByText(accordionTitle)
	check(label ~= nil, "accordion label: " .. accordionTitle)
	local card = label.Parent
	local target = nil
	walk(card, function(instance)
		if instance.ClassName == "TextButton" then
			for _, child in ipairs(instance:GetChildren()) do
				if child.ClassName == "TextLabel" and child.Text == optionText then
					target = instance
				end
			end
		end
	end)
	check(target ~= nil, "option: " .. accordionTitle .. " -> " .. optionText)
	target.Activated:Fire()
end

local function fireSegment(title, optionText)
	local label = findByText(title)
	check(label ~= nil, "segment card: " .. title)
	local target = nil
	walk(label.Parent, function(instance)
		if instance.ClassName == "TextButton" and string.match(instance.Name, "^Segment%d+$") then
			for _, child in ipairs(instance:GetChildren()) do
				if child.ClassName == "TextLabel" and child.Text == optionText then
					target = instance
				end
			end
		end
	end)
	check(target ~= nil, "segment option: " .. title .. " -> " .. optionText)
	target.Activated:Fire()
end

local function slotCount(card)
	local count = 0
	for _, instance in ipairs(card:GetDescendants()) do
		if instance.ClassName == "TextButton" and string.match(instance.Name, "^Slot%d+$") then
			count += 1
		end
	end
	return count
end

local function firstSlotName(card)
	for _, instance in ipairs(card:GetDescendants()) do
		if instance.ClassName == "TextButton" and string.match(instance.Name, "^Slot%d+$") then
			for _, child in ipairs(instance:GetChildren()) do
				if child.ClassName == "TextLabel" and child.Name == "Name" then
					return child.Text
				end
			end
		end
	end
	return nil
end

-- shell ------------------------------------------------------------------------
check(client ~= nil and client.Window ~= nil, "main returned a window")
check(client.Window.Width == 760, "window starts at 760 wide")
check(findByText("[F2]") ~= nil, "keybind pill shows [F2]")
check(findByName("Search") ~= nil, "quick search input exists")
check(findByName("Sidebar") ~= nil, "B1 sidebar exists")
check(findByName("ActivePill") ~= nil, "sidebar active pill exists")

local dataStatus = findByText("Data: not loaded — press Load data")
check(dataStatus ~= nil, "Data status label exists")

-- heartbeat + world ESP toggles ------------------------------------------------
RunService.Heartbeat:Fire(0.2)
RunService.Heartbeat:Fire(0.6)

fireButton("Player ESP")
RunService.Heartbeat:Fire(0.2)
RunService.Heartbeat:Fire(1.1)
fireButton("Player ESP")

fireButton("Structure ESP")
RunService.Heartbeat:Fire(3.2)
fireButton("Structure ESP")

-- load the data layer ----------------------------------------------------------
fireButton("Load item / loot data")
check(string.find(tostring(dataStatus.Text), "ItemData", 1, true) ~= nil, "ItemData loaded into status")

-- recipes ----------------------------------------------------------------------
local recipeHeader = findByText("Items (click a row)")
check(recipeHeader ~= nil, "recipe list exists")
local recipeCard = recipeHeader.Parent
check(rowCount(recipeCard) > 0, "recipe rows rendered")

local firstHit = nil
for _, instance in ipairs(recipeCard:GetDescendants()) do
	if instance.Name == "Hit" and instance.ClassName == "TextButton" then
		firstHit = instance
		break
	end
end
check(firstHit ~= nil, "recipe row is clickable")
firstHit.Activated:Fire()

local detailHeader = findByText("Item detail")
check(detailHeader ~= nil, "detail list exists")
check(rowCount(detailHeader.Parent) > 2, "detail rows populated after click")

fireButton("Scan craftable now")
local craftHeader = findByText("Craftable now (carried)")
check(craftHeader ~= nil, "craftable list exists")
check(rowCount(craftHeader.Parent) >= 1, "craftable rows rendered")

-- raid -------------------------------------------------------------------------
activateOption("Raid target", "Metal")
check(findLabelStarting("Raid: Metal") ~= nil, "raid note switched to Metal")
local raidHeader = findByText("Raid · explosives")
check(raidHeader ~= nil, "raid explosives list exists")
check(rowCount(raidHeader.Parent) > 0, "raid explosives rows rendered")

-- research + loot ---------------------------------------------------------------
activateOption("Research tier", "Tier 2")
local researchHeader = findByText("Research (unresearched first)")
check(researchHeader ~= nil, "research list exists")
check(rowCount(researchHeader.Parent) > 0, "research rows rendered")

local lootHeader = findByText("Loot table")
check(lootHeader ~= nil, "loot list exists after load")
check(rowCount(lootHeader.Parent) > 0, "loot rows rendered")
check(findByText("Loot container") ~= nil, "loot container accordion exists")

-- base scan ---------------------------------------------------------------------
fireButton("Scan nearest base")
local baseHeader = findByText("Nearest Base")
check(baseHeader ~= nil, "base list exists")
check(rowCount(baseHeader.Parent) > 0, "base rows rendered without a base")

-- quick search ------------------------------------------------------------------
local search = findByName("Search")
local playerEspCard = findByText("Player ESP").Parent
search.Text = "raid"
search:GetPropertyChangedSignal("Text"):Fire()
check(playerEspCard.Visible == false, "search hides non-matching card")
search.Text = ""
search:GetPropertyChangedSignal("Text"):Fire()
check(playerEspCard.Visible == true, "clearing search restores cards")

-- accordion expand layout ------------------------------------------------------
local targetLabel = findByText("Target priority")
check(targetLabel ~= nil, "accordion header label exists")
check(targetLabel.Size.Y.Offset == 52, "accordion header keeps its 52px row")
local accordionCard = targetLabel.Parent
check(accordionCard.Size.Y.Offset == 52, "accordion starts collapsed")
accordionCard.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
check(accordionCard.Size.Y.Offset > 52, "accordion card expands")
check(targetLabel.Size.Y.Offset == 52, "header stays 52px after expand")
accordionCard.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
check(accordionCard.Size.Y.Offset == 52, "accordion card closes")

-- held item model + player items -------------------------------------------------
fireButton("Held item model (world)")
RunService.Heartbeat:Fire(2.1)
local heldBillboard = findIn(Workspace, function(instance)
	return instance.Name == "decay_held"
end)
check(heldBillboard ~= nil, "held item model billboard built for Enemy")
check(heldBillboard:FindFirstChild("Model") ~= nil, "held model has a ViewportFrame")

local enemyLoadout = GameData.playerLoadout(Enemy)
check(enemyLoadout ~= nil and enemyLoadout.Equipped == "C4", "loadout reads Enemy C4")
check(enemyLoadout.EquippedTool ~= nil, "loadout returns the equipped tool model")
check(#GameData.detectItems(Enemy) >= 2, "detectItems finds held/skin/crafting items")

local targetHeader = findByText("Players (click to target)")
check(targetHeader ~= nil, "items tab target list exists")
local targetCard = targetHeader.Parent
check(rowCount(targetCard) > 0, "target rows rendered")

local enemyHit = nil
for _, instance in ipairs(targetCard:GetDescendants()) do
	if instance.Name == "Hit" then
		for _, child in ipairs(instance.Parent:GetChildren()) do
			if child.ClassName == "TextLabel" and child.Text == "Enemy" then
				enemyHit = instance
			end
		end
	end
end
check(enemyHit ~= nil, "Enemy target row is clickable")
enemyHit.Activated:Fire()

local targetLabel = findByName("ItemsTarget")
check(targetLabel ~= nil and string.find(targetLabel.Text, "Enemy", 1, true) ~= nil, "items tab target switches to Enemy")

local slotHeader = findByText("Detected items (danger outline)")
check(slotHeader ~= nil, "slot grid exists")
local slotCard = slotHeader.Parent
local slots = {}
for _, instance in ipairs(slotCard:GetDescendants()) do
	if instance.ClassName == "TextButton" and string.match(instance.Name, "^Slot%d+$") then
		table.insert(slots, instance)
	end
end
check(#slots >= 2, "slot grid contains held/skin/crafting items")
check(slots[1]:FindFirstChild("DangerBar") ~= nil, "slots carry a danger highlight")

local dynamiteSlot = nil
for _, slot in ipairs(slots) do
	for _, child in ipairs(slot:GetChildren()) do
		if child.ClassName == "TextLabel" and child.Text == "Dynamite" then
			dynamiteSlot = slot
		end
	end
end
check(dynamiteSlot ~= nil, "Dynamite slot exists")
dynamiteSlot.Activated:Fire()
local modelLabel = findByName("ModelLabel")
check(modelLabel ~= nil and string.find(modelLabel.Text, "Dynamite", 1, true) ~= nil, "slot click shows the item model")

local infoHeader = findByText("Item info")
check(infoHeader ~= nil and rowCount(infoHeader.Parent) > 0, "item info rows rendered")

-- respawn + join recovery ---------------------------------------------------------
fireButton("Player ESP")
local newCharacter = makeCharacter("Enemy", Vector3.new(60, 0, 60))
Enemy.Character = newCharacter
Enemy.CharacterAdded:Fire(newCharacter)
local Newbie = addMockPlayer("Newbie", 888, Vector3.new(80, 0, 80))
RunService.Heartbeat:Fire(1.6)

local espCount = countIn(Workspace, function(instance)
	return instance.Name == "decay_esp"
end)
check(espCount >= 2, "ESP rebuilt for respawned Enemy and joined Newbie")

local enemyEsp = findIn(Enemy.Character, function(instance)
	return instance.Name == "decay_esp"
end)
check(enemyEsp ~= nil, "respawned Enemy has a fresh ESP billboard")

local heldCount = countIn(Workspace, function(instance)
	return instance.Name == "decay_held"
end)
check(heldCount >= 1, "held model rebuilt after respawn")

-- fullbright persistence ---------------------------------------------------------
local atmosphere = Instance.new("Atmosphere")
atmosphere.Name = "Atmosphere"
atmosphere.Density = 0.4
atmosphere.Parent = Lighting
Lighting.Brightness = 1

fireButton("Fullbright (persistent, removes atmosphere)")
check(atmosphere.Parent == nil, "fullbright removes Atmosphere")
check(Lighting.Brightness == 3, "fullbright sets Brightness 3")
check(Lighting.GlobalShadows == false, "fullbright disables shadows")

Lighting.Brightness = 1
Lighting:GetPropertyChangedSignal("Brightness"):Fire()
check(Lighting.Brightness == 3, "fullbright re-applies after game change")

local newAtmosphere = Instance.new("Atmosphere")
newAtmosphere.Name = "Atmosphere2"
newAtmosphere.Parent = Lighting
Lighting.ChildAdded:Fire(newAtmosphere)
check(newAtmosphere.Parent == nil, "fullbright removes a newly added Atmosphere")

fireButton("Fullbright (persistent, removes atmosphere)")
check(atmosphere.Parent == Lighting, "fullbright restores the original Atmosphere")
check(Lighting.Brightness == 1, "fullbright restores Brightness")

-- ESP text size + line of sight rays ----------------------------------------------
local espBillboard = findIn(Workspace, function(instance)
	return instance.Name == "decay_esp"
end)
check(espBillboard ~= nil, "player ESP billboard exists for text size test")
local textConstraint = nil
for _, instance in ipairs(espBillboard:GetDescendants()) do
	if instance.ClassName == "UITextSizeConstraint" then
		textConstraint = instance
	end
end
check(textConstraint ~= nil and textConstraint.MaxTextSize == 9, "default ESP text size is 9")

fireButton("Line of sight rays (enemies)")
RunService.Heartbeat:Fire(0.3)
local losPart = findIn(Workspace, function(instance)
	return instance.Name == "decay_los"
end)
check(losPart ~= nil, "line of sight ray is drawn for the enemy")
local losBillboard = findIn(losPart, function(instance)
	return instance.Name == "decay_los_label"
end)
check(losBillboard ~= nil, "line of sight label exists")
local losText = findIn(losBillboard, function(instance)
	return instance.ClassName == "TextLabel"
end)
check(losText ~= nil, "line of sight text exists")

local blocker = Instance.new("Part")
blocker.Name = "Wall1"
Workspace.mockHit = blocker
local mockHitResult = Workspace:Raycast()
check(mockHitResult ~= nil, "mock raycast returns the blocker")
RunService.Heartbeat:Fire(0.3)
check(string.find(losText.Text, "BLOCKED", 1, true) ~= nil, "line of sight says BLOCKED")
check(string.find(losText.Text, "Wall1", 1, true) ~= nil, "line of sight names the blocker")
check(losText.Visible == true, "blocked label is visible")

Workspace.mockHit = nil
RunService.Heartbeat:Fire(0.3)
check(losText.Visible == false, "clear line hides the blocker label")

fireButton("Line of sight rays (enemies)")
RunService.Heartbeat:Fire(0.3)
check(findIn(Workspace, function(instance)
	return instance.Name == "decay_los"
end) == nil, "turning rays off removes the lines")

-- resources / loot / raid tabs -----------------------------------------------------
local resHeader = findLabelStarting("Resources nearby")
check(resHeader ~= nil, "resources tab list exists")
check(rowCount(resHeader.Parent) >= 2, "resources summary rows rendered")

local lootPickHeader = findLabelStarting("Pick an item to find")
check(lootPickHeader ~= nil, "loot item picker exists")
local lootPickCard = lootPickHeader.Parent
local roadSignsSlot = nil
for _, instance in ipairs(lootPickCard:GetDescendants()) do
	if instance.ClassName == "TextButton" and string.match(instance.Name, "^Slot%d+$") then
		for _, child in ipairs(instance:GetChildren()) do
			if child.ClassName == "TextLabel" and child.Text == "Road Signs" then
				roadSignsSlot = instance
			end
		end
	end
end
check(roadSignsSlot ~= nil, "loot filter has the Road Signs slot")
roadSignsSlot.Activated:Fire()
local lootFilterLabel = findByName("LootFilter")
check(lootFilterLabel ~= nil and string.find(lootFilterLabel.Text, "Road Signs", 1, true) ~= nil, "loot filter tracks Road Signs")

local ropeSlot = nil
for _, instance in ipairs(lootPickCard:GetDescendants()) do
	if instance.ClassName == "TextButton" and string.match(instance.Name, "^Slot%d+$") then
		for _, child in ipairs(instance:GetChildren()) do
			if child.ClassName == "TextLabel" and child.Text == "Rope" then
				ropeSlot = instance
			end
		end
	end
end
check(ropeSlot ~= nil, "loot filter has the Rope slot")
ropeSlot.Activated:Fire()
check(string.find(lootFilterLabel.Text, "Rope", 1, true) ~= nil, "loot filter multi-select adds Rope")

fireButton("Raid ESP (all storage / loot in map)")
RunService.Heartbeat:Fire(3.2)
local raidEspCount = countIn(Workspace, function(instance)
	return instance.Name == "decay_raid_esp"
end)
check(raidEspCount >= 2, "raid ESP marks all map storage/containers")
fireButton("Raid ESP (all storage / loot in map)")
RunService.Heartbeat:Fire(3.2)
check(countIn(Workspace, function(instance)
	return instance.Name == "decay_raid_esp"
end) == 0, "raid ESP clears when off")

local containersHeader = findLabelStarting("Containers nearby")
check(containersHeader ~= nil, "loot containers list exists")
check(rowCount(containersHeader.Parent) > 0, "filtered loot containers rendered")
local containerHit = nil
for _, instance in ipairs(containersHeader.Parent:GetDescendants()) do
	if instance.Name == "Hit" then
		containerHit = instance
		break
	end
end
check(containerHit ~= nil, "container row clickable")
containerHit.Activated:Fire()
local lootTableHeader = findByText("Loot table (click a container)")
check(lootTableHeader ~= nil and rowCount(lootTableHeader.Parent) > 0, "loot table shown")
check(findByText("★ Road Signs ×2") ~= nil or findLabelStarting("★ Road Signs") ~= nil, "loot table marks the tracked item")
fireButton("Clear loot filter")

local lootSearchHeader = findLabelStarting("Search items")
check(lootSearchHeader ~= nil, "loot search bar exists")
local lootSearchInput = findIn(lootSearchHeader.Parent, function(instance)
	return instance.ClassName == "TextBox"
end)
check(lootSearchInput ~= nil, "loot search input is a text box")
lootSearchInput.Text = "Rope"
local lootPickHeaderFiltered = findLabelStarting("Pick an item to find")
check(slotCount(lootPickHeaderFiltered.Parent) == 1, "loot search filters the picker")
check(firstSlotName(lootPickHeaderFiltered.Parent) == "Rope", "loot search keeps only Rope")
fireButton("Select all shown items")
check(string.find(lootFilterLabel.Text, "Rope", 1, true) ~= nil, "select all shown selects the visible item")
lootSearchInput.Text = ""
check(slotCount(lootPickHeaderFiltered.Parent) > 1, "clearing search restores the picker")
fireButton("Clear loot filter")

local function cardCount(card)
	local count = 0
	for _, instance in ipairs(card:GetDescendants()) do
		if instance.ClassName == "TextButton" and string.match(instance.Name, "^ItemCard%d+$") then
			count += 1
		end
	end
	return count
end

local basesHeader = findLabelStarting("Base claims")
check(basesHeader ~= nil, "raid base cards exist")
check(cardCount(basesHeader.Parent) > 0, "raid base cards rendered")
local baseCard = nil
for _, instance in ipairs(basesHeader.Parent:GetDescendants()) do
	if instance.ClassName == "TextButton" and string.match(instance.Name, "^ItemCard%d+$") then
		baseCard = instance
		break
	end
end
check(baseCard ~= nil, "base card clickable")
baseCard.Activated:Fire()
check(findByText("Metal structures") ~= nil, "base hover shows Metal structures")
check(findByText("Upkeep left") ~= nil, "base hover shows upkeep")

local boxesHeader = findLabelStarting("Boxes in map")
check(boxesHeader ~= nil and cardCount(boxesHeader.Parent) > 0, "map box cards listed")
local boxCard = nil
for _, instance in ipairs(boxesHeader.Parent:GetDescendants()) do
	if instance.ClassName == "TextButton" and string.match(instance.Name, "^ItemCard%d+$") then
		for _, child in ipairs(instance:GetChildren()) do
			if child.ClassName == "TextLabel" and child.Name == "Title" and child.Text == "Wooden Crate" then
				boxCard = instance
			end
		end
	end
end
check(boxCard ~= nil, "Wooden Crate card clickable")
boxCard.Activated:Fire()
check(findByText("Rifle Bullet") ~= nil, "box hover shows a known item")
check(findByText("x50") ~= nil, "box hover shows item amount")

local function findCardByTitle(title)
	for _, instance in ipairs(findLabelStarting("Boxes in map").Parent:GetDescendants()) do
		if instance.ClassName == "TextButton" and string.match(instance.Name, "^ItemCard%d+$") then
			for _, child in ipairs(instance:GetChildren()) do
				if child.ClassName == "TextLabel" and child.Name == "Title" and child.Text == title then
					return instance
				end
			end
		end
	end
	return nil
end

local militaryCard = findCardByTitle("Military Crate")
check(militaryCard ~= nil, "loot container appears as a card")
militaryCard.Activated:Fire()
check(findByText("Rope") ~= nil, "loot card hover shows loot table item")
local selectedMilitary = findCardByTitle("Military Crate")
local selectedBar = selectedMilitary and findIn(selectedMilitary, function(instance)
	return instance.Name == "SelectedBar"
end)
check(selectedBar ~= nil, "clicked box card is highlighted")

-- base ESP / filter / target -----------------------------------------------------
fireButton("Base Claim ESP (range + materials)")
RunService.Heartbeat:Fire(3.2)
local baseEspBillboard = findIn(Workspace, function(instance)
	return instance.Name == "decay_base_esp"
end)
check(baseEspBillboard ~= nil, "base claim ESP exists")
local baseEspText = findIn(baseEspBillboard, function(instance)
	return instance.ClassName == "TextLabel"
end)
check(baseEspText ~= nil and string.find(baseEspText.Text, "m", 1, true) ~= nil, "base ESP shows range")
check(string.find(baseEspText.Text, "HQM", 1, true) ~= nil, "base ESP shows HQM count")
check(string.find(baseEspText.Text, "TARGET", 1, true) ~= nil, "base ESP marks the target")
RunService.Heartbeat:Fire(0.4)
check(findIn(Workspace, function(instance)
	return instance.Name == "decay_base_target_beam"
end) ~= nil, "target beam connects player to base")

local hqmChip = nil
walk(CoreGui, function(instance)
	if instance.ClassName == "TextButton" and instance.Name:match("^Chip") then
		for _, child in ipairs(instance:GetChildren()) do
			if child.ClassName == "TextLabel" and child.Text == "HQM" then
				hqmChip = instance
			end
		end
	end
end)
check(hqmChip ~= nil, "HQM filter chip exists")
hqmChip.Activated:Fire()
local baseListHeader = findLabelStarting("Base claims")
check(cardCount(baseListHeader.Parent) == 1, "HQM filter hides bases without HQM")
fireButton("Clear base filter")
check(cardCount(baseListHeader.Parent) == 2, "clear base filter restores both bases")

fireButton("Clear base target")
RunService.Heartbeat:Fire(0.4)
check(findIn(Workspace, function(instance)
	return instance.Name == "decay_base_target_beam"
end) == nil, "clear target removes the beam")
fireButton("Base Claim ESP (range + materials)")
RunService.Heartbeat:Fire(3.2)
check(countIn(Workspace, function(instance)
	return instance.Name == "decay_base_esp"
end) == 0, "base ESP clears when off")

local raidSearchHeader = findLabelStarting("Search raid items")
check(raidSearchHeader ~= nil, "raid search bar exists")
local raidSearchInput = findIn(raidSearchHeader.Parent, function(instance)
	return instance.ClassName == "TextBox"
end)
raidSearchInput.Text = "Rope"
local raidPickHeader = findLabelStarting("Items to find (multi-select)")
check(slotCount(raidPickHeader.Parent) == 1, "raid search filters the picker")
fireButton("Select all shown raid items")
local raidFilterLabel = findByName("RaidFilter")
check(raidFilterLabel ~= nil and string.find(raidFilterLabel.Text, "Rope", 1, true) ~= nil, "raid select-all selects the visible item")
raidSearchInput.Text = ""
fireButton("Clear raid item filter")

-- steady aim + esp distance -------------------------------------------------------
fireButton("Steady aim (no sway / recoil)")
RunService.Heartbeat:Fire(0.2)
check(viewModel:GetAttribute("ScopeSwayAmount") == 0, "steady aim zeroes scope sway")
check(viewModel:GetAttribute("RecoilMultiplier") == 0, "steady aim zeroes recoil multiplier")
check(headBob.Disabled == true, "steady aim disables HeadBob")
fireButton("Steady aim (no sway / recoil)")
check(headBob.Disabled == false, "steady aim restores HeadBob when off")

local distanceBillboard = findIn(Workspace, function(instance)
	return instance.Name == "decay_esp"
end)
check(distanceBillboard ~= nil and distanceBillboard.MaxDistance == 600, "player ESP uses the default 600 distance")

-- inventory / storage sort -------------------------------------------------------
local function firstSlotName(card)
	for _, instance in ipairs(card:GetDescendants()) do
		if instance.ClassName == "TextButton" and string.match(instance.Name, "^Slot%d+$") then
			for _, child in ipairs(instance:GetChildren()) do
				if child.ClassName == "TextLabel" and child.Name == "Name" then
					return child.Text
				end
			end
		end
	end
	return nil
end

local invHeader = findByText("My inventory (sorted)")
check(invHeader ~= nil, "inventory sort grid exists")
check(firstSlotName(invHeader.Parent) == "Dynamite", "inventory default sort is Name A-Z")

fireSegment("Inventory sort", "Amt ↓")
local invHeader2 = findByText("My inventory (sorted)")
check(firstSlotName(invHeader2.Parent) == "Gunpowder", "inventory sort by amount high-low works")

local storageHeader = findByText("Opened storages (click)")
check(storageHeader ~= nil, "opened storage list exists")
local storageHit = nil
for _, instance in ipairs(storageHeader.Parent:GetDescendants()) do
	if instance.Name == "Hit" then
		for _, child in ipairs(instance.Parent:GetChildren()) do
			if child.ClassName == "TextLabel" and child.Text == "crate1" then
				storageHit = instance
			end
		end
	end
end
check(storageHit ~= nil, "opened storage row clickable")
storageHit.Activated:Fire()

local storageGridHeader = findByText("Storage slots (sorted)")
check(storageGridHeader ~= nil, "storage sort grid exists")
check(firstSlotName(storageGridHeader.Parent) == "Rifle Bullet", "storage slots render sorted item")

-- toast + unload -----------------------------------------------------------------client.Window:Notify({ Title = "test", Text = "toast" })
RunService.Heartbeat:Fire(0.6)

client.Unload()
check(getgenv().DecayClient == nil, "unload clears getgenv().DecayClient")
check(CoreGui:FindFirstChild("decayclient") == nil, "unload destroys the ScreenGui")

print(string.format("ui smoke: %d checks passed", checks))
