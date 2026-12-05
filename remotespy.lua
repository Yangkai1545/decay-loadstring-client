--!nonstrict
--[[
	decayclient · RemoteSpy
	single-file remote logger for Solara (and any executor that exposes
	getrawmetatable, setreadonly, getnamecallmethod and checkcaller).

	Paste this whole file into the executor and run it. Press F2 to show/hide.
	Drag the header to move the window.

	What it does
		OUT  client -> server   hooks __namecall and catches FireServer / InvokeServer
		     on RemoteEvent, RemoteFunction and UnreliableRemoteEvent.
		IN   server -> client   wraps RemoteEvent.OnClientEvent (and RemoteFunction.OnClientInvoke)
		     at the moment the game reads/assigns it, then logs every call that reaches a
		     connection made after the spy loaded.

	What it cannot do on Solara
		Solara has no hookfunction / getconnections / getgc, so connections the game made
		BEFORE the spy was injected cannot be re-wrapped. OUT is always complete; IN covers
		new connections only. Every row has Replay / Block / Copy, and the Remotes tab lists
		every remote in the place (154 RemoteEvents + 24 RemoteFunctions in the dump).

	Env guard
		Re-running the script calls Unload() on the previous instance first, so hooks and
		GUI never stack. State lives in getgenv().DecayRemoteSpy.
]]

-- =============================================================
-- 1. config + theme
-- =============================================================

local CONFIG = {
	NAME = "RemoteSpy",
	VERSION = "1.0.0",
	TOGGLE_KEY = Enum.KeyCode.F2,

	MAX_LOG = 400, -- entries kept in memory
	MAX_ROWS = 120, -- rows rendered in the list
	MAX_TEXT = 480, -- characters of formatted args shown per entry
	MAX_DEPTH = 3, -- table recursion depth
	MAX_TABLE = 20, -- key/value pairs shown per table
	DEDUPE = 0.12, -- identical calls closer than this are folded into a counter
}

local THEME = {
	WindowBg = Color3.fromHex("#121214"),
	PanelBg = Color3.fromHex("#1A1A1D"),
	CardBg = Color3.fromHex("#252529"),
	CardHover = Color3.fromHex("#2F2F35"),
	CardPressed = Color3.fromHex("#1F1F23"),
	TextPrimary = Color3.fromHex("#F5F5F7"),
	TextMuted = Color3.fromHex("#8E8E93"),
	AccentBlue = Color3.fromHex("#0A84FF"),
	AccentGreen = Color3.fromHex("#34C759"),
	AccentRed = Color3.fromHex("#FF453A"),
	Stroke = Color3.fromHex("#FFFFFF"),
	Inactive = Color3.fromHex("#3A3A3F"),
	Backdrop = Color3.fromHex("#000000"),
}

local FONT_TITLE = Enum.Font.BuilderSansBold
local FONT_BODY = Enum.Font.BuilderSans
local FONT_MEDIUM = Enum.Font.BuilderSansMedium
local FONT_MONO = Enum.Font.Code

local TWEEN = {
	FAST = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	MED = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	SLOW = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
}

-- =============================================================
-- 2. environment shims
-- =============================================================

local genv = (type(getgenv) == "function" and getgenv()) or _G
local typeofFn = typeof

local function copyText(text)
	if type(setclipboard) == "function" then
		return pcall(setclipboard, text)
	end
	if type(toclipboard) == "function" then
		return pcall(toclipboard, text)
	end
	return false
end

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local function tween(inst, info, props)
	local ok, tw = pcall(TweenService.Create, TweenService, inst, info, props)
	if ok and tw then
		tw:Play()
	end
end

-- =============================================================
-- 3. value formatting
-- =============================================================

local function isInstance(v)
	if type(v) ~= "table" and type(v) ~= "userdata" then
		return false
	end
	local ok, cls = pcall(function()
		return v.ClassName
	end)
	return ok and type(cls) == "string"
end

