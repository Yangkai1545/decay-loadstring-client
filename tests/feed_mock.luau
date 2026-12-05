--!nonstrict
-- Mock executor environment for datafeed.lua under the luau CLI.
-- Luau has no io library, so the executor filesystem is a plain table.

FS = {}
FDIRS = {}

function writefile(path, text)
	if type(path) ~= "string" then
		error("bad path", 2)
	end
	FS[path] = text
	return true
end

function readfile(path)
	-- real executors return nil (not an error) for a missing file
	return FS[path]
end

function appendfile(path, text)
	FS[path] = (FS[path] or "") .. text
	return true
end

function makefolder(path)
	FDIRS[path] = true
	local parent = path:match("^(.*)[/\\][^/\\]+$")
	while parent and parent ~= "" and not FDIRS[parent] do
		FDIRS[parent] = true
		parent = parent:match("^(.*)[/\\][^/\\]+$")
	end
	return true
end

function isfile(path)
	return FS[path] ~= nil
end

function isfolder(path)
	return FDIRS[path] == true
end

function listfiles(path)
	local out = {}
	local prefix = path .. "/"
	local function add(key)
		if key:sub(1, #prefix) == prefix then
			local rest = key:sub(#prefix + 1)
			if rest ~= "" and not rest:find("[/\\]") then
				out[#out + 1] = prefix .. rest
			end
		end
	end
	for key in pairs(FS) do
		add(key)
	end
	for key in pairs(FDIRS) do
		add(key)
	end
	table.sort(out)
	return out
end

function mkdir(path)
	return makefolder(path)
end

function mkfile(path, text)
	return writefile(path, text)
end

GENV = {}

function getgenv()
	return GENV
end

-- stand-in for the Roblox DataModel: datafeed reads game.PlaceId only
game = {
	PlaceId = 97393041934796,
}

Color3 = {
	fromHex = function(hex)
		return hex
	end,
}

function clearFS()
	FS = {}
	FDIRS = {}
end
