-- decayclient -- single-line loadstring entry point.
-- Requires an executor environment that provides `loadstring` and `game:HttpGet`.

local CONFIG = {
	-- GitHub account: Yangkai1545, repo: decay-loadstring-client, files at the repo root.
	-- Change this if you fork/rename, or override at runtime:
	--   getgenv().DECAYCLIENT_BASE = "https://raw.githubusercontent.com/<USER>/<REPO>/main/"
	BASE_URL = "https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/",

	FUSION = "fusion-0.3-bundle.lua", -- Fusion 0.3 (v0.3-beta) single-file bundle, returns the Fusion table
	DATA_FEED = "datafeed.lua",       -- dump handoff bus (remotespy / solara-dumper -> client)
	GAME_DATA = "gamedata.lua",       -- ItemData / LootSettings / structure data layer
	UI_LIB = "ui_lib.lua",            -- optional, produced in Phase 3 of ruleprompt.md
	MAIN = "main.lua",                -- optional, produced in Phase 3 of ruleprompt.md

	-- GitHub Raw caches responses for a few minutes. A timestamp query keeps a fresh
	-- push visible immediately; set to false if your executor dislikes query strings.
	NO_CACHE = true,
}

local base = CONFIG.BASE_URL
if getgenv and type(getgenv().DECAYCLIENT_BASE) == "string" then
	base = getgenv().DECAYCLIENT_BASE
end
if base:sub(-1) ~= "/" then
	base = base .. "/"
end

local function urlOf(file)
	if CONFIG.NO_CACHE then
		return base .. file .. "?cb=" .. tostring(os.time())
	end
	return base .. file
end

local function fetch(file)
	local body = game:HttpGet(urlOf(file))
	if type(body) ~= "string" or #body == 0 then
		error("[decayclient] empty response for " .. file .. " (" .. urlOf(file) .. ")", 2)
	end
	return body
end

local function loadModule(file)
	local source = fetch(file)
	local chunk, compileErr = loadstring(source, "=decayclient:" .. file)
	if not chunk then
		error("[decayclient] compile failed for " .. file .. ": " .. tostring(compileErr), 2)
	end
	return chunk()
end

local Fusion = loadModule(CONFIG.FUSION)
if type(Fusion) ~= "table" or type(Fusion.version) ~= "table" then
	error("[decayclient] fusion bundle did not return a Fusion table", 2)
end

if getgenv then
	getgenv().Fusion = Fusion
	getgenv().DecayClientBase = base
end

-- ui_lib.lua / main.lua are loaded only when they exist in the repo, so this
-- bootstrap keeps working before Phase 3 is built.
-- datafeed.lua goes first: dumpers publish into getgenv().DecayFeed and the
-- client UI reads it, so the bus must exist before main.lua builds the panel.
local Feed = nil
local okFeed, feedResult = pcall(loadModule, CONFIG.DATA_FEED)
if okFeed and type(feedResult) == "table" then
	Feed = feedResult
else
	warn("[decayclient] datafeed.lua failed: " .. tostring(feedResult))
end

-- gamedata.lua: read-only item / loot / structure data for the Data tab.
-- It only requires ReplicatedStorage modules when a card asks for them, so a
-- failure here never blocks the rest of the client.
local GameData = nil
local okData, dataResult = pcall(loadModule, CONFIG.GAME_DATA)
if okData and type(dataResult) == "table" then
	GameData = dataResult
	if getgenv then
		getgenv().DecayGameData = GameData
	end
else
	warn("[decayclient] gamedata.lua failed: " .. tostring(dataResult))
end

local UI = nil
local okUI, uiResult = pcall(loadModule, CONFIG.UI_LIB)
if okUI and type(uiResult) == "table" then
	UI = uiResult
	if getgenv then
		getgenv().DecayUI = UI
	end
	local okMain, mainErr = pcall(loadModule, CONFIG.MAIN)
	if not okMain then
		warn("[decayclient] main.lua failed: " .. tostring(mainErr))
	end
end

return {
	Fusion = Fusion,
	UI = UI,
	Feed = Feed,
	GameData = GameData,
	base = base,
	version = tostring(Fusion.version.major) .. "." .. tostring(Fusion.version.minor),
}