local function formatValue(v, depth, seen)
	local t = typeofFn(v)

	if v == nil then
		return "nil"
	end
	if t == "string" then
		local s = v
		if #s > 160 then
			s = s:sub(1, 160) .. "…"
		end
		return string.format("%q", s)
	end
	if t == "number" then
		if v ~= v then
			return "nan"
		end
		if v == math.huge then
			return "inf"
		end
		if v == -math.huge then
			return "-inf"
		end
		if v == math.floor(v) and math.abs(v) < 1e15 then
			return string.format("%d", v)
		end
		return string.format("%.4g", v)
	end
	if t == "boolean" then
		return tostring(v)
	end
	if t == "Instance" or isInstance(v) then
		local ok, full = pcall(function()
			return v:GetFullName()
		end)
		local name = (ok and type(full) == "string" and full) or "Instance"
		if #name > 120 then
			name = "…" .. name:sub(-120)
		end
		return name
	end
	if t == "table" then
		if depth >= CONFIG.MAX_DEPTH then
			return "{…}"
		end
		seen = seen or {}
		if seen[v] then
			return "{cycle}"
		end
		seen[v] = true
		local parts = {}
		local n = 0
		for k, val in pairs(v) do
			n += 1
			if n > CONFIG.MAX_TABLE then
				parts[#parts + 1] = "…"
				break
			end
			parts[#parts + 1] = tostring(k) .. " = " .. formatValue(val, depth + 1, seen)
		end
		seen[v] = nil
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	if t == "function" then
		return "<function>"
	end
	if t == "EnumItem" then
		return tostring(v)
	end
	if t == "userdata" then
		local ok, s = pcall(tostring, v)
		return ok and s or "<userdata>"
	end
	return "<" .. tostring(t) .. ">"
end

local function formatArgs(args)
	local parts = {}
	for i = 1, args.n do
		local ok, s = pcall(formatValue, args[i], 0, nil)
		parts[i] = ok and s or "<format error>"
	end
	local out = table.concat(parts, ", ")
	if #out > CONFIG.MAX_TEXT then
		out = out:sub(1, CONFIG.MAX_TEXT) .. " …"
	end
	return out
end

local PathCache = setmetatable({}, { __mode = "k" })

local function pathOf(inst)
	local cached = PathCache[inst]
	if cached then
		return cached
	end
	local ok, full = pcall(function()
		return inst:GetFullName()
	end)
	local path = (ok and type(full) == "string" and full) or "?"
	PathCache[inst] = path
	return path
end

local function clockText()
	local ok, s = pcall(os.date, "%H:%M:%S")
	return ok and s or "00:00:00"
end

-- =============================================================
-- 4. spy core
-- =============================================================

local Spy = {
	Version = CONFIG.VERSION,
	Logs = {},
	Queue = {},
	Rows = {},
	RowEntry = {},
	RowById = {},
	Updates = {},
	Blocked = {},
	RemoteRows = {},
	Total = 0,
	NextId = 0,
	Filter = "",
	EnabledIn = true,
	EnabledOut = true,
	Dirty = false,
	Scanning = false,
}

function Spy:Matches(entry)
	local f = self.Filter
	if f == "" then
		return true
	end
	return string.find(entry.search, f, 1, true) ~= nil
end

function Spy:Add(dir, remote, path, method, args, blocked)
	local text = formatArgs(args)
	local now = os.clock()
	local sig = dir .. "|" .. path .. "|" .. method .. "|" .. text

	local last = self.LastSig
	if last and last.sig == sig and now - last.at <= CONFIG.DEDUPE then
		local entry = last.entry
		entry.count += 1
		entry.blocked = blocked
		last.at = now
		self.Updates[entry.id] = entry
		self.Dirty = true
		return entry
	end

	self.NextId += 1
	local entry = {
		id = self.NextId,
		dir = dir,
		remote = remote,
		path = path,
		method = method,
		args = args,
		text = text,
		blocked = blocked == true,
		key = path .. "|" .. method,
		stamp = clockText(),
		count = 1,
		search = string.lower(dir .. " " .. method .. " " .. path .. " " .. text),
	}
	entry.raw = string.format("[%s] %s:%s(%s)", dir:upper(), path, method, text)

	self.LastSig = { sig = sig, at = now, entry = entry }
	self.Logs[#self.Logs + 1] = entry
	self.Queue[#self.Queue + 1] = entry
	if #self.Logs > CONFIG.MAX_LOG then
		table.remove(self.Logs, 1)
	end
	self.Total += 1
	self.Dirty = true
	return entry
end

function Spy:CaptureOut(remote, method, ...)
	local args = table.pack(...)
	local path = pathOf(remote)
	local blocked = self.Blocked[path .. "|" .. method] == true
	self:Add("out", remote, path, method, args, blocked)
	return blocked
end

function Spy:CaptureIn(remote, signalKey, ...)
	local method = (signalKey == "OnClientEvent") and "FireClient" or "InvokeClient"
	local args = table.pack(...)
	local path = pathOf(remote)
	local blocked = self.Blocked[path .. "|" .. method] == true
	self:Add("in", remote, path, method, args, blocked)
	return blocked
end

function Spy:Clear()
	for _, row in ipairs(self.Rows) do
		row:Destroy()
	end
	table.clear(self.Rows)
	table.clear(self.RowEntry)
	table.clear(self.RowById)
	table.clear(self.Updates)
	table.clear(self.Logs)
	table.clear(self.Queue)
	self.LastSig = nil
	self.Total = 0
	self.Dirty = false
	self:UpdateStatus()
end

function Spy:CopyAll()
	local parts = {}
	for _, entry in ipairs(self.Logs) do
		parts[#parts + 1] = entry.raw
	end
	if #parts == 0 then
		return
	end
	copyText(table.concat(parts, "\n"))
end

function Spy:BlockedCount()
	local n = 0
	for _ in pairs(self.Blocked) do
		n += 1
	end
	return n
end

-- =============================================================
-- 5. UI
-- =============================================================

local Gui = {}

local function mk(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = (radius == "pill") and UDim.new(1, 0) or UDim.new(0, radius or 12)
	c.Parent = inst
	return c
end

local function stroke(inst, color, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or THEME.Stroke
	s.Transparency = transparency or 0.9
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function label(props, parent)
	return mk("TextLabel", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		RichText = false,
		TextColor3 = props.TextColor3 or THEME.TextPrimary,
		Font = props.Font or FONT_BODY,
		TextSize = props.TextSize or 13,
		TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left,
		TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Center,
		TextTruncate = props.TextTruncate or Enum.TextTruncate.None,
		Text = props.Text or "",
		Size = props.Size or UDim2.new(0, 100, 0, 16),
		Position = props.Position or UDim2.new(0, 0, 0, 0),
		AnchorPoint = props.AnchorPoint or Vector2.new(0, 0),
		ZIndex = props.ZIndex or 1,
	}, parent)
end

local function button(text, size, position, parent)
	local btn = mk("TextButton", {
		Text = text,
		BackgroundColor3 = THEME.CardHover,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = FONT_MEDIUM,
		TextSize = 11,
		TextColor3 = THEME.TextPrimary,
		Size = size,
		Position = position,
		AnchorPoint = Vector2.new(1, 0),
	}, parent)
	corner(btn, 6)
	btn.MouseEnter:Connect(function()
		tween(btn, TWEEN.FAST, { BackgroundColor3 = THEME.CardPressed })
	end)
	btn.MouseLeave:Connect(function()
		tween(btn, TWEEN.FAST, { BackgroundColor3 = THEME.CardHover })
	end)
	btn.MouseButton1Down:Connect(function()
		tween(btn, TWEEN.FAST, { BackgroundColor3 = THEME.CardBg })
	end)
	btn.MouseButton1Up:Connect(function()
		tween(btn, TWEEN.FAST, { BackgroundColor3 = THEME.CardHover })
	end)
	return btn
end

-- Instances cannot hold arbitrary fields ("row.Strip = ..." would error in a real
-- client), so every row keeps its widgets in this weak-keyed side table.
local RowParts = setmetatable({}, { __mode = "k" })

local function refreshRow(row, entry)
	local parts = RowParts[row]
	if not parts then
		return
	end

	local accent = entry.blocked and THEME.AccentRed
		or (entry.dir == "in" and THEME.AccentGreen or THEME.AccentBlue)

	parts.Strip.BackgroundColor3 = accent
	parts.Tag.Text = entry.dir == "in" and "IN" or "OUT"
	parts.Tag.TextColor3 = accent
	parts.Method.Text = entry.method
	parts.Path.Text = entry.path
	parts.Args.Text = entry.text
	parts.Args.TextColor3 = entry.blocked and THEME.AccentRed or THEME.TextMuted
	parts.Stamp.Text = (entry.count > 1) and string.format("%s  ×%d", entry.stamp, entry.count) or entry.stamp
	parts.Block.Text = entry.blocked and "Unblock" or "Block"
	parts.Block.TextColor3 = entry.blocked and THEME.AccentRed or THEME.TextMuted
end

local function buildLogRow(entry)
	local row = mk("Frame", {
		Size = UDim2.new(1, 0, 0, 62),
		BackgroundColor3 = THEME.CardBg,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	})
	corner(row, 12)

	local parts = {}
	RowParts[row] = parts

	parts.Strip = mk("Frame", {
		Size = UDim2.new(0, 3, 1, -20),
		Position = UDim2.new(0, 8, 0, 10),
		BackgroundColor3 = THEME.AccentBlue,
		BorderSizePixel = 0,
	}, row)
	corner(parts.Strip, "pill")

	parts.Tag = label({
		Text = "OUT",
		Font = FONT_TITLE,
		TextSize = 11,
		Size = UDim2.new(0, 44, 0, 14),
		Position = UDim2.new(0, 18, 0, 9),
	}, row)

	parts.Method = label({
		Font = FONT_MEDIUM,
		TextSize = 14,
		Size = UDim2.new(0, 150, 0, 18),
		Position = UDim2.new(0, 52, 0, 7),
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	parts.Path = label({
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		Size = UDim2.new(1, -190, 0, 14),
		Position = UDim2.new(0, 52, 0, 25),
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	parts.Stamp = label({
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		Size = UDim2.new(0, 92, 0, 12),
		Position = UDim2.new(1, -14, 0, 8),
		AnchorPoint = Vector2.new(1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)

	parts.Args = label({
		Font = FONT_MONO,
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		Size = UDim2.new(1, -190, 0, 16),
		Position = UDim2.new(0, 18, 0, 42),
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	parts.Copy = button("Copy", UDim2.new(0, 44, 0, 18), UDim2.new(1, -14, 0, 39), row)
	parts.Block = button("Block", UDim2.new(0, 44, 0, 18), UDim2.new(1, -62, 0, 39), row)
	parts.Replay = button("Replay", UDim2.new(0, 44, 0, 18), UDim2.new(1, -110, 0, 39), row)

	parts.Copy.MouseButton1Click:Connect(function()
		copyText(entry.raw)
	end)

	parts.Replay.MouseButton1Click:Connect(function()
		local remote = entry.remote
		if entry.dir ~= "out" or not remote or not isInstance(remote) then
			return
		end
		local fn = remote[entry.method]
		if type(fn) ~= "function" then
			return
		end
		pcall(fn, remote, table.unpack(entry.args, 1, entry.args.n))
	end)

	parts.Block.MouseButton1Click:Connect(function()
		local key = entry.key
		local nowBlocked = not (Spy.Blocked[key] == true)
		if nowBlocked then
			Spy.Blocked[key] = true
		else
			Spy.Blocked[key] = nil
		end
		for _, other in ipairs(Spy.Rows) do
			local otherEntry = Spy.RowEntry[other]
			if otherEntry and otherEntry.key == key then
				otherEntry.blocked = nowBlocked
				refreshRow(other, otherEntry)
			end
		end
		Spy:UpdateStatus()
	end)

	if entry.dir == "in" then
		parts.Replay.Visible = false
	end

	row.MouseEnter:Connect(function()
		tween(row, TWEEN.FAST, { BackgroundColor3 = THEME.CardHover })
	end)
	row.MouseLeave:Connect(function()
		tween(row, TWEEN.FAST, { BackgroundColor3 = THEME.CardBg })
	end)

	refreshRow(row, entry)
	return row
end

function Spy:UpdateStatus()
	if not Gui.Status then
		return
	end
	Gui.Status.Text = string.format(
		"%d events · %d shown · %d blocked · %s/%s",
		self.Total,
		#self.Rows,
		self:BlockedCount(),
		self.EnabledIn and "IN" or "in off",
		self.EnabledOut and "OUT" or "out off"
	)
end

function Spy:Flush()
	if not Gui.List then
		return
	end

	for i = 1, #self.Queue do
		local entry = self.Queue[i]
		local row = buildLogRow(entry)
		row.LayoutOrder = 1e9 - entry.id
		row.Visible = self:Matches(entry)
		row.Parent = Gui.List
		self.Rows[#self.Rows + 1] = row
		self.RowEntry[row] = entry
		self.RowById[entry.id] = row
	end
	table.clear(self.Queue)

	for _, entry in pairs(self.Updates) do
		local row = self.RowById[entry.id]
		if row then
			refreshRow(row, entry)
		end
	end
	table.clear(self.Updates)

	while #self.Rows > CONFIG.MAX_ROWS do
		local oldest = table.remove(self.Rows, 1)
		if oldest then
			local oldEntry = self.RowEntry[oldest]
			if oldEntry then
				self.RowById[oldEntry.id] = nil
			end
			self.RowEntry[oldest] = nil
			oldest:Destroy()
		end
	end

	if Gui.Empty then
		local visible = 0
		for _, row in ipairs(self.Rows) do
			if row.Visible then
				visible += 1
			end
		end
		Gui.Empty.Visible = (visible == 0)
	end
	self:UpdateStatus()
end

function Spy:SetFilter(text)
	self.Filter = string.lower(text or "")
	local visible = 0
	for _, row in ipairs(self.Rows) do
		local entry = self.RowEntry[row]
		local show = entry ~= nil and self:Matches(entry)
		row.Visible = show
		if show then
			visible += 1
		end
	end
	if Gui.Empty then
		Gui.Empty.Visible = (visible == 0)
	end
end

-- ---------- remotes tab ----------

local function buildRemoteRow(info)
	local row = mk("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = THEME.CardBg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	})
	corner(row, 10)

	local tagText, tagColor
	if info.cls == "RemoteFunction" then
		tagText, tagColor = "RF", THEME.AccentGreen
	elseif info.cls == "UnreliableRemoteEvent" then
		tagText, tagColor = "URE", THEME.Inactive
	else
		tagText, tagColor = "RE", THEME.AccentBlue
	end

	local strip = mk("Frame", {
		Size = UDim2.new(0, 3, 1, -16),
		Position = UDim2.new(0, 8, 0, 8),
		BackgroundColor3 = tagColor,
		BorderSizePixel = 0,
	}, row)
	corner(strip, "pill")

	label({
		Text = tagText,
		Font = FONT_TITLE,
		TextSize = 11,
		TextColor3 = tagColor,
		Size = UDim2.new(0, 40, 0, 14),
		Position = UDim2.new(0, 18, 0, 13),
	}, row)

	label({
		Text = info.path,
		TextSize = 12,
		TextColor3 = THEME.TextPrimary,
		Size = UDim2.new(1, -150, 0, 16),
		Position = UDim2.new(0, 58, 0, 12),
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	local copy = button("Copy", UDim2.new(0, 56, 0, 20), UDim2.new(1, -14, 0, 10), row)
	copy.MouseButton1Click:Connect(function()
		copyText(info.path)
	end)

	return row
end

function Spy:ScanRemotes()
	if self.Scanning then
		return
	end
	self.Scanning = true

	if Gui.ScanBtn then
		Gui.ScanBtn.Text = "Scanning…"
	end
	for _, row in ipairs(self.RemoteRows) do
		row:Destroy()
	end
	table.clear(self.RemoteRows)

	task.spawn(function()
		local found = {}
		local ok = pcall(function()
			local all = game:GetDescendants()
			for i = 1, #all do
				local d = all[i]
				local cls = typeofFn(d)
				if cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent" then
					local path = pathOf(d)
					found[#found + 1] = { instance = d, cls = cls, path = path }
					if cls == "RemoteFunction" then
						Spy:WrapExistingInvoke(d)
					end
				end
				if i % 4000 == 0 then
					task.wait()
				end
			end
		end)

		if not ok then
			self.Scanning = false
			if Gui.ScanBtn then
				Gui.ScanBtn.Text = "Scan failed"
			end
			return
		end

		table.sort(found, function(a, b)
			return a.path < b.path
		end)

		for i = 1, #found do
			if not self.Scanning then
				return
			end
			local row = buildRemoteRow(found[i])
			row.Parent = Gui.RemoteList
			self.RemoteRows[#self.RemoteRows + 1] = row
			if i % 20 == 0 then
				task.wait()
			end
		end

		self.Scanning = false
		if Gui.ScanBtn then
			Gui.ScanBtn.Text = "Rescan"
		end
		if Gui.RemoteCount then
			Gui.RemoteCount.Text = string.format("%d remotes", #found)
		end
	end)
end

-- =============================================================
-- 6. incoming wrappers
-- =============================================================

local WrappedFns = setmetatable({}, { __mode = "k" })

local function makeSignalProxy(remote, signalKey, signal)
	local proxy = {}

	local function wrap(fn)
		if type(fn) ~= "function" then
			return fn
		end
		return function(...)
			local ok, blocked = pcall(Spy.CaptureIn, Spy, remote, signalKey, ...)
			if ok and blocked then
				return
			end
			return fn(...)
		end
	end

	proxy.Connect = function(_, fn)
		return signal:Connect(wrap(fn))
	end
	proxy.ConnectParallel = function(_, fn)
		if type(signal.ConnectParallel) == "function" then
			return signal:ConnectParallel(wrap(fn))
		end
		return signal:Connect(wrap(fn))
	end
	proxy.Once = function(_, fn)
		if type(signal.Once) == "function" then
			return signal:Once(wrap(fn))
		end
		return signal:Connect(wrap(fn))
	end
	proxy.Wait = function()
		local packed = table.pack(signal:Wait())
		pcall(Spy.CaptureIn, Spy, remote, signalKey, table.unpack(packed, 1, packed.n))
		return table.unpack(packed, 1, packed.n)
	end

	return setmetatable(proxy, {
		__index = function(_, k)
			local v = signal[k]
			if type(v) == "function" then
				return function(_, ...)
					return v(signal, ...)
				end
			end
			return v
		end,
	})
end

local function makeFunctionWrapper(remote, fn)
	if WrappedFns[fn] then
		return fn
	end
	local wrapper = function(...)
		local packed = table.pack(...)
		local ok, blocked = pcall(Spy.CaptureIn, Spy, remote, "OnClientInvoke", table.unpack(packed, 1, packed.n))
		if ok and blocked then
			return nil
		end
		return fn(...)
	end
	WrappedFns[wrapper] = true
	WrappedFns[fn] = true
	return wrapper
end

function Spy:WrapExistingInvoke(remote)
	local ok, current = pcall(function()
		return remote.OnClientInvoke
	end)
	if not ok or type(current) ~= "function" or WrappedFns[current] then
		return
	end
	local wrapped = makeFunctionWrapper(remote, current)
	pcall(function()
		remote.OnClientInvoke = wrapped
	end)
end

-- =============================================================
-- 7. hooks
-- =============================================================

local mt
local originals = {}
local installed = { namecall = false, index = false, newindex = false }

local function setMeta(key, fn)
	local readonly = type(setreadonly) == "function"
	local ok = pcall(function()
		if readonly then
			setreadonly(mt, false)
		end
		rawset(mt, key, fn)
		if readonly then
			setreadonly(mt, true)
		end
	end)
	return ok
end

local function hookedNamecall(self, ...)
	local method = nil
	if type(getnamecallmethod) == "function" then
		method = getnamecallmethod()
	end

	if method == "FireServer" or method == "InvokeServer" then
		local fromCaller = (type(checkcaller) == "function") and checkcaller() or false
		if not fromCaller and Spy.EnabledOut then
			local ok, blocked = pcall(Spy.CaptureOut, Spy, self, method, ...)
			if ok and blocked then
				if method == "InvokeServer" then
					return nil
				end
				return
			end
		end
	end

	return originals.namecall(self, ...)
end

local function hookedIndex(self, key)
	if key == "OnClientEvent" then
		local fromCaller = (type(checkcaller) == "function") and checkcaller() or false
		if not fromCaller then
			local cls = typeofFn(self)
			if cls == "RemoteEvent" or cls == "UnreliableRemoteEvent" then
				local ok, signal = pcall(originals.index, self, key)
				if ok and typeofFn(signal) == "RBXScriptSignal" then
					return makeSignalProxy(self, key, signal)
				end
				if ok then
					return signal
				end
			end
		end
	end
	return originals.index(self, key)
end

local function hookedNewIndex(self, key, value)
	if key == "OnClientInvoke" and type(value) == "function" then
		local fromCaller = (type(checkcaller) == "function") and checkcaller() or false
		if not fromCaller and typeofFn(self) == "RemoteFunction" then
			local ok, wrapped = pcall(makeFunctionWrapper, self, value)
			if ok and wrapped then
				return originals.newindex(self, key, wrapped)
			end
		end
	end
	return originals.newindex(self, key, value)
end

local function resolveMetatable()
	local ok, raw = pcall(function()
		return getrawmetatable(game)
	end)
	if ok and type(raw) == "table" then
		return raw
	end
	local probe = Instance.new("Folder")
	local ok2, raw2 = pcall(function()
		return getrawmetatable(probe)
	end)
	probe:Destroy()
	if ok2 and type(raw2) == "table" then
		return raw2
	end
	return nil
end

function Spy:SetIn(on)
	self.EnabledIn = on and true or false
	if not mt then
		return
	end
	if self.EnabledIn then
		if not installed.index and originals.index then
			installed.index = setMeta("__index", hookedIndex)
		end
	else
		if installed.index then
			setMeta("__index", originals.index)
			installed.index = false
		end
	end
	self:UpdateStatus()
end

function Spy:SetOut(on)
	self.EnabledOut = on and true or false
	self:UpdateStatus()
end

function Spy:Install()
	mt = resolveMetatable()
	if not mt then
		return false, "getrawmetatable unavailable"
	end

	originals.namecall = rawget(mt, "__namecall")
	originals.index = rawget(mt, "__index")
	originals.newindex = rawget(mt, "__newindex")

	if type(originals.namecall) == "function" then
		installed.namecall = setMeta("__namecall", hookedNamecall)
	end
	if self.EnabledIn and type(originals.index) == "function" then
		installed.index = setMeta("__index", hookedIndex)
	end
	if type(originals.newindex) == "function" then
		installed.newindex = setMeta("__newindex", hookedNewIndex)
	end

	-- reflect what really got hooked in the toolbar
	if not installed.index then
		self.EnabledIn = false
		if Gui.InBtn then
			Gui.InBtn.Text = "IN: OFF"
			Gui.InBtn.TextColor3 = THEME.TextMuted
		end
	end
	if not installed.namecall then
		self.EnabledOut = false
		if Gui.OutBtn then
			Gui.OutBtn.Text = "OUT: OFF"
			Gui.OutBtn.TextColor3 = THEME.TextMuted
		end
	end

	if installed.namecall or installed.index then
		return true
	end
	return false, "metatable is locked (__namecall/__index could not be patched)"
end

function Spy:Unload()
	self.EnabledIn = false
	self.EnabledOut = false

	if mt then
		if installed.namecall and rawget(mt, "__namecall") == hookedNamecall then
			setMeta("__namecall", originals.namecall)
		end
		if installed.index and rawget(mt, "__index") == hookedIndex then
			setMeta("__index", originals.index)
		end
		if installed.newindex and rawget(mt, "__newindex") == hookedNewIndex then
			setMeta("__newindex", originals.newindex)
		end
	end
	installed.namecall = false
	installed.index = false
	installed.newindex = false

	if self.Connections then
		for _, conn in ipairs(self.Connections) do
			pcall(function()
				conn:Disconnect()
			end)
		end
		table.clear(self.Connections)
	end

	if Gui.Screen then
		pcall(function()
			Gui.Screen:Destroy()
		end)
		Gui.Screen = nil
	end
	if Gui.Root then
		pcall(function()
			Gui.Root:Destroy()
		end)
		Gui.Root = nil
	end

	if genv.DecayRemoteSpy == self then
		genv.DecayRemoteSpy = nil
	end
end

-- =============================================================
-- 8. window
-- =============================================================

local function attachGui(screen)
	local candidates = {}

	if type(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then
			candidates[#candidates + 1] = hui
		end
	end
	local okCore, core = pcall(function()
		return game:GetService("CoreGui")
	end)
	if okCore and core then
		candidates[#candidates + 1] = core
	end
	local okPlr, playerGui = pcall(function()
		return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	end)
	if okPlr and playerGui then
		candidates[#candidates + 1] = playerGui
	end

	for _, container in ipairs(candidates) do
		local ok = pcall(function()
			screen.Parent = container
		end)
		if ok and screen.Parent == container then
			return container
		end
	end
	return nil
end

local function buildGui()
	local screen = mk("ScreenGui", {
		Name = "DecayRemoteSpy",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 9999,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	attachGui(screen)

	local rootClass = "Frame"
	pcall(function()
		local probe = Instance.new("CanvasGroup")
		probe:Destroy()
		rootClass = "CanvasGroup"
	end)

	local root = mk(rootClass, {
		Name = "Root",
		Size = UDim2.new(0, 640, 0, 470),
		Position = UDim2.new(0.5, 0, 0.5, 28),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	})
	if rootClass == "CanvasGroup" then
		root.GroupTransparency = 1
	end
	root.Parent = screen

	local fadeProp = (rootClass == "CanvasGroup") and "GroupTransparency" or "BackgroundTransparency"

	local main = mk("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = THEME.WindowBg,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, root)
	corner(main, 16)
	stroke(main, THEME.Stroke, 0.9, 1)

	local header = mk("Frame", {
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, main)

	local dot = mk("Frame", {
		Size = UDim2.new(0, 8, 0, 8),
		Position = UDim2.new(0, 18, 0, 22),
		BackgroundColor3 = THEME.AccentBlue,
		BorderSizePixel = 0,
	}, header)
	corner(dot, "pill")

	label({
		Text = "RemoteSpy",
		Font = FONT_TITLE,
		TextSize = 18,
		Size = UDim2.new(0, 180, 0, 20),
		Position = UDim2.new(0, 34, 0, 11),
	}, header)

	label({
		Text = string.format("decayclient · v%s · F2", CONFIG.VERSION),
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		Size = UDim2.new(0, 240, 0, 14),
		Position = UDim2.new(0, 34, 0, 30),
	}, header)

	local closeBtn = button("✕", UDim2.new(0, 24, 0, 24), UDim2.new(1, -14, 0, 14), header)
	closeBtn.TextSize = 12
	local minBtn = button("–", UDim2.new(0, 24, 0, 24), UDim2.new(1, -44, 0, 14), header)
	minBtn.TextSize = 14

	local tabs = mk("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.new(0, 0, 0, 48),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, main)

	local logTab = button("Log", UDim2.new(0, 72, 0, 28), UDim2.new(0, 14, 0, 6), tabs)
	logTab.AnchorPoint = Vector2.new(0, 0)
	logTab.TextSize = 12
	logTab.TextColor3 = THEME.TextPrimary

	local remotesTab = button("Remotes", UDim2.new(0, 82, 0, 28), UDim2.new(0, 92, 0, 6), tabs)
	remotesTab.AnchorPoint = Vector2.new(0, 0)
	remotesTab.TextSize = 12
	remotesTab.TextColor3 = THEME.TextMuted

	local body = mk("Frame", {
		Size = UDim2.new(1, -28, 1, -118),
		Position = UDim2.new(0, 14, 0, 88),
		BackgroundColor3 = THEME.PanelBg,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, main)
	corner(body, 14)

	local logPage = mk("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, body)

	local search = mk("TextBox", {
		Size = UDim2.new(1, -304, 0, 32),
		Position = UDim2.new(0, 14, 0, 12),
		BackgroundColor3 = THEME.CardBg,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Text = "",
		PlaceholderText = "Filter by remote, method or arguments…",
		PlaceholderColor3 = THEME.TextMuted,
		TextColor3 = THEME.TextPrimary,
		Font = FONT_BODY,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, logPage)
	corner(search, 10)
	stroke(search, THEME.Stroke, 0.94, 1)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = search

	local inBtn = button("IN: ON", UDim2.new(0, 62, 0, 26), UDim2.new(1, -14, 0, 15), logPage)
	inBtn.TextColor3 = THEME.AccentGreen
	local outBtn = button("OUT: ON", UDim2.new(0, 66, 0, 26), UDim2.new(1, -82, 0, 15), logPage)
	outBtn.TextColor3 = THEME.AccentBlue
	local copyAllBtn = button("Copy All", UDim2.new(0, 62, 0, 26), UDim2.new(1, -154, 0, 15), logPage)
	local clearBtn = button("Clear", UDim2.new(0, 52, 0, 26), UDim2.new(1, -222, 0, 15), logPage)

	local list = mk("ScrollingFrame", {
		Size = UDim2.new(1, -16, 1, -60),
		Position = UDim2.new(0, 8, 0, 52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = THEME.Inactive,
		ClipsDescendants = true,
	}, logPage)

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local listPad = Instance.new("UIPadding")
	listPad.PaddingTop = UDim.new(0, 4)
	listPad.PaddingBottom = UDim.new(0, 4)
	listPad.Parent = list

	local empty = label({
		Text = "Waiting for remote traffic…",
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		Size = UDim2.new(1, 0, 0, 20),
		Position = UDim2.new(0, 0, 0, 96),
		TextXAlignment = Enum.TextXAlignment.Center,
	}, logPage)

	local remotesPage = mk("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
	}, body)

	local scanBtn = button("Scan Remotes", UDim2.new(0, 110, 0, 28), UDim2.new(0, 14, 0, 12), remotesPage)
	scanBtn.AnchorPoint = Vector2.new(0, 0)

	local remoteCount = label({
		Text = "not scanned",
		TextSize = 12,
		TextColor3 = THEME.TextMuted,
		Size = UDim2.new(0, 240, 0, 20),
		Position = UDim2.new(0, 136, 0, 16),
	}, remotesPage)

	local remoteList = mk("ScrollingFrame", {
		Size = UDim2.new(1, -16, 1, -60),
		Position = UDim2.new(0, 8, 0, 52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = THEME.Inactive,
		ClipsDescendants = true,
	}, remotesPage)

	local remoteLayout = Instance.new("UIListLayout")
	remoteLayout.Padding = UDim.new(0, 6)
	remoteLayout.SortOrder = Enum.SortOrder.LayoutOrder
	remoteLayout.Parent = remoteList

	local footer = label({
		Text = "0 events · 0 shown · 0 blocked",
		TextSize = 11,
		TextColor3 = THEME.TextMuted,
		Size = UDim2.new(1, -28, 0, 20),
		Position = UDim2.new(0, 16, 1, -26),
	}, main)

	local hint = label({
		Text = "IN = new connections only (executor limit) · F2 toggle",
		TextSize = 11,
		TextColor3 = THEME.Inactive,
		Size = UDim2.new(0, 320, 0, 20),
		Position = UDim2.new(1, -16, 1, -26),
		AnchorPoint = Vector2.new(1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, main)

	Gui.Screen = screen
	Gui.Root = root
	Gui.Main = main
	Gui.FadeProp = fadeProp
	Gui.Visible = true
	Gui.List = list
	Gui.Empty = empty
	Gui.RemoteList = remoteList
	Gui.Status = footer
	Gui.ScanBtn = scanBtn
	Gui.RemoteCount = remoteCount
	Gui.Search = search
	Gui.InBtn = inBtn
	Gui.OutBtn = outBtn

	-- interactions -------------------------------------------------

	search:GetPropertyChangedSignal("Text"):Connect(function()
		Spy:SetFilter(search.Text)
	end)

	inBtn.MouseButton1Click:Connect(function()
		Spy:SetIn(not Spy.EnabledIn)
		inBtn.Text = Spy.EnabledIn and "IN: ON" or "IN: OFF"
		inBtn.TextColor3 = Spy.EnabledIn and THEME.AccentGreen or THEME.TextMuted
	end)

	outBtn.MouseButton1Click:Connect(function()
		Spy:SetOut(not Spy.EnabledOut)
		outBtn.Text = Spy.EnabledOut and "OUT: ON" or "OUT: OFF"
		outBtn.TextColor3 = Spy.EnabledOut and THEME.AccentBlue or THEME.TextMuted
	end)

	clearBtn.MouseButton1Click:Connect(function()
		Spy:Clear()
		empty.Visible = true
	end)

	copyAllBtn.MouseButton1Click:Connect(function()
		Spy:CopyAll()
	end)

	local function selectTab(which)
		local isLog = which == "log"
		logPage.Visible = isLog
		remotesPage.Visible = not isLog
		logTab.TextColor3 = isLog and THEME.TextPrimary or THEME.TextMuted
		remotesTab.TextColor3 = isLog and THEME.TextMuted or THEME.TextPrimary
		if not isLog and #Spy.RemoteRows == 0 and not Spy.Scanning then
			Spy:ScanRemotes()
		end
	end
	logTab.MouseButton1Click:Connect(function()
		selectTab("log")
	end)
	remotesTab.MouseButton1Click:Connect(function()
		selectTab("remotes")
	end)
	scanBtn.MouseButton1Click:Connect(function()
		if not Spy.Scanning then
			Spy:ScanRemotes()
		end
	end)

	closeBtn.MouseButton1Click:Connect(function()
		Spy:Unload()
	end)

	local collapsed = false
	local function setCollapsed(v)
		collapsed = v
		tabs.Visible = not v
		body.Visible = not v
		footer.Visible = not v
		hint.Visible = not v
		root.Size = v and UDim2.new(0, 640, 0, 48) or UDim2.new(0, 640, 0, 470)
		minBtn.Text = v and "+" or "–"
	end
	minBtn.MouseButton1Click:Connect(function()
		setCollapsed(not collapsed)
	end)

	-- drag ---------------------------------------------------------

	Spy.Connections = Spy.Connections or {}

	local dragging = false
	local dragStart, startPos

	Spy.Connections[#Spy.Connections + 1] = header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = input.Position
			startPos = root.Position
		end
	end)

	Spy.Connections[#Spy.Connections + 1] = UIS.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - dragStart
			root.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)

	Spy.Connections[#Spy.Connections + 1] = UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)

	-- show ---------------------------------------------------------

	local showToken = 0
	local function setVisible(on)
		showToken += 1
		local token = showToken
		Gui.Visible = on
		if on then
			root.Visible = true
			root.Position = UDim2.new(0.5, 0, 0.5, 28)
			root[fadeProp] = 1
			tween(root, TWEEN.SLOW, {
				Position = UDim2.new(0.5, 0, 0.5, 0),
				[fadeProp] = 0,
			})
		else
			tween(root, TWEEN.SLOW, {
				Position = UDim2.new(0.5, 0, 0.5, 28),
				[fadeProp] = 1,
			})
			task.delay(0.26, function()
				if token == showToken then
					root.Visible = false
				end
			end)
		end
	end

	Spy.Connections[#Spy.Connections + 1] = UIS.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == CONFIG.TOGGLE_KEY then
			setVisible(not Gui.Visible)
		end
	end)

	setVisible(true)
	Spy.setVisible = setVisible
end

-- =============================================================
-- 9. boot
-- =============================================================

local previous = genv.DecayRemoteSpy
if type(previous) == "table" and type(previous.Unload) == "function" then
	pcall(function()
		previous:Unload()
	end)
end

buildGui()
genv.DecayRemoteSpy = Spy

Spy.Connections[#Spy.Connections + 1] = RunService.Heartbeat:Connect(function()
	if Spy.Dirty then
		Spy.Dirty = false
		Spy:Flush()
	end
end)

local ok, err = Spy:Install()
if not ok then
	warn(string.format("[decayclient] RemoteSpy could not hook: %s", tostring(err)))
	if Gui.Status then
		Gui.Status.Text = "hook failed: " .. tostring(err)
	end
end

Spy:UpdateStatus()
print(string.format("[decayclient] RemoteSpy v%s loaded", CONFIG.VERSION))

return Spy
