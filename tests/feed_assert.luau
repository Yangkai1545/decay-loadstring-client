--!nonstrict
-- datafeed.lua contract tests (run through tests/run_feed_test.ps1).
-- `Feed` comes from the wrapper in the generated file.

local failed = 0
local passed = 0

local function check(name, cond, extra)
	if cond then
		passed += 1
		print("PASS  " .. name)
	else
		failed += 1
		print("FAIL  " .. name .. (extra ~= nil and ("  :: " .. tostring(extra)) or ""))
	end
end

local INDEX = "decayfeed/index.tsv"

-- 1. boot ---------------------------------------------------------------
check("boot: empty", Feed.count() == 0, Feed.count())
check("boot: attached to getgenv", GENV.DecayFeed == Feed)
check("boot: hasFS true with mock fs", Feed.hasFS() == true)

-- 2. publish ------------------------------------------------------------
local first = Feed.publish("remotespy", {
	kind = "scripts",
	summary = "412 matches",
	detail = "place 1",
	at = 1765000100,
})
check("publish: returns entry", type(first) == "table")
check("publish: count 1", Feed.count() == 1, Feed.count())

local expected = "#decayfeed v1\n1765000100\tremotespy\tscripts\t412 matches\tplace 1\n"
check("publish: index line format", FS[INDEX] == expected, FS[INDEX])

-- 3. duplicates ---------------------------------------------------------
local dupe = Feed.publish("remotespy", { kind = "scripts", summary = "412 matches", at = 1765000100 })
check("duplicate: ignored", dupe == nil and Feed.count() == 1, Feed.count())

-- 4. listeners ----------------------------------------------------------
local got = nil
local handle = Feed.onChanged(function(entry)
	got = entry
end)
Feed.publish("solara-dumper", { kind = "dump", summary = "scripts 3152", at = 1765000200 })
check("listener: fired with entry", got ~= nil and got.source == "solara-dumper", got and got.source)
handle:disconnect()
got = nil
Feed.publish("solara-dumper", { kind = "dump", summary = "second run", at = 1765000210 })
check("listener: disconnected", got == nil)

-- 5. external producer (remotespy / solara-dumper with no client running) --
FS[INDEX] = FS[INDEX] .. "1765000300\tpc-tools\tdata\tsplit_md updated\t7 files\n"
local added = Feed.rescan()
check("rescan: picks up external line", added == 1, added)
check("rescan: newest first", Feed.list()[1].source == "pc-tools", Feed.list()[1].source)
check("rescan: same file again is a no-op", Feed.rescan() == 0)

