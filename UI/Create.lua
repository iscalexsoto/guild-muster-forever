-- Guild Muster Forever: create a group or edit one (name, composition, date, note, minimum level and item level).
local _, NS = ...
local L, UI, Groups = NS.L, NS.UI, NS.Groups
local C = UI.COLORS
local Main = UI.Main

local Create = { tab = "manage" }
Main.Register("create", Create)

local SIZES = {
    { 5, 1, 1, 3 }, { 10, 2, 2, 6 }, { 20, 2, 4, 14 }, { 25, 3, 6, 16 }, { 40, 4, 10, 26 },
}

local function Num(box) return tonumber(box:GetText()) or 0 end

local function Say(text, color)
    Create.msg:SetText(text or "")
    Create.msg:SetTextColor(unpack(color or C.dim))
end

-- Minimum level follows the size (60 for 10 or more, empty for less) until the user types or clears it.
local DEFAULT_MINLVL, DEFAULT_MINLVL_SIZE = 60, 10

local function UpdateTotal()
    local total = Num(Create.t) + Num(Create.h) + Num(Create.d)
    if Create.lvlAuto and Create.minlvl then
        local want = total >= DEFAULT_MINLVL_SIZE and tostring(DEFAULT_MINLVL) or ""
        if Create.minlvl:GetText() ~= want then
            Create.settingLvl = true
            Create.minlvl:SetText(want)
            Create.settingLvl = nil
        end
    end
    local ok = total >= 1 and total <= Groups.MAX_SIZE
    Create.total:SetText(L.UI_TOTAL:format(total))
    Create.total:SetTextColor(unpack(ok and C.text or C.bad))
    for _, b in ipairs(Create.sizes) do
        b:SetActive(Num(Create.t) == b.size[2] and Num(Create.h) == b.size[3] and Num(Create.d) == b.size[4])
    end
end

local function Label(f, text, x, y)
    local fs = UI.Text(f, 12, C.dim)
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

