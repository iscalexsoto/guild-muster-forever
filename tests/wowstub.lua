-- wowstub.lua - a small stand-in for the WoW UI runtime: frames, regions, anchors,
-- scripts, events and timers. Enough to run SoulscraftUI and take a picture of it.
-- Python gives: py_measure(font, size, text, width, wrap, spacing) -> w, h and py_emit(...)

SIM = { unknown = {}, missing = {}, prints = {}, time = 0 }
local regions, serial = {}, 0
local timers, tickers = {}, {}
local eventFrames = {}

-- Secret values: what the game hides from addons in combat. They can be passed around,
-- formatted and shown, but arithmetic, ordering, concatenation and maths on them fail.
-- (Lua 5.1 cannot trap == and ~= between a secret and a plain value: those are reviewed by hand.)
local secretOf = setmetatable({}, { __mode = "k" })
local realType = type
local function isSecret(v) return realType(v) == "userdata" and secretOf[v] ~= nil end
local function bad(what) return function() error("attempt to " .. what .. " a secret value (execution tainted by the addon)", 2) end end
function SIM.secret(v)
	if v == nil or isSecret(v) then return v end
	local p = newproxy(true)
	local m = getmetatable(p)
	m.__add, m.__sub, m.__mul, m.__div, m.__mod, m.__pow, m.__unm = bad("perform arithmetic on"), bad("perform arithmetic on"),
		bad("perform arithmetic on"), bad("perform arithmetic on"), bad("perform arithmetic on"), bad("perform arithmetic on"), bad("perform arithmetic on")
	m.__lt, m.__le, m.__concat, m.__len, m.__index, m.__call = bad("compare"), bad("compare"), bad("concatenate"), bad("get length of"), bad("index"), bad("call")
	m.__eq = bad("compare")
	secretOf[p] = { v }
	return p
end
function SIM.reveal(v) if isSecret(v) then return secretOf[v][1] end return v end
function issecretvalue(v) return isSecret(v) end
function type(v) if isSecret(v) then return realType(secretOf[v][1]) end return realType(v) end
do
	local realFormat = string.format
	string.format = function(f, ...)
		local args, hidden = { ... }, false
		for i = 1, select("#", ...) do
			if isSecret(args[i]) then args[i] = secretOf[args[i]][1] hidden = true end
		end
		local out = realFormat(f, unpack(args, 1, select("#", ...)))
		return hidden and SIM.secret(out) or out
	end
	for _, name in ipairs({ "floor", "ceil", "max", "min", "abs" }) do
		local real = math[name]
		math[name] = function(...)
			for i = 1, select("#", ...) do
				if isSecret((select(i, ...))) then error("attempt to perform arithmetic on a secret value (math." .. name .. ")", 2) end
			end
			return real(...)
		end
	end
	local realTonumber, realTostring = tonumber, tostring
	tonumber = function(v, b) if isSecret(v) then error("tonumber on a secret value", 2) end return realTonumber(v, b) end
	tostring = function(v) if isSecret(v) then error("tostring on a secret value", 2) end return realTostring(v) end
	for _, name in ipairs({ "find", "match", "gsub", "sub", "len", "lower", "upper", "rep" }) do
		local real = string[name]
		string[name] = function(sv, ...) if isSecret(sv) then error("string." .. name .. " on a secret value", 2) end return real(sv, ...) end
	end
end
local function noSecret(what, ...)
	for i = 1, select("#", ...) do
		if isSecret((select(i, ...))) then error(what .. " does not take a secret value", 3) end
	end
end

local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local PT = { TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
	RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 } }

local M = {}
local mt = { __index = function(t, k)
	local v = M[k]
	if v ~= nil then return v end
	if type(k) == "string" and k:match("^%u") and not rawget(t, "_").strict then
		SIM.unknown[k] = (SIM.unknown[k] or 0) + 1
		return function() end
	end
	return nil
end }