-- 6. seen ---------------------------------------------------------------
check("unseen: all before first mark", #Feed.unseen() == 4 and Feed.seenAt == 0, #Feed.unseen())
Feed.markSeen(1765000250)
local unseen = Feed.unseen()
check("unseen: only pc-tools", #unseen == 1 and unseen[1].source == "pc-tools", #unseen)
check("seen: persisted", FS["decayfeed/seen.txt"] == "1765000250", FS["decayfeed/seen.txt"])
Feed.markSeen(1765000400)
check("unseen: cleared", #Feed.unseen() == 0, #Feed.unseen())

-- 7. rows / status ------------------------------------------------------
local rows = Feed.rows(2)
check("rows: limited", #rows == 2, #rows)
check("rows: left text", type(rows[1].Left) == "string" and rows[1].Left:find("pc-tools", 1, true) ~= nil, rows[1].Left)
check("rows: right is HH:MM", type(rows[1].Right) == "string" and #rows[1].Right == 5, rows[1].Right)
check("status: mentions records", Feed.statusText():find("records", 1, true) ~= nil, Feed.statusText())

-- 8. persist = false ----------------------------------------------------
local before = FS[INDEX]
Feed.publish("remotespy", { kind = "scripts", summary = "memory only", at = 1765000500, persist = false })
check("publish: persist=false skips disk", FS[INDEX] == before)
check("publish: persist=false still counted", Feed.count() == 5, Feed.count())

-- 9. rotation -----------------------------------------------------------
Feed.MaxFileBytes = 200
local bulk = { "#decayfeed v1" }
for index = 1, 40 do
	bulk[#bulk + 1] = string.format("%d\tbulk\tdata\trow %d\tfiller padding padding padding", 1765000600 + index, index)
end
FS[INDEX] = table.concat(bulk, "\n") .. "\n"
Feed.publish("remotespy", { kind = "scripts", summary = "after rotation", at = 1765000700 })
local rotated = FS[INDEX]
check("rotation: rewritten", #rotated < 8000, #rotated)
check("rotation: header kept", rotated:sub(1, 14) == "#decayfeed v1\n", rotated:sub(1, 20))
check("rotation: new line kept", rotated:find("after rotation", 1, true) ~= nil)
check("rotation: newest kept", rotated:find("row 40", 1, true) ~= nil)

-- 10. dataset locator (where the client reads dump data from) ---------
check("locate: nothing yet", Feed.locate(true) == nil, Feed.dataStatusText())

mkdir("C:/decay/decay-dump/tree")
mkdir("C:/decay/decay-dump/scripts")
mkfile("C:/decay/decay-dump/INDEX.md", "# index\n")
mkfile("C:/decay/decay-dump/REMOTES.md", "# remotes\n")
mkfile("C:/decay/decay-dump/NAMES.md", "# names\n")
mkfile("C:/decay/decay-dump/tree/Workspace.md", "tree\n")
mkfile(
	"C:/decay/decay-dump/GAME.md",
	"# Game / Dump Info\n\n- **Place:** 97393041934796 (Ugc)\n- **Captured:** 2026-12-06 00:25:21\n"
)

local found = Feed.locate(true)
check("locate: finds dataset", found ~= nil and found.kind == "dataset", found and found.root)
check("locate: absolute workspace path", found ~= nil and found.root == "C:/decay/decay-dump", found and found.root)
check("locate: place parsed", found ~= nil and found.place == "97393041934796 (Ugc)", found and found.place)
check("locate: place matches game.PlaceId", found ~= nil and found.placeMatch == true, found and found.placeMatch)
check("locate: tree + scripts seen", found ~= nil and found.has.tree == true and found.has.scripts == true)
check("locate: captured parsed", found ~= nil and found.captured == "2026-12-06 00:25:21", found and found.captured)
check("readData: reads relative to root", Feed.readData("INDEX.md") == "# index\n")
check(
	"status: root + place ok + files",
	Feed.dataStatusText():find("place 97393041934796 (Ugc) ok", 1, true) ~= nil
		and Feed.dataStatusText():find("INDEX.md", 1, true) ~= nil,
	Feed.dataStatusText()
)

game.PlaceId = 111
check("locate: place mismatch flagged", Feed.locate(true).placeMatch == false, Feed.locate(true).placeMatch)
game.PlaceId = 97393041934796

mkdir("custom/data")
mkfile("custom/data/INDEX.md", "# custom\n")
GENV.DECAY_DATA_ROOT = "custom/data"
local overridden = Feed.locate(true)
check("locate: getgenv override wins", overridden ~= nil and overridden.root == "custom/data", overridden and overridden.root)
GENV.DECAY_DATA_ROOT = nil

mkdir("solara_dump/run_20261205_120000")
mkfile("solara_dump/run_20261205_120000/_SUMMARY.md", "- **Place:** 97393041934796\n")
mkdir("solara_dump/run_20261206_001915")
mkfile(
	"solara_dump/run_20261206_001915/_SUMMARY.md",
	"- **Place:** 97393041934796\n- **Finished:** 2026-12-06 00:25\n"
)
local roots = Feed.dataRoots()
check(
	"roots: newest solara run in the ladder",
	roots[#roots - 1] == "solara_dump/run_20261206_001915",
	table.concat(roots, " | ")
)
local runInfo = Feed.probe("solara_dump/run_20261206_001915")
check("probe: raw run kind", runInfo ~= nil and runInfo.kind == "run", runInfo and runInfo.kind)
check("datasets: lists every found root", #Feed.datasets() == 2, #Feed.datasets())

-- 11. no filesystem -----------------------------------------------------
writefile = nil
readfile = nil
appendfile = nil
isfile = nil
isfolder = nil
listfiles = nil
check("nofs: hasFS false", Feed.hasFS() == false)
local memory = Feed.publish("remotespy", { kind = "scripts", summary = "no fs", at = 1765000800 })
check("nofs: publish still works", memory ~= nil and Feed.count() > 0, Feed.count())
check("nofs: status says memory", Feed.statusText():find("memory", 1, true) ~= nil, Feed.statusText())
check("nofs: locate returns nil", Feed.locate(true) == nil, Feed.dataStatusText())

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d test(s) failed", failed), 0)
end
