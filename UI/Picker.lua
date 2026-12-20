-- Guild Muster Forever: a day picker (a month calendar) and a time picker (hour and minutes). Both only
-- write text: the caller decides where it goes. Nothing here is saved as a date.
local _, NS = ...
local L, UI = NS.L, NS.UI
local C = UI.COLORS

local Pick = {}
UI.Pick = Pick

local function DayNumber(y, m, d) return y * 10000 + m * 100 + d end
local function Today() return date("*t", time()) end

-- "Saturday, Dec 19" / "sábado 19 dic"
function Pick.DateText(t)
    local text = L.DATE_FMT:gsub("{W}", L.WEEKDAYS[t.wday]):gsub("{M}", L.MONTHS_SHORT[t.month]):gsub("{D}", tostring(t.day))
    return text
end

-- A flat text button: no art, a soft highlight under the mouse.
local function TextButton(parent, w, h, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.sel = UI.Fill(b, { 1, 0.82, 0, 0.30 }, "BACKGROUND")
    b.sel:Hide()
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetTexture("Interface\\Buttons\\WHITE8X8")
    b.hl:SetVertexColor(1, 1, 1, 0.12)
    b.hl:SetAllPoints(b)
    b.label = UI.Text(b, size or 12, C.text, "CENTER")
    b.label:SetAllPoints(b)
    b:RegisterForClicks("LeftButtonUp")
    return b
end

local function Arrow(parent, dir, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(24, 24)
    local base = "Interface\\Buttons\\UI-SpellbookIcon-" .. (dir < 0 and "PrevPage" or "NextPage")
    b:SetNormalTexture(base .. "-Up")
    b:SetPushedTexture(base .. "-Down")
    b:SetDisabledTexture(base .. "-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("PreClick", function() UI.TraceClick(dir < 0 and "month <" or "month >") end)
    b:SetScript("OnClick", onClick)
    return b
end

-- ---------------------------------------------------------------------------------------
-- Day picker

local cal
local CELL_W, CELL_H = 28, 22

local function FillMonth()
    local y, m = cal.year, cal.month
    cal.title:SetText(L.MONTHS[m] .. " " .. y)
    local now = Today()
    local today = DayNumber(now.year, now.month, now.day)
    cal.prev:SetEnabled(DayNumber(y, m, 1) > DayNumber(now.year, now.month, 1))
    local first = date("*t", time({ year = y, month = m, day = 1, hour = 12 }))
    local days = date("*t", time({ year = y, month = m + 1, day = 0, hour = 12 })).day
    local offset = (first.wday - L.WEEK_START) % 7
    for i, b in ipairs(cal.days) do
        local d = i - offset
        if d >= 1 and d <= days then
            local n = DayNumber(y, m, d)
            b.day, b.past = d, n < today
            b.label:SetText(d)
            if b.past then b.label:SetTextColor(0.4, 0.4, 0.4, 1)
            elseif n == today then b.label:SetTextColor(unpack(C.gold))
            else b.label:SetTextColor(unpack(C.text)) end
            b.sel:SetShown(cal.selected == n)
            b:Show()
        else
            b.day = nil
            b:Hide()
        end
    end
end

local function BuildCalendar()
    cal = UI.Dialog(UIParent)
    cal:SetFrameStrata("FULLSCREEN_DIALOG")
    cal:SetSize(7 * CELL_W + 28, 64 + 6 * CELL_H + 16)
    cal.prev = Arrow(cal, -1, function()
        cal.month = cal.month - 1
        if cal.month < 1 then cal.month, cal.year = 12, cal.year - 1 end
        FillMonth()
    end)
    cal.prev:SetPoint("TOPLEFT", cal, "TOPLEFT", 10, -10)
    cal.next = Arrow(cal, 1, function()
        cal.month = cal.month + 1
        if cal.month > 12 then cal.month, cal.year = 1, cal.year + 1 end
        FillMonth()
    end)
    cal.next:SetPoint("TOPRIGHT", cal, "TOPRIGHT", -10, -10)
    cal.title = UI.Text(cal, 13, C.gold, "CENTER")
    cal.title:SetPoint("LEFT", cal.prev, "RIGHT", 2, 0)
    cal.title:SetPoint("RIGHT", cal.next, "LEFT", -2, 0)
    cal.heads = {}
    for c = 1, 7 do
        local h = UI.Text(cal, 10, C.dim, "CENTER")
        h:SetSize(CELL_W, 14)
        h:SetPoint("TOPLEFT", cal, "TOPLEFT", 14 + (c - 1) * CELL_W, -42)
        h:SetText(L.DAYS_SHORT[((L.WEEK_START - 1 + c - 1) % 7) + 1])
        cal.heads[c] = h
    end
    cal.days = {}
    for i = 1, 42 do
        local r, c = math.floor((i - 1) / 7), (i - 1) % 7
        local b = TextButton(cal, CELL_W, CELL_H)
        b:SetPoint("TOPLEFT", cal, "TOPLEFT", 14 + c * CELL_W, -60 - r * CELL_H)
        b:SetScript("PreClick", function(self) UI.TraceClick("day " .. tostring(self.day)) end)
        b:SetScript("OnClick", function(self)
            if not self.day or self.past then return end
            local t = date("*t", time({ year = cal.year, month = cal.month, day = self.day, hour = 12 }))
            cal:Hide()
            if cal.onPick then cal.onPick(t, Pick.DateText(t)) end
        end)
        cal.days[i] = b
    end
    cal:Hide()
end

-- anchor: the frame it opens under. selected: { year, month, day } or nil.
function Pick.Date(anchor, selected, onPick)
    if not cal then BuildCalendar() end
    if cal:IsShown() and cal.anchor == anchor then cal:Hide() return end
    Pick.HideAll()
    local now = Today()
    local base = selected or now
    cal.year, cal.month = base.year, base.month
    cal.selected = selected and DayNumber(selected.year, selected.month, selected.day) or nil
    cal.onPick, cal.anchor = onPick, anchor
    FillMonth()
    cal:ClearAllPoints()
    cal:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    cal:Show()
end

-- ---------------------------------------------------------------------------------------
-- Time picker

local clock

-- values: what - and + (and the mouse wheel) step through.
-- lo, hi (optional): the number is a box the user can type in; any whole number from lo to hi is kept as
-- typed (out of range goes to the nearest end). It is read when the box loses focus or the value is asked for.
local function Stepper(parent, values, fmt, lo, hi)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(104, 24)
    s.values, s.cur = values, values[1]
    s.text = UI.Text(s, 16, C.text, "CENTER")
    s.text:SetPoint("CENTER", s, "CENTER", 0, 0)
    s.text:SetWidth(36)
    if lo then
        s.text:Hide()
        s.box = UI.EditBox(s, 40, true, 2)
        s.box:SetJustifyH("CENTER")
        s.box:SetPoint("CENTER", s, "CENTER", 0, 0)
        s.box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        s.box:SetScript("OnEditFocusLost", function() s:Commit() end)
        s.box:EnableMouseWheel(true)
        s.box:SetScript("OnMouseWheel", function(_, delta) s:Step(delta > 0 and 1 or -1) end)
    end
    local function Show(v)
        local text = fmt:format(v)
        if s.box then s.box:SetText(text) else s.text:SetText(text) end
    end
    function s:SetValue(v)
        v = math.floor(tonumber(v) or self.cur)
        if lo then
            v = math.max(lo, math.min(hi, v))
        else
            local best, bestDiff = self.values[1], math.huge
            for _, x in ipairs(self.values) do
                if math.abs(x - v) < bestDiff then best, bestDiff = x, math.abs(x - v) end
            end
            v = best
        end
        self.cur = v
        Show(v)
    end
    -- Takes what was typed in the box (empty or junk keeps the last value).
    function s:Commit()
        if self.box then self:SetValue(tonumber(self.box:GetText() or "") or self.cur) end
    end
    function s:Value()
        self:Commit()
        return self.cur
    end
    -- To the next value in the list above (dir 1) or below (dir -1) the current one, wrapping around.
    function s:Step(dir)
        self:Commit()
        local vals, pick = self.values, nil
        if dir > 0 then
            for _, x in ipairs(vals) do if x > self.cur then pick = x break end end
            pick = pick or vals[1]
        else
            for i = #vals, 1, -1 do if vals[i] < self.cur then pick = vals[i] break end end
            pick = pick or vals[#vals]
        end
        self.cur = pick
        Show(pick)
    end
    local minus = UI.Button(s, "-", 22, 22, function() s:Step(-1) end)
    minus:SetPoint("LEFT", s, "LEFT", 0, 0)
    local plus = UI.Button(s, "+", 22, 22, function() s:Step(1) end)
    plus:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta) self:Step(delta > 0 and 1 or -1) end)
    Show(s.cur)
    return s
end

local function BuildClock()
    clock = UI.Dialog(UIParent)
    clock:SetFrameStrata("FULLSCREEN_DIALOG")
    clock:SetSize(266, 104)
    clock.title = UI.Text(clock, 13, C.gold, "CENTER")
    clock.title:SetPoint("TOPLEFT", clock, "TOPLEFT", 14, -14)
    clock.title:SetPoint("TOPRIGHT", clock, "TOPRIGHT", -14, -14)
    clock.title:SetText(L.UI_TIME_TITLE)
    local hours, minutes = {}, {}
    for h = 0, 23 do hours[#hours + 1] = h end
    for mi = 0, 30, 30 do minutes[#minutes + 1] = mi end
    clock.hour = Stepper(clock, hours, "%02d", 0, 23)
    clock.hour:SetPoint("TOPLEFT", clock, "TOPLEFT", 16, -36)
    local colon = UI.Text(clock, 16, C.text, "CENTER")
    colon:SetPoint("LEFT", clock.hour, "RIGHT", 7, 0)
    colon:SetText(":")
    clock.min = Stepper(clock, minutes, "%02d", 0, 59)
    Pick.clock = clock
    clock.min:SetPoint("LEFT", clock.hour, "RIGHT", 22, 0)
    local set = UI.Button(clock, L.UI_SET, 96, 22, function()
        local text = ("%02d:%02d"):format(clock.hour:Value(), clock.min:Value())
        clock:Hide()
        if clock.onPick then clock.onPick(text) end
    end)
    set:SetPoint("BOTTOMRIGHT", clock, "BOTTOM", -4, 14)
    local cancel = UI.Button(clock, L.UI_CANCEL, 96, 22, function() clock:Hide() end)
    cancel:SetPoint("BOTTOMLEFT", clock, "BOTTOM", 4, 14)
    clock:Hide()
end

-- current: "21:00" or nil (then 21:00).
function Pick.Time(anchor, current, onPick)
    if not clock then BuildClock() end
    if clock:IsShown() and clock.anchor == anchor then clock:Hide() return end
    Pick.HideAll()
    local h, m = tostring(current or ""):match("^(%d%d?):(%d%d)$")
    clock.hour:SetValue(tonumber(h) or 21)
    clock.min:SetValue(tonumber(m) or 0)
    clock.onPick, clock.anchor = onPick, anchor
    clock:ClearAllPoints()
    clock:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    clock:Show()
end

function Pick.HideAll()
    if cal then cal:Hide() end
    if clock then clock:Hide() end
end