function Create.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    Create.frame = f
    Create.title = UI.Text(f, 16, C.gold)
    Create.title:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)

    local X, LW = 20, 175
    Label(f, L.UI_F_NAME, X, -46)
    Create.name = UI.EditBox(f, 360, false, Groups.MAX_NAME)
    Create.name:SetPoint("TOPLEFT", f, "TOPLEFT", X + LW, -42)

    Label(f, L.UI_F_SIZE, X, -86)
    Create.sizes = {}
    for i, size in ipairs(SIZES) do
        local b = UI.Button(f, L.UI_SIZE_N:format(size[1]), 64, 22, function()
            Create.t:SetText(size[2])
            Create.h:SetText(size[3])
            Create.d:SetText(size[4])
            UpdateTotal()
        end)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", X + LW + (i - 1) * 70, -82)
        b.size = size
        Create.sizes[i] = b
    end

    -- Composition: one framed box per role, each with its icon, name and a stepper (- n +).
    Label(f, L.UI_F_COMP, X, -126)
    local BOX_W, BOX_GAP = 186, 12
    for i, role in ipairs(Groups.ROLES) do
        local cell = UI.Panel(f)
        cell:SetSize(BOX_W, 32)
        cell:SetPoint("TOPLEFT", f, "TOPLEFT", X + LW + (i - 1) * (BOX_W + BOX_GAP), -116)
        local badge = UI.RoleBadge(cell, role, 22)
        badge:SetPoint("LEFT", cell, "LEFT", 6, 0)
        local lab = UI.Text(cell, 12, C[role])
        lab:SetPoint("LEFT", badge, "RIGHT", 6, 0)
        lab:SetText(L.ROLE_PLURAL[role])
        lab:SetWidth(76)
        local box
        local function Step(delta)
            local n = math.max(0, math.min(Groups.MAX_SIZE, Num(box) + delta))
            box:SetText(n)
            UpdateTotal()
        end
        local plus = UI.Button(cell, "+", 22, 22, function() Step(1) end)
        plus:SetPoint("RIGHT", cell, "RIGHT", -5, 0)
        box = UI.EditBox(cell, 26, true, 2)
        box:SetJustifyH("CENTER")
        box:SetPoint("RIGHT", plus, "LEFT", -4, 0)
        box:SetScript("OnTextChanged", UpdateTotal)
        local minus = UI.Button(cell, "-", 22, 22, function() Step(-1) end)
        minus:SetPoint("RIGHT", box, "LEFT", -8, 0)
        box:EnableMouseWheel(true)
        box:SetScript("OnMouseWheel", function(_, delta) Step(delta > 0 and 1 or -1) end)
        Create[role:lower()] = box
    end
    Create.total = UI.Text(f, 12, C.text)
    Create.total:SetPoint("TOPLEFT", f, "TOPLEFT", X, -144)

    Label(f, L.UI_F_WHEN, X, -166)
    Create.when = UI.EditBox(f, 300, false, 40)
    Create.when:SetPoint("TOPLEFT", f, "TOPLEFT", X + LW, -162)
    -- The pickers only write text into the box: "Saturday, Dec 19 21:00".
    local dateBtn = UI.IconButton(f, 24, "Interface\\Icons\\INV_Misc_Note_01", "ui-hud-calendar-1-up", L.UI_PICK_DATE, function(self)
        local _, tm = Create.SplitWhen()
        UI.Pick.Date(self, Create.picked, function(t, text)
            Create.picked = t
            Create.when:SetText(tm and (text .. " " .. tm) or text)
        end)
    end)
    dateBtn:SetPoint("LEFT", Create.when, "RIGHT", 10, 0)
    local timeBtn = UI.IconButton(f, 24, "Interface\\Icons\\INV_Misc_PocketWatch_01", nil, L.UI_PICK_TIME, function(self)
        local day, tm = Create.SplitWhen()
        UI.Pick.Time(self, tm, function(text)
            Create.when:SetText(day ~= "" and (day .. " " .. text) or text)
        end)
    end)
    timeBtn:SetPoint("LEFT", dateBtn, "RIGHT", 6, 0)
    local whenHelp = UI.Text(f, 11, C.dim)
    whenHelp:SetPoint("LEFT", timeBtn, "RIGHT", 10, 0)
    whenHelp:SetText(L.UI_F_WHEN_HELP)

    Label(f, L.UI_F_NOTE, X, -206)
    Create.note = UI.EditBox(f, 560, false, Groups.MAX_NOTE)
    Create.note:SetPoint("TOPLEFT", f, "TOPLEFT", X + LW, -202)

    Label(f, L.UI_F_MINLVL, X, -246)
    Create.minlvl = UI.EditBox(f, 56, true, 3)
    Create.minlvl:SetPoint("TOPLEFT", f, "TOPLEFT", X + LW, -242)
    local lvlHelp = UI.Text(f, 11, C.dim)
    lvlHelp:SetPoint("LEFT", Create.minlvl, "RIGHT", 10, 0)
    lvlHelp:SetText(L.UI_F_MINLVL_HELP)
    -- Once the user types in the box, it no longer follows the group size.
    Create.minlvl:HookScript("OnTextChanged", function(_, userInput)
        if userInput and not Create.settingLvl then Create.lvlAuto = false end
    end)

    Label(f, L.UI_F_MINILVL, X, -286)
    Create.minilvl = UI.EditBox(f, 56, true, 3)
    Create.minilvl:SetPoint("TOPLEFT", f, "TOPLEFT", X + LW, -282)
    local ilvlHelp = UI.Text(f, 11, C.dim)
    ilvlHelp:SetPoint("LEFT", Create.minilvl, "RIGHT", 10, 0)
    ilvlHelp:SetText(L.UI_F_MINILVL_HELP)

    local help = UI.Text(f, 11, C.dim)
    help:SetPoint("TOPLEFT", f, "TOPLEFT", X, -326)
    help:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -326)
    help:SetHeight(20)
    help:SetWordWrap(true)
    help:SetJustifyV("TOP")
    help:SetText(L.UI_CREATE_HELP)

    Create.save = UI.Button(f, L.UI_CREATE_GO, 150, 26, function() Create.Save() end)
    Create.save:SetPoint("TOPLEFT", f, "TOPLEFT", X + LW, -364)
    local cancel = UI.Button(f, L.UI_CANCEL, 120, 26, function()
        if Create.id then Main.Show("board", Create.id) else Main.Show("manage") end
    end)
    cancel:SetPoint("LEFT", Create.save, "RIGHT", 10, 0)
    Create.msg = UI.Text(f, 12, C.dim)
    Create.msg:SetPoint("LEFT", cancel, "RIGHT", 14, 0)
    Create.msg:SetPoint("RIGHT", f, "TOPRIGHT", -10, -395)

    -- A loose "x" at the end of each text box empties it.
    UI.AddClear(Create.name)
    UI.AddClear(Create.when, function() Create.picked = nil end)
    UI.AddClear(Create.note)
    UI.AddClear(Create.minlvl, function() Create.lvlAuto = false end)
    UI.AddClear(Create.minilvl)

    -- Tab moves between boxes.
    local order = { Create.name, Create.t, Create.h, Create.d, Create.when, Create.note, Create.minlvl, Create.minilvl }
    for i, box in ipairs(order) do
        box:SetScript("OnTabPressed", function()
            local nextBox = order[(i % #order) + 1]
            nextBox:SetFocus()
            nextBox:HighlightText()
        end)
    end
    return f
end

-- The box's text split into the day part and a time at its end ("21:00"), if any.
function Create.SplitWhen()
    local s = (Create.when:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local tm = s:match("(%d%d?:%d%d)$")
    local day = tm and s:sub(1, #s - #tm):gsub("%s+$", "") or s
    return day, tm
end

function Create.Open(id)
    Create.id = id
    Create.picked = nil
    UI.Pick.HideAll()
    local g = id and NS.char.managed[id]
    if id and not g then Create.id, g = nil, nil end
    -- A new group's minimum level follows its size; an edited group keeps what it has.
    Create.lvlAuto = not g
    Create.title:SetText(g and L.UI_EDIT_TITLE:format(g.name) or L.UI_CREATE_TITLE)
    Create.save:SetLabel(g and L.UI_SAVE or L.UI_CREATE_GO)
    Create.name:SetText(g and g.name or "")
    Create.t:SetText(g and g.t or 2)
    Create.h:SetText(g and g.h or 2)
    Create.d:SetText(g and g.d or 6)
    Create.when:SetText(g and g.when or "")
    Create.note:SetText(g and g.note or "")
    Create.minlvl:SetText((g and (g.minlvl or 0) > 0) and g.minlvl or "")
    Create.minilvl:SetText((g and (g.minilvl or 0) > 0) and g.minilvl or "")
    Say("")
    UpdateTotal()
end

function Create.Save()
    local name = (Create.name:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return Say(L.UI_ERR_NAME, C.bad) end
    local t, h, d = Num(Create.t), Num(Create.h), Num(Create.d)
    local total = t + h + d
    if total < 1 or total > Groups.MAX_SIZE then return Say(L.UI_ERR_SIZE:format(Groups.MAX_SIZE), C.bad) end
    local note = (Create.note:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local when = (Create.when:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local opts = { name = name, t = t, h = h, d = d, note = note, when = when, minlvl = Num(Create.minlvl),
                   minilvl = Num(Create.minilvl) }
    if Create.id and NS.char.managed[Create.id] then
        Groups.Edit(Create.id, opts)
        Main.Show("board", Create.id)
    else
        local id = Groups.Create(opts)
        NS.Print(L.CREATE_DONE, name)
        Main.Show("board", id)
    end
end
