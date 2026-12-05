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

fireButton("Player items (equipped / crafting / research)")
local itemsHeader = findByText("Player items (click a row)")
check(itemsHeader ~= nil, "player items list exists")
local itemsCard = itemsHeader.Parent
check(rowCount(itemsCard) > 0, "player items rows rendered")

local enemyHit = nil
local enemyLoadout = GameData.playerLoadout(Enemy)
check(enemyLoadout ~= nil and enemyLoadout.Equipped == "C4", "loadout reads Enemy C4")
check(enemyLoadout.EquippedTool ~= nil, "loadout returns the equipped tool model")
for _, instance in ipairs(itemsCard:GetDescendants()) do
	if instance.Name == "Hit" and instance.ClassName == "TextButton" then
		enemyHit = instance
		break
	end
end
check(enemyHit ~= nil, "player items row is clickable")
enemyHit.Activated:Fire()

local modelLabel = findByName("ModelLabel")
check(modelLabel ~= nil and type(modelLabel.Text) == "string" and string.find(modelLabel.Text, "C4", 1, true) ~= nil, "model preview switches to Enemy C4")

local detailRowsHeader = findByText("Item intel")
check(detailRowsHeader ~= nil, "item intel list exists")
check(rowCount(detailRowsHeader.Parent) > 0, "item intel rows rendered")

local detectedHeader = findByText("Detected items (click a row)")
check(detectedHeader ~= nil, "detected items list exists")
local detectedCard = detectedHeader.Parent
check(rowCount(detectedCard) >= 2, "detected items include skin/crafting/held items")

local dynamiteHit = nil
for _, instance in ipairs(detectedCard:GetDescendants()) do
	if instance.Name == "Hit" then
		local row = instance.Parent
		for _, child in ipairs(row:GetChildren()) do
			if child.ClassName == "TextLabel" and child.Text == "Dynamite" then
				dynamiteHit = instance
			end
		end
	end
end
check(dynamiteHit ~= nil, "detected Dynamite row exists")
dynamiteHit.Activated:Fire()
check(string.find(modelLabel.Text, "Dynamite", 1, true) ~= nil, "clicking detected item shows its model")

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

-- toast + unload -----------------------------------------------------------------
client.Window:Notify({ Title = "test", Text = "toast" })
RunService.Heartbeat:Fire(0.6)

client.Unload()
check(getgenv().DecayClient == nil, "unload clears getgenv().DecayClient")
check(CoreGui:FindFirstChild("decayclient") == nil, "unload destroys the ScreenGui")

print(string.format("ui smoke: %d checks passed", checks))
