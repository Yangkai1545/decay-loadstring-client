--!nonstrict
-- Mock executor environment for datafeed.lua under the luau CLI.
-- Luau has no io library, so the executor filesystem is a plain table.

FS = {}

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

-- makefolder is left out on purpose: append must fall back to read+write.

GENV = {}

function getgenv()
	return GENV
end

Color3 = {
	fromHex = function(hex)
		return hex
	end,
}

function clearFS()
	FS = {}
end