local FRAMES = { Frame = true, Button = true, StatusBar = true, PlayerModel = true, ModelScene = true, GameTooltip = true,
	ScrollFrame = true, SimpleHTML = true, EditBox = true, Slider = true, CheckButton = true, Cooldown = true, Model = true }

local function new(kind, parent, name)
	serial = serial + 1
	local r = setmetatable({}, mt)
	local s = { id = serial, kind = kind, parent = parent, name = name, points = {}, shown = true, alpha = 1,
		children = {}, regions = {}, scripts = {}, isFrame = FRAMES[kind] or false, scale = 1 }
	rawset(r, "_", s)
	regions[serial] = r
	if parent then
		local ps = parent._
		if s.isFrame then
			ps.children[#ps.children + 1] = r
			s.level = (ps.level or 0) + 1
		else
			ps.regions[#ps.regions + 1] = r
		end
	else
		s.level = 0
	end
	if name then _G[name] = r end
	return r
end
SIM.new = new

---------------------------------------------------------------------------- common

local cache = {}
function SIM.invalidate() cache = {} end
local function dirty() cache = {} end

function M:GetObjectType() return self._.kind end
function M:IsObjectType(k) return self._.kind == k or (k == "Frame" and self._.isFrame) end
function M:GetName() return self._.name end
function M:GetParent() return self._.parent end
function M:IsForbidden() return false end
function M:GetDebugName() return self._.name or (self._.kind .. self._.id) end
function M:SetParent(p) dirty()
	local s = self._
	local old = s.parent
	if old then
		local list = s.isFrame and old._.children or old._.regions
		for i, c in ipairs(list) do if c == self then table.remove(list, i) break end end
	end
	s.parent = p
	if p then
		local list = s.isFrame and p._.children or p._.regions
		list[#list + 1] = self
	end
end

function M:SetPoint(point, a, b, c, d) dirty() noSecret("SetPoint", point, a, b, c, d)
	assert(PT[point], "SetPoint: bad point " .. tostring(point))
	local rel, relPoint, x, y
	if type(a) == "number" then x, y = a, b
	elseif type(b) == "number" then rel, x, y = a, b, c
	else rel, relPoint, x, y = a, b, c, d end
	if type(rel) == "string" then rel = assert(_G[rel], "SetPoint: no frame " .. rel) end
	if rel ~= nil then assert(type(rel) == "table" and rawget(rel, "_"), "SetPoint: bad relative") end
	if relPoint ~= nil then assert(PT[relPoint], "SetPoint: bad relative point " .. tostring(relPoint)) end
	assert(x == nil or type(x) == "number", "SetPoint: bad x")
	assert(y == nil or type(y) == "number", "SetPoint: bad y")
	local p = { point = point, rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0 }
	local pts = self._.points
	for i, q in ipairs(pts) do if q.point == point then pts[i] = p return end end
	pts[#pts + 1] = p
end
function M:SetAllPoints(rel) dirty()
	self._.points = {}
	self:SetPoint("TOPLEFT", rel, "TOPLEFT", 0, 0)
	self:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0)
end
function M:ClearAllPoints() dirty() self._.points = {} end
-- The game places a scroll child at the scroll frame's top left, moved up by the scroll.
function M:SetScrollChild(child) self._.scrollChild = child
	child:ClearAllPoints() child:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0) end
function M:SetVerticalScroll(v) local c = self._.scrollChild
	if c then c:ClearAllPoints() c:SetPoint("TOPLEFT", self, "TOPLEFT", 0, v or 0) end end

function M:GetNumPoints() return #self._.points end
function M:GetPoint(i)
	local p = self._.points[i or 1]
	if p then return p.point, p.rel or self._.parent, p.relPoint, p.x, p.y end
end
function M:SetSize(w, h) dirty() assert(type(w) == "number" and type(h) == "number", "SetSize") self._.width, self._.height = w, h end
function M:SetWidth(w) dirty() noSecret("SetWidth", w) assert(type(w) == "number", "SetWidth") self._.width = w end
function M:SetHeight(h) dirty() noSecret("SetHeight", h) assert(type(h) == "number", "SetHeight") self._.height = h end
function M:SetScale(v) self._.scale = v end
function M:GetScale() return self._.scale end
function M:GetEffectiveScale() return 1 end


local function natural(r)
	local s = r._
	if s.kind ~= "FontString" then return s.width or 0, s.height or 0 end
	return nil
end

local rect
function rect(r, depth)
	depth = depth or 0
	if depth > 60 then error("anchor loop at " .. r:GetDebugName()) end
	local s = r._
	local c = cache[s.id]
	if c then return c[1], c[2], c[3], c[4] end
	if s.fixed then return s.fixed[1], s.fixed[2], s.fixed[3], s.fixed[4] end
	local L, R, T, B, CX, CY
	for _, p in ipairs(s.points) do
		local rel = p.rel or s.parent or UIParent
		local l, b, rr, t = rect(rel, depth + 1)
		local f, g = PT[p.relPoint], PT[p.point]
		local px, py = l + (rr - l) * f[1] + p.x, b + (t - b) * f[2] + p.y
		if g[1] == 0 then L = px elseif g[1] == 1 then R = px else CX = px end
		if g[2] == 0 then B = py elseif g[2] == 1 then T = py else CY = py end
	end
	if ((T or B) and CY) or ((L or R) and CX) then
		SIM.conflicts = SIM.conflicts or {}
		SIM.conflicts[r:GetDebugName() .. " " .. (s.kind == "FontString" and tostring(s.text):sub(1, 30) or "")] = true
	end
	local w, h = s.width, s.height
	if L and R then w = R - L end
	if T and B then h = T - B end
	if s.kind == "FontString" then
		local wrapW = (w and w > 0) and w or 0
		local nw, nh = py_measure(s.font or "", s.size or 12, tostring(s.text or ""), wrapW, s.wrap ~= false and wrapW > 0, s.spacing or 0)
		s.naturalW, s.naturalH = nw, nh
		if not (w and w > 0) then w = nw end
		if not (h and h > 0) then h = nh end
	end
	w, h = w or 0, h or 0
	if not L then
		if R then L = R - w elseif CX then L = CX - w / 2 else L = 0 end
	end
	if not R then R = L + w end
	if not B then
		if T then B = T - h elseif CY then B = CY - h / 2 else B = 0 end
	end
	if not T then T = B + h end
	cache[s.id] = { L, B, R, T }
	return L, B, R, T
end
SIM.rect = rect

function M:GetLeft() return (rect(self)) end
function M:GetBottom() local _, b = rect(self) return b end
function M:GetRight() local _, _, r = rect(self) return r end
function M:GetTop() local _, _, _, t = rect(self) return t end
function M:GetWidth() local l, _, r = rect(self) return r - l end
function M:GetHeight() local _, b, _, t = rect(self) return t - b end
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetCenter() local l, b, r, t = rect(self) return (l + r) / 2, (b + t) / 2 end
function M:GetRect() local l, b, r, t = rect(self) return l, b, r - l, t - b end

---------------------------------------------------------------------------- visibility

local function fire(r, script, ...)
	local fn = r._.scripts[script]
	if fn then fn(r, ...) end
end
SIM.fireScript = fire

local function visible(r)
	while r do
		if not r._.shown then return false end
		r = r._.parent
	end
	return true
end

local function cascade(r, script)
	fire(r, script)
	for _, c in ipairs({ unpack(r._.children) }) do
		if c._.shown then cascade(c, script) end
	end
end

function M:Show()
	local s = self._
	if s.shown then return end
	s.shown = true
	if s.isFrame and visible(self) then cascade(self, "OnShow") end
end
function M:Hide()
	local s = self._
	if not s.shown then return end
	local was = s.isFrame and visible(self)
	s.shown = false
	if was then cascade(self, "OnHide") end
end
function M:SetShown(v) noSecret("SetShown", v) if v then self:Show() else self:Hide() end end
function M:IsShown() return self._.shown end
function M:IsVisible() return visible(self) end
function M:SetAlpha(a) noSecret("SetAlpha", a) assert(type(a) == "number", "SetAlpha") self._.alpha = a end
function M:GetAlpha() return self._.alpha end
function M:SetIgnoreParentAlpha(v) self._.ignoreAlpha = v and true or false end
function M:IsIgnoringParentAlpha() return self._.ignoreAlpha or false end

---------------------------------------------------------------------------- frames

local function strataOf(r)
	while r do
		if r._.strata then return r._.strata end
		r = r._.parent
	end
	return "MEDIUM"
end
function M:SetFrameStrata(v) assert(STRATA[v], "bad strata " .. tostring(v)) self._.strata = v end
function M:GetFrameStrata() return strataOf(self) end
function M:SetFrameLevel(v)
	assert(type(v) == "number" and v >= 0 and v < 10000, "bad frame level " .. tostring(v))
	local s = self._
	local delta = v - (s.level or 0)
	s.level = v
	local function shift(f)
		for _, c in ipairs(f._.children) do
			c._.level = math.max(0, (c._.level or 0) + delta)
			shift(c)
		end
	end
	shift(self)
end
function M:GetFrameLevel() return self._.level or 0 end
function M:GetChildren() return unpack(self._.children) end
function M:GetRegions() return unpack(self._.regions) end
function M:GetNumChildren() return #self._.children end

function M:CreateTexture(name, layer, template, sub)
	local t = new("Texture", self, name)
	t._.layer, t._.sub = layer or "ARTWORK", sub or 0
	assert(LAYER[t._.layer], "bad layer " .. tostring(layer))
	t._.color = { 1, 1, 1, 1 }
	return t
end
function M:CreateFontString(name, layer, template)
	local t = new("FontString", self, name)
	t._.layer, t._.sub = layer or "ARTWORK", 0
	t._.color = { 1, 1, 1, 1 }
	t._.text = ""
	return t
end

function M:SetScript(name, fn) assert(fn == nil or type(fn) == "function", "SetScript") self._.scripts[name] = fn end
function M:GetScript(name) return self._.scripts[name] end
function M:HasScript() return true end
function M:HookScript(name, fn)
	local old = self._.scripts[name]
	self._.scripts[name] = old and function(...) old(...) fn(...) end or fn
end
function M:RegisterEvent(e)
	assert(type(e) == "string", "RegisterEvent")
	if SIM.badEvents and SIM.badEvents[e] then error("unknown event " .. e) end
	eventFrames[e] = eventFrames[e] or {}
	eventFrames[e][self] = true
end
function M:UnregisterEvent(e) if eventFrames[e] then eventFrames[e][self] = nil end end
function M:UnregisterAllEvents() for _, t in pairs(eventFrames) do t[self] = nil end end
function M:RegisterUnitEvent(e) self:RegisterEvent(e) end
function M:IsEventRegistered(e) return eventFrames[e] and eventFrames[e][self] or false end
function M:EnableMouse(v) self._.mouse = v and true or false end
function M:IsMouseEnabled() return self._.mouse or false end
function M:EnableMouseWheel(v) self._.wheel = v and true or false end
function M:RegisterForClicks() end
function M:RegisterForDrag() end
function M:SetMovable() end
function M:SetClampedToScreen() end
function M:Click(button) fire(self, "OnClick", button or "LeftButton") end
SIM.cx, SIM.cy = 0, 0
function GetCursorPosition() return SIM.cx, SIM.cy end
function M:IsMouseOver()
	if not visible(self) then return false end
	SIM.invalidate()
	local l, b, r, t = rect(self)
	return SIM.cx >= l and SIM.cx <= r and SIM.cy >= b and SIM.cy <= t
end
function M:SetFocus() self._.focus = true end
function M:ClearFocus() self._.focus = nil end
function M:HasFocus() return self._.focus or false end
function M:GetID() return self._.idn or 0 end
function M:SetID(v) self._.idn = v end

---------------------------------------------------------------------------- textures

function M:SetTexture(path) path = SIM.reveal(path) self._.texture = path self._.solid = nil end
function M:GetTexture() return self._.texture end
function M:SetColorTexture(r, g, b, a) self._.texture = "Interface\\Buttons\\WHITE8X8" self._.color = { r, g, b, a or 1 } end
function M:SetAtlas(a) self._.texture = "atlas:" .. tostring(a) end

-- button textures: normal, pushed, highlight (mouse over only), checked (check buttons)
local function buttonTex(self, key, path, layer, blend)
	local t = rawget(self, "_tex_" .. key)
	if not t then
		t = self:CreateTexture(nil, layer)
		t:SetAllPoints(self)
		rawset(self, "_tex_" .. key, t)
	end
	if path ~= nil then t:SetTexture(path) end
	if blend then t:SetBlendMode(blend) end
	return t
end
function M:SetNormalTexture(p) buttonTex(self, "normal", p, "ARTWORK") end
function M:GetNormalTexture() return buttonTex(self, "normal", nil, "ARTWORK") end
function M:SetPushedTexture(p) local t = buttonTex(self, "pushed", p, "ARTWORK") t._.shown = false end
function M:SetDisabledTexture(p) local t = buttonTex(self, "disabled", p, "ARTWORK") t._.shown = false end
function M:SetHighlightTexture(p, blend) buttonTex(self, "highlight", p, "HIGHLIGHT", blend) end
function M:GetHighlightTexture() return buttonTex(self, "highlight", nil, "HIGHLIGHT") end
function M:SetCheckedTexture(p)
	local t = buttonTex(self, "checked", p, "OVERLAY")
	t._.shown = self._.checked or false
end
function M:SetChecked(v)
	self._.checked = v and true or false
	local t = rawget(self, "_tex_checked")
	if t then t._.shown = self._.checked end
end
function M:GetChecked() return self._.checked or false end
function M:Enable() self._.disabled = nil end
function M:Disable() self._.disabled = true end
function M:IsEnabled() return not self._.disabled end
function M:SetEnabled(v) self._.disabled = not v or nil end
function M:LockHighlight() self._.lockedHL = true end
function M:UnlockHighlight() self._.lockedHL = nil end
function M:SetMotionScriptsWhileDisabled() end
function M:SetVertexColor(r, g, b, a)
	assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetVertexColor")
	self._.color = { r, g, b, a or 1 }
end
function M:GetVertexColor() return unpack(self._.color) end
function M:SetTexCoord(a, b, c, d) self._.coord = { a, b, c, d } end
function M:SetDrawLayer(layer, sub) assert(LAYER[layer], "bad layer") self._.layer = layer if sub then self._.sub = sub end end
function M:GetDrawLayer() return self._.layer, self._.sub end
function M:SetBlendMode(m) self._.blend = m end
function M:SetDesaturated(v) noSecret("SetDesaturated", v) self._.desat = v and true or false end

---------------------------------------------------------------------------- font strings

function M:SetFont(path, size, flags) dirty()
	assert(type(path) == "string" and type(size) == "number", "SetFont")
	self._.font, self._.size, self._.flags = path, size, flags
	return true
end
function M:GetFont() return self._.font, self._.size, self._.flags end
function M:SetFontObject() end
function M:SetText(t, r, g, b) dirty()
	if self._.kind == "GameTooltip" then self._.lines = { tostring(t) } return end
	if isSecret(t) then self._.secretText = true t = secretOf[t][1] else self._.secretText = nil end
	assert(t == nil or type(t) == "string" or type(t) == "number", "SetText: " .. type(t))
	self._.text = t == nil and "" or tostring(t)
	if self._.kind == "EditBox" then fire(self, "OnTextChanged", false) end
end
function M:SetFormattedText(f, ...) dirty() self._.text = string.format(f, ...) end
function M:GetText() return self._.text end
function M:SetTextColor(r, g, b, a)
	assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetTextColor")
	self._.color = { r, g, b, a or 1 }
end
function M:SetJustifyH(v) assert(v == "LEFT" or v == "CENTER" or v == "RIGHT", "SetJustifyH") self._.justifyH = v end
function M:SetJustifyV(v) assert(v == "TOP" or v == "MIDDLE" or v == "BOTTOM", "SetJustifyV") self._.justifyV = v end
function M:SetWordWrap(v) dirty() self._.wrap = v and true or false end
function M:SetSpacing(v) dirty() self._.spacing = v end
function M:SetShadowOffset() end
function M:SetShadowColor() end
function M:SetMaxLines() end
function M:SetNonSpaceWrap() end
function M:GetStringHeight() rect(self) if self._.secretText then return SIM.secret(self._.naturalH or 0) end return self._.naturalH or 0 end
function M:GetStringWidth() rect(self) if self._.secretText then return SIM.secret(self._.naturalW or 0) end return self._.naturalW or 0 end
function M:GetUnboundedStringWidth()
	local w = py_measure(self._.font or "", self._.size or 12, tostring(self._.text or ""), 0, false, 0)
	return w
end
function M:IsTruncated()
	if self._.wrap then return false end
	return self:GetUnboundedStringWidth() > self:GetWidth() + 0.5
end

---------------------------------------------------------------------------- status bars, models, tooltips

function M:SetMinMaxValues(a, b) self._.min, self._.max = a, b end
function M:GetMinMaxValues() return self._.min or 0, self._.max or 1 end
function M:SetValue(v) self._.value = SIM.reveal(v) end
function M:GetValue() return self._.value or 0 end
function M:SetStatusBarTexture(p) self._.barTexture = p end
function M:SetStatusBarColor(r, g, b, a)
	assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetStatusBarColor")
	self._.barColor = { r, g, b, a or 1 }
end
function M:GetStatusBarTexture() return nil end
function M:SetUnit(u) self._.unit = u end
function M:SetPortraitZoom(z) assert(type(z) == "number", "SetPortraitZoom") end
function M:SetFacing(f) self._.facing = f end
function M:GetFacing() return self._.facing or 0 end
function M:SetOwner(owner, anchor) assert(type(owner) == "table", "SetOwner") self._.owner = owner end
function M:AddLine(t) self._.lines = self._.lines or {} table.insert(self._.lines, tostring(t)) end
function M:AddDoubleLine(a, b) self:AddLine(tostring(a) .. "  " .. tostring(b)) end
function M:SetInventoryItem() return true end
function M:SetBagItem() end
function M:SetHyperlink() end
function M:SetCurrencyToken(i) assert(type(i) == "number", "SetCurrencyToken") self._.lines = { "currency " .. i } end
function M:ClearLines() self._.lines = {} end

---------------------------------------------------------------------------- globals

function CreateFrame(kind, name, parent, template)
	assert(FRAMES[kind], "CreateFrame: unknown type " .. tostring(kind))
	if SIM.badFrameTypes and SIM.badFrameTypes[kind] then error("CreateFrame: " .. kind .. " not available") end
	if template and SIM.noTemplates then error("CreateFrame: template " .. template .. " not found") end
	local f = new(kind, parent, name)
	if kind == "ModelScene" then f._.template = template end
	if template and SIM.applyTemplate then SIM.applyTemplate(f, template, kind) end
	return f
end

UIParent = new("Frame", nil, "UIParent")
UIParent._.fixed = { 0, 0, 1600, 900 }
WorldFrame = new("Frame", nil, "WorldFrame")
WorldFrame._.fixed = { 0, 0, 1600, 900 }
GameTooltip = new("GameTooltip", UIParent, "GameTooltip")
GameTooltip._.shown = false
UIErrorsFrame = new("Frame", UIParent, "UIErrorsFrame")
rawset(UIErrorsFrame, "AddMessage", function(_, msg) SIM.prints[#SIM.prints + 1] = "[error frame] " .. tostring(msg) end)

function SIM.fire(event, ...)
	local list = {}
	for f in pairs(eventFrames[event] or {}) do list[#list + 1] = f end
	table.sort(list, function(a, b) return a._.id < b._.id end)
	for _, f in ipairs(list) do fire(f, "OnEvent", event, ...) end
end

C_Timer = {}
function C_Timer.After(delay, fn)
	assert(type(delay) == "number" and type(fn) == "function", "C_Timer.After")
	timers[#timers + 1] = { at = SIM.time + delay, fn = fn }
end
function C_Timer.NewTicker(interval, fn, iterations)
	assert(type(interval) == "number" and type(fn) == "function", "C_Timer.NewTicker")
	local t = { interval = interval, fn = fn, at = SIM.time + interval, left = iterations }
	function t:Cancel() self.cancelled = true end
	function t:IsCancelled() return self.cancelled or false end
	tickers[#tickers + 1] = t
	return t
end
function C_Timer.NewTimer(delay, fn) return C_Timer.NewTicker(delay, fn, 1) end

function SIM.advance(seconds, step)
	step = step or 0.1
	local stop = SIM.time + seconds
	while SIM.time < stop - 1e-9 do
		SIM.time = SIM.time + step
		local due = {}
		for i = #timers, 1, -1 do
			if timers[i].at <= SIM.time + 1e-9 then table.insert(due, 1, table.remove(timers, i)) end
		end
		for _, t in ipairs(due) do t.fn() end
		for _, t in ipairs({ unpack(tickers) }) do
			if not t.cancelled and t.at <= SIM.time + 1e-9 then
				t.at = t.at + t.interval
				if t.left then t.left = t.left - 1 if t.left <= 0 then t.cancelled = true end end
				t.fn(t)
			end
		end
		for i = #tickers, 1, -1 do if tickers[i].cancelled then table.remove(tickers, i) end end
		for i = 1, serial do
			local r = regions[i]
			local fn = r._.scripts.OnUpdate
			if fn and r._.isFrame and visible(r) then fn(r, step) end
		end
	end
end
function SIM.tickers() return #tickers end

function GetTime() return SIM.time end
function print(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
	SIM.prints[#SIM.prints + 1] = table.concat(parts, " ")
end

strmatch, strtrim, strlower, strupper, strfind, strsub, strlen, format, gsub, strrep =
	string.match, function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end, string.lower, string.upper, string.find, string.sub, string.len, string.format, string.gsub, string.rep
tinsert, tremove, wipe = table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
strsplit = function(sep, s) local out = {} for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end return unpack(out) end
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function CopyTable(t) local o = {} for k, v in pairs(t) do o[k] = type(v) == "table" and CopyTable(v) or v end return o end
function Mixin(o, ...) for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do o[k] = v end end return o end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a or 1, GetRGB = function(s) return s.r, s.g, s.b end, GetRGBA = function(s) return s.r, s.g, s.b, s.a end } end
function hooksecurefunc(a, b, c)
	if type(a) == "table" then local old = a[b] a[b] = function(...) local r = { old(...) } c(...) return unpack(r) end
	else local old = _G[a] _G[a] = function(...) local r = { old(...) } b(...) return unpack(r) end end
end

---------------------------------------------------------------------------- picture

-- Sends everything visible to Python, bottom to top.
function SIM.snapshot()
	SIM.invalidate()
	local out = {}
	local function alphaOf(r)
		local a = 1
		while r do
			a = a * r._.alpha
			if r._.ignoreAlpha then break end
			r = r._.parent
		end
		return a
	end
	for i = 1, serial do
		local r = regions[i]
		local s = r._
		if visible(r) and r ~= UIParent and r ~= WorldFrame then
			local frame = s.isFrame and r or s.parent
			local fs = frame._
			local ok, l, b, rr, t = pcall(rect, r)
			if not ok then error("layout of " .. r:GetDebugName() .. ": " .. tostring(l)) end
			local a = alphaOf(r)
			local key = { STRATA[strataOf(frame)], fs.level or 0, fs.id }
			if s.kind == "Texture" and s.texture and a > 0 and (s.layer ~= "HIGHLIGHT" or SIM.hover == frame) then
				local c, k = s.color, s.coord or { 0, 1, 0, 1 }
				out[#out + 1] = { key, LAYER[s.layer], s.sub, s.id, "tex", l, b, rr, t, a, tostring(s.texture),
					c[1], c[2], c[3], c[4], k[1], k[2], k[3], k[4], s.blend or "", s.desat and 1 or 0 }
			elseif s.kind == "FontString" and s.text ~= "" and a > 0 then
				local c = s.color
				out[#out + 1] = { key, LAYER[s.layer], s.sub, s.id, "text", l, b, rr, t, a, s.text,
					c[1], c[2], c[3], c[4], s.font or "", s.size or 12, s.justifyH or "CENTER", s.justifyV or "MIDDLE",
					(s.wrap ~= false) and 1 or 0, s.spacing or 0, s.flags or "" }
			elseif s.kind == "EditBox" and (s.text or "") ~= "" and a > 0 then
				local c = s.color
				out[#out + 1] = { key, 4, 0, s.id, "text", l + 6, b, rr - 6, t, a, s.text,
					c[1], c[2], c[3], c[4], s.font or "", s.size or 12, "LEFT", "MIDDLE", 0, 0, "" }
			elseif s.kind == "StatusBar" and a > 0 then
				local c = s.barColor or { 1, 1, 1, 1 }
				local lo, hi = s.min or 0, s.max or 1
				local value = s.value or 0
				if isSecret(value) or isSecret(lo) or isSecret(hi) then value, lo, hi = 0.6, 0, 1 end -- the game knows; a picture just needs something
				local f = hi > lo and (value - lo) / (hi - lo) or 0
				f = math.max(0, math.min(1, f))
				out[#out + 1] = { key, 3, 0, s.id, "tex", l, b, l + (rr - l) * f, t, a, tostring(s.barTexture or ""),
					c[1], c[2], c[3], c[4], 0, f, 0, 1, "", 0 }
			elseif (s.kind == "PlayerModel" or s.kind == "ModelScene") and a > 0 then
				out[#out + 1] = { key, 3, 0, s.id, "model", l, b, rr, t, a, s.kind }
			end
		end
	end
	table.sort(out, function(x, y)
		for i = 1, 3 do if x[1][i] ~= y[1][i] then return x[1][i] < y[1][i] end end
		if x[2] ~= y[2] then return x[2] < y[2] end
		if x[3] ~= y[3] then return x[3] < y[3] end
		return x[4] < y[4]
	end)
	for _, d in ipairs(out) do py_emit(unpack(d, 5)) end
	return #out
end

-- The frame under a point that takes the mouse (top-most), for click tests.
function SIM.hit(x, y, wheel)
	SIM.invalidate()
	local best, bestKey
	for i = 1, serial do
		local r = regions[i]
		local s = r._
		local takes
		if wheel then takes = s.wheel else takes = s.mouse or s.scripts.OnClick or s.scripts.OnEnter end
		if s.isFrame and takes and visible(r) and r ~= UIParent then
			local l, b, rr, t = rect(r)
			if x >= l and x <= rr and y >= b and y <= t then
				local key = STRATA[strataOf(r)] * 1e9 + (s.level or 0) * 1e5 + s.id
				if not bestKey or key > bestKey then best, bestKey = r, key end
			end
		end
	end
	return best
end

-- Undefined globals read by the addon (optional game functions, or typos).
setmetatable(_G, { __index = function(_, k)
	if type(k) == "string" then SIM.missing[k] = (SIM.missing[k] or 0) + 1 end
	return nil
end })

function SIM.wheel(x, y, delta, times)
	for _ = 1, times or 1 do
		local f = SIM.hit(x, y, true)
		if f then SIM.fireScript(f, "OnMouseWheel", delta) end
	end
end
