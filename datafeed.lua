--!nonstrict
--[[
	decayfeed -- dump handoff bus for the decay workspace (contract v1)

	Problem it solves
	  remotespy and solara-dumper finish a dump, the client never hears about it.
	  This module is the one place both sides agree on.

	Producers (any script that finishes a dump)
	  remotespy      -> source "remotespy",     kind "scripts"
	  solara-dumper  -> source "solara-dumper", kind "dump"
	  PC tools       -> append one line to decayfeed/index.tsv (same format)

	Consumers
	  decayclient -> Utility tab, "Dump feed" card + a notice when something new
	                shows up, plus getgenv().DecayFeed for other scripts.

	Two channels

	  1. Live, same session (instant, no disk needed):
	       getgenv().DecayFeed.publish(source, { kind=, summary=, detail= })
	     A dumper calls this when the client is already running.

	  2. File, survives scripts / sessions / the PC:
	       <executor workspace>/decayfeed/index.tsv
	         #decayfeed v1
	         <epoch> \t <source> \t <kind> \t <summary> \t <detail>
	     Append-only, newest last. Producers append raw lines when the client is
	     not running; the hub parses them on boot and on rescan (every few
	     seconds), so a dump made in an earlier session still shows up.

	Every filesystem call is pcall-guarded. With no filesystem (writefile
	missing) the hub still works in memory for the current session.

	API
	  Feed.publish(source, opts)   -> entry | nil      opts: kind, summary, detail, at, persist
	  Feed.list()                  -> entries, newest first
	  Feed.latest(source)          -> entry | nil
	  Feed.count()                 -> number
	  Feed.rescan()                -> number of entries added from disk
	  Feed.unseen()                -> entries newer than the seen mark
	  Feed.markSeen([at])
	  Feed.statusText()            -> one line for the UI
	  Feed.rows(limit)             -> { { Left=, Right=, LeftColor= }, ... }
	  Feed.onChanged(fn)           -> { disconnect() }, fn(entry, feed)
	  Feed.hasFS()                 -> boolean
]]

local Feed = {}

Feed.version = 1
Feed.Dir = "decayfeed"
Feed.Index = "decayfeed/index.tsv"
Feed.SeenPath = "decayfeed/seen.txt"
Feed.Max = 60           -- entries kept in memory
Feed.MaxFileBytes = 96 * 1024 -- rotate the append-only file above this

Feed.entries = {}       -- newest first
Feed.listeners = {}
Feed.seenAt = 0

local byKey = {}

local function sanitize(value)
	return (tostring(value or ""):gsub("[\t\r\n]+", " "))
end

local function timeText(at)
	return os.date("%Y-%m-%d %H:%M:%S", at)
end

local function keyOf(entry)
	return table.concat({ entry.source, tostring(entry.at), entry.summary }, "|")
end

local function makeEntry(source, kind, summary, detail, at)
	local stamp = tonumber(at) or os.time()
	local entry = {
		at = stamp,
		atText = timeText(stamp),
		source = sanitize(source),
		kind = sanitize(kind or "dump"),
		summary = sanitize(summary),
		detail = sanitize(detail),
	}
	entry.key = keyOf(entry)
	return entry
end

---------------------------------------------------------------------------
-- filesystem (all optional)
---------------------------------------------------------------------------

function Feed.hasFS()
	return type(writefile) == "function" and type(readfile) == "function"
end

local function readText(path)
	if type(readfile) ~= "function" then
		return nil
	end
	local ok, data = pcall(readfile, path)
	if ok and type(data) == "string" then
		return data
	end
	return nil
end

local function writeText(path, text)
	if type(writefile) ~= "function" then
		return false
	end
	if type(makefolder) == "function" then
		pcall(makefolder, Feed.Dir)
	end
	local ok = pcall(writefile, path, text)
	return ok
end

local function appendText(path, text)
	if type(appendfile) == "function" then
		if pcall(appendfile, path, text) then
			return true
		end
	end
	local existing = readText(path) or "#decayfeed v1\n"
	return writeText(path, existing .. text)
end

---------------------------------------------------------------------------
-- parse / merge
---------------------------------------------------------------------------

