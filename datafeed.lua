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