-- "a<TAB>b<TAB>" -> {"a","b"}; no string.split dependency.
local function splitFields(line)
	local out = {}
	for field in (line .. "\t"):gmatch("([^\t]*)\t") do
		out[#out + 1] = field
	end
	return out
end

function Feed.parse(text)
	local list = {}
	if type(text) ~= "string" or #text == 0 then
		return list
	end
	for line in text:gmatch("[^\r\n]+") do
		if line:sub(1, 1) ~= "#" then
			local fields = splitFields(line)
			local at = tonumber(fields[1])
			local source = fields[2]
			if at and source and source ~= "" then
				list[#list + 1] = makeEntry(source, fields[3], fields[4], fields[5], at)
			end
		end
	end
	return list
end

local function insertEntry(entry)
	if entry == nil or byKey[entry.key] then
		return false
	end
	byKey[entry.key] = entry
	table.insert(Feed.entries, 1, entry)
	while #Feed.entries > Feed.Max do
		local dropped = table.remove(Feed.entries)
		byKey[dropped.key] = nil
	end
	return true
end

local function fire(entry)
	local snapshot = {}
	for index, fn in ipairs(Feed.listeners) do
		snapshot[index] = fn
	end
	for _, fn in ipairs(snapshot) do
		pcall(fn, entry, Feed)
	end
end

---------------------------------------------------------------------------
-- write side
---------------------------------------------------------------------------

local function entryLine(entry)
	return table.concat({ tostring(entry.at), entry.source, entry.kind, entry.summary, entry.detail }, "\t") .. "\n"
end

function Feed.persist(entry)
	if not Feed.hasFS() then
		return false
	end
	local line = entryLine(entry)
	local existing = readText(Feed.Index)
	if type(existing) ~= "string" or #existing == 0 then
		return writeText(Feed.Index, "#decayfeed v1\n" .. line)
	end
	if existing:sub(1, 1) ~= "#" then
		existing = "#decayfeed v1\n" .. existing
	end
	if #existing > Feed.MaxFileBytes then
		-- rotate: keep the newest 200 records plus this one
		local lines = {}
		for old in existing:gmatch("[^\r\n]+") do
			if old:sub(1, 1) ~= "#" then
				lines[#lines + 1] = old
			end
		end
		local first = math.max(1, #lines - 199)
		local kept = { "#decayfeed v1" }
		for index = first, #lines do
			kept[#kept + 1] = lines[index]
		end
		kept[#kept + 1] = (line:gsub("\n$", ""))
		return writeText(Feed.Index, table.concat(kept, "\n") .. "\n")
	end
	return appendText(Feed.Index, line)
end

function Feed.publish(source, opts)
	opts = opts or {}
	local entry = makeEntry(source, opts.kind, opts.summary, opts.detail, opts.at)
	if not insertEntry(entry) then
		return nil
	end
	if opts.persist ~= false then
		pcall(Feed.persist, entry)
	end
	fire(entry)
	return entry
end

---------------------------------------------------------------------------
-- read side
---------------------------------------------------------------------------

function Feed.rescan()
	local text = readText(Feed.Index)
	if type(text) ~= "string" then
		return 0
	end
	local added = 0
	local newest = nil
	for _, entry in ipairs(Feed.parse(text)) do
		if insertEntry(entry) then
			added += 1
			newest = entry
		end
	end
	if added > 0 then
		if type(Feed.invalidateLocated) == "function" then
			Feed.invalidateLocated()
		end
		fire(newest)
	end
	return added
end

function Feed.list()
	local copy = {}
	for index, entry in ipairs(Feed.entries) do
		copy[index] = entry
	end
	return copy
end

function Feed.count()
	return #Feed.entries
end

function Feed.latest(source)
	if source == nil then
		return Feed.entries[1]
	end
	for _, entry in ipairs(Feed.entries) do
		if entry.source == source then
			return entry
		end
	end
	return nil
end

function Feed.onChanged(fn)
	if type(fn) ~= "function" then
		return { disconnect = function() end }
	end
	local handle = { active = true }
	Feed.listeners[#Feed.listeners + 1] = fn
	handle.fn = fn
	function handle:disconnect()
		if not self.active then
			return
		end
		self.active = false
		for index, other in ipairs(Feed.listeners) do
			if other == self.fn then
				table.remove(Feed.listeners, index)
				return
			end
		end
	end
	return handle
end

function Feed.unseen()
	local out = {}
	for _, entry in ipairs(Feed.entries) do
		if entry.at > (Feed.seenAt or 0) then
			out[#out + 1] = entry
		end
	end
	return out
end

function Feed.markSeen(at)
	Feed.seenAt = tonumber(at) or os.time()
	if Feed.hasFS() then
		writeText(Feed.SeenPath, tostring(Feed.seenAt))
	end
	return Feed.seenAt
end

function Feed.statusText()
	local total = #Feed.entries
	if total == 0 then
		return "no dumps recorded yet"
	end
	local newest = Feed.entries[1]
	local unseen = #Feed.unseen()
	local suffix = unseen > 0 and string.format(" · %d new", unseen) or ""
	return string.format("%d records · last %s (%s) · %s%s", total, newest.source, newest.atText, Feed.hasFS() and "disk" or "memory", suffix)
end

function Feed.rows(limit)
	local maxRows = math.min(#Feed.entries, limit or 8)
	local unseen = {}
	for _, entry in ipairs(Feed.unseen()) do
		unseen[entry.key] = true
	end
	local rows = {}
	for index = 1, maxRows do
		local entry = Feed.entries[index]
		local marker = unseen[entry.key] and "+ " or "  "
		rows[index] = {
			Left = marker .. entry.source .. " · " .. entry.summary,
			Right = os.date("%H:%M", entry.at),
			LeftColor = unseen[entry.key] and Color3.fromHex("#34C759") or nil,
		}
	end
	return rows
end

---------------------------------------------------------------------------
-- dataset locator: "ข้อมูลดัมป์อยู่ที่ไหน" -- where the client reads dump data
---------------------------------------------------------------------------
-- The client can only read paths the executor lets it read: paths relative to
-- its workspace folder, plus absolute paths on some executors. So it searches
-- a fixed ladder instead of guessing:
--
--   1. getgenv().DECAY_DATA_ROOT  (string or array) -- your explicit answer
--   2. C:/decay/decay-dump        -- this workspace on the same PC (absolute)
--   3. decay-dump                -- dataset copied into the executor workspace
--   4. solara_dump/run_<newest>  -- raw dumper output in the workspace
--   5. decayfeed                 -- feed only, no game data
--
-- A folder counts as a dataset when it has INDEX.md / INDEX.json / REMOTES.md /
-- NAMES.md / GAME.md; a raw run when it has _SUMMARY.md or _MANIFEST.tsv.

local DATASET_FILES = { "INDEX.md", "INDEX.json", "REMOTES.md", "NAMES.md", "GAME.md" }
local RUN_FILES = { "_SUMMARY.md", "_MANIFEST.tsv" }
local SUB_FOLDERS = { "scripts", "tree" }

local located = nil

local function joinPath(root, name)
	if root:sub(-1) == "/" or root:sub(-1) == "\\" then
		return root .. name
	end
	return root .. "/" .. name
end

local function pathIsFile(path)
	if type(isfile) == "function" then
		local ok, value = pcall(isfile, path)
		if ok and type(value) == "boolean" then
			return value
		end
	end
	return readText(path) ~= nil
end

local function pathIsFolder(path)
	if type(isfolder) ~= "function" then
		return false
	end
	local ok, value = pcall(isfolder, path)
	return ok and value == true
end

local function newestRunDir()
	if type(listfiles) ~= "function" or not pathIsFolder("solara_dump") then
		return nil
	end
	local ok, entries = pcall(listfiles, "solara_dump")
	if not ok or type(entries) ~= "table" then
		return nil
	end
	local best = nil
	for _, entry in ipairs(entries) do
		local name = tostring(entry):gsub(".*[/\\]", "")
		if name:sub(1, 4) == "run_" and (best == nil or name > best) then
			best = name
		end
	end
	return best and joinPath("solara_dump", best) or nil
end

function Feed.dataRoots()
	local roots = {}
	local scope = (type(getgenv) == "function" and getgenv()) or _G
	local override = scope and scope.DECAY_DATA_ROOT
	if type(override) == "string" and override ~= "" then
		roots[#roots + 1] = override
	elseif type(override) == "table" then
		for _, entry in ipairs(override) do
			if type(entry) == "string" and entry ~= "" then
				roots[#roots + 1] = entry
			end
		end
	end
	roots[#roots + 1] = "C:/decay/decay-dump"
	roots[#roots + 1] = "decay-dump"
	local run = newestRunDir()
	if run then
		roots[#roots + 1] = run
	end
	roots[#roots + 1] = "decayfeed"
	return roots
end

local function headOf(path, maxBytes)
	local text = readText(path)
	if type(text) == "string" and maxBytes and #text > maxBytes then
		return text:sub(1, maxBytes)
	end
	return text
end

local function parseField(text, label)
	if type(text) ~= "string" then
		return nil
	end
	return text:match("%*%*" .. label .. ":%*%* ([^\r\n]+)")
end

function Feed.probe(root)
	if type(root) ~= "string" or root == "" then
		return nil, "empty root"
	end
	if type(isfolder) == "function" then
		local ok, isDir = pcall(isfolder, root)
		if ok and isDir == false then
			return nil, "not a folder"
		end
	end
	local info = {
		root = root,
		kind = nil,
		has = {},
		missing = {},
	}
	for _, name in ipairs(DATASET_FILES) do
		if pathIsFile(joinPath(root, name)) then
			info.has[name] = true
			info.kind = "dataset"
		else
			info.missing[#info.missing + 1] = name
		end
	end
	for _, name in ipairs(RUN_FILES) do
		if pathIsFile(joinPath(root, name)) then
			info.has[name] = true
			info.kind = info.kind or "run"
		else
			info.missing[#info.missing + 1] = name
		end
	end
	if info.kind == nil then
		return nil, "no dataset or run files"
	end
	for _, name in ipairs(SUB_FOLDERS) do
		if pathIsFolder(joinPath(root, name)) then
			info.has[name] = true
		end
	end

	local gameText = headOf(joinPath(root, "GAME.md"), 4096)
	local summary = gameText or headOf(joinPath(root, "_SUMMARY.md"), 4096)
	info.place = parseField(summary, "Place")
	info.captured = parseField(summary, "Captured") or parseField(summary, "Finished")
	info.place = info.place and (info.place:gsub("%s+$", "")) or nil
	info.captured = info.captured and (info.captured:gsub("%s+$", "")) or nil

	local currentPlace = nil
	local okGame, placeId = pcall(function()
		return game ~= nil and game.PlaceId
	end)	if okGame and placeId ~= nil then
		currentPlace = tostring(placeId)
	end
	info.currentPlace = currentPlace
	info.placeMatch = nil
	if info.place ~= nil and currentPlace ~= nil then
		info.placeMatch = info.place:match("^%d+") == currentPlace
	end
	return info
end

function Feed.datasets()
	local found = {}
	for _, root in ipairs(Feed.dataRoots()) do
		local ok, info = pcall(Feed.probe, root)
		if ok and info then
			found[#found + 1] = info
		end
	end
	return found
end

function Feed.locate(force)
	if located ~= nil and not force then
		return located
	end
	located = nil
	for _, root in ipairs(Feed.dataRoots()) do
		local ok, info = pcall(Feed.probe, root)
		if ok and info then
			located = info
			break
		end
	end
	return located
end

function Feed.invalidateLocated()
	located = nil
end

function Feed.readData(relative)
	local info = Feed.locate()
	if info == nil then
		return nil
	end
	return readText(joinPath(info.root, relative))
end

function Feed.dataStatusText()
	local info = Feed.locate()
	if info == nil then
		local scope = (type(getgenv) == "function" and getgenv()) or _G
		local hint = scope and scope.DECAY_DATA_ROOT
		if type(hint) == "string" and hint ~= "" then
			return "not found at " .. hint
		end
		return "not found (put decay-dump/ in the executor workspace, or set getgenv().DECAY_DATA_ROOT)"
	end
	local parts = { info.root, info.kind == "dataset" and "dataset" or "raw run" }
	if info.place then
		if info.placeMatch == true then
			parts[#parts + 1] = "place " .. info.place .. " ok"
		elseif info.placeMatch == false then
			parts[#parts + 1] = "place " .. info.place .. " MISMATCH"
		else
			parts[#parts + 1] = "place " .. info.place
		end
	end
	if info.captured then
		parts[#parts + 1] = info.captured
	end
	local files = {}
	for _, name in ipairs({ "INDEX.md", "REMOTES.md", "NAMES.md", "tree", "scripts" }) do
		if info.has[name] then
			files[#files + 1] = name
		end
	end
	if #files > 0 then
		parts[#parts + 1] = table.concat(files, "+")
	end
	return table.concat(parts, " · ")
end

---------------------------------------------------------------------------
-- boot / attach
---------------------------------------------------------------------------

function Feed.init()
	local ok = pcall(function()
		local seen = readText(Feed.SeenPath)
		Feed.seenAt = tonumber(seen or "") or 0
	end)
	if not ok then
		Feed.seenAt = 0
	end
	pcall(Feed.rescan)
	return Feed
end

function Feed.attach()
	local scope = (type(getgenv) == "function" and getgenv()) or _G
	if scope ~= nil and type(scope.DecayFeed) == "table" and type(scope.DecayFeed.publish) == "function" then
		return scope.DecayFeed
	end
	if scope ~= nil then
		scope.DecayFeed = Feed
	end
	return Feed
end

Feed.init()
Feed.attach()

return Feed
