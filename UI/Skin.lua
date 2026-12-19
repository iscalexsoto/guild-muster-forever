-- Guild Muster Forever: building blocks for the windows (panels, buttons, text, boxes, lists, role icons).
-- They use the game's own templates (the same red buttons, check boxes, input boxes, insets
-- and dialog borders as Blizzard's windows) and fall back to plain frames if a template is
-- missing, so a change in the game can't leave the AddOn without a window.
local _, NS = ...

local UI = {}
NS.UI = UI

local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8X8"

UI.COLORS = {
    bg      = { 0.05, 0.05, 0.07, 0.96 },
    panel   = { 0.10, 0.10, 0.13, 1 },
    row     = { 0.16, 0.14, 0.11, 0.55 },
    rowAlt  = { 0.10, 0.09, 0.08, 0.55 },
    border  = { 0.45, 0.38, 0.24, 1 },
    gold    = { 1.00, 0.82, 0.00, 1 },
    text    = { 0.95, 0.93, 0.88, 1 },
    dim     = { 0.66, 0.64, 0.60, 1 },
    good    = { 0.40, 0.85, 0.40, 1 },
    warn    = { 1.00, 0.65, 0.25, 1 },
    bad     = { 0.95, 0.35, 0.30, 1 },
    button  = { 0.20, 0.17, 0.12, 1 },
    hover   = { 0.42, 0.33, 0.12, 0.60 },
    active  = { 0.55, 0.42, 0.14, 1 },
    off     = { 0.14, 0.14, 0.14, 1 },
    T = { 0.35, 0.60, 1.00, 1 }, H = { 0.35, 0.90, 0.45, 1 }, D = { 0.95, 0.42, 0.35, 1 },
}
local C = UI.COLORS

-- Role art from the game's group finder: the big round icons of the role choice and the
-- small ones of its group list.
UI.ROLE_ICON = { T = "UI-LFG-RoleIcon-Tank", H = "UI-LFG-RoleIcon-Healer", D = "UI-LFG-RoleIcon-DPS" }
UI.ROLE_SMALL = { T = "groupfinder-icon-role-large-tank", H = "groupfinder-icon-role-large-heal",
    D = "groupfinder-icon-role-large-dps" }
UI.LEADER_ICON = "UI-LFG-RoleIcon-Leader"

local atlasKnown = {}
function UI.HasAtlas(name)
    if atlasKnown[name] == nil then
        local ok, info = pcall(function() return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) end)
        atlasKnown[name] = (ok and info) and true or false
    end
    return atlasKnown[name]
end

-- Inline icon for a text: a small role icon (or the coloured letter if the art is missing).
function UI.RoleMarkup(role, size)
    local atlas = UI.ROLE_SMALL[role]
    if atlas and UI.HasAtlas(atlas) then
        return ("|A:%s:%d:%d|a"):format(atlas, size or 14, size or 14)
    end
    return UI.Hex(C[role] or C.dim) .. (NS.L.ROLE_LETTER[role] or role) .. "|r"
end

function UI.LeaderMarkup(size)
    if UI.HasAtlas(UI.LEADER_ICON) then return ("|A:%s:%d:%d|a"):format(UI.LEADER_ICON, size or 12, size or 12) end
    return ""
end

-- CreateFrame with a game template; without it if the template is not there.
local function Make(kind, parent, template, name)
    if template then
        local ok, f = pcall(CreateFrame, kind, name, parent, template)
        if ok and f then return f, true end
    end
    return CreateFrame(kind, name, parent), false
end
UI.Make = Make

-- Every click goes to the step log, with the view the window shows.
function UI.TraceClick(label, extra)
    local view = UI.Main and UI.Main.current or "-"
    NS.Trace("click [%s] %s view=%s", tostring(label), extra or "", tostring(view))
end

function UI.Fill(frame, color, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(WHITE)
    t:SetVertexColor(unpack(color))
    t:SetAllPoints(frame)
    return t
end

-- 1-pixel border around a frame.
function UI.Border(frame, color)
    color = color or C.border
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetTexture(WHITE)
        t:SetVertexColor(unpack(color))
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT", frame, side .. "LEFT", 0, 0)
            t:SetPoint(side .. "RIGHT", frame, side .. "RIGHT", 0, 0)
            t:SetHeight(1)
        else
            t:SetPoint("TOP" .. side, frame, "TOP" .. side, 0, 0)
            t:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. side, 0, 0)
            t:SetWidth(1)
        end
        edges[#edges + 1] = t
    end
    return edges
end

-- A panel. With no colour (or the panel colour) it is the game's sunken inset, as in the
-- group finder; with a colour it is a flat tinted box (banners, chips).
function UI.Panel(parent, color)
    if color == nil or color == C.panel then
        local f, blizz = Make("Frame", parent, "InsetFrameTemplate")
        if blizz then return f end
        f.bg = UI.Fill(f, C.panel)
        UI.Border(f)
        return f
    end
    local f = CreateFrame("Frame", nil, parent)
    f.bg = UI.Fill(f, color)
    UI.Border(f)
    return f
end

-- A small box over the window with the game's dialog border (pickers, questions). The border
-- template is the box itself, so its background stays under the box's own text.
function UI.Dialog(parent)
    local f, blizz = Make("Frame", parent, "DialogBorderDarkTemplate")
    f:EnableMouse(true)
    if not blizz then
        f.bg = UI.Fill(f, C.bg)
        UI.Border(f)
    end
    return f
end

function UI.Text(parent, size, color, justify, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(FONT, size or 12, "")
    fs:SetTextColor(unpack(color or C.text))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("MIDDLE")
    fs:SetWordWrap(false)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
    return fs
end

local function ShowTip(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(self.tip, 1, 1, 1, true)
    GameTooltip:Show()
end
local function HideTip(self)
    if self.tip then GameTooltip:Hide() end
end

-- Button with text: the game's red panel button. onClick(self, mouseButton).
-- SetOn(false) greys it out; SetActive(true) keeps it lit (a choice that is selected).
function UI.Button(parent, text, width, height, onClick)
    local b, blizz = Make("Button", parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, height or 22)
    b.blizz = blizz
    if blizz then
        b:SetText(text or "")
        b.label = b.Text or b:GetFontString()
    else
        b.bg = UI.Fill(b, C.button)
        UI.Border(b)
        b.label = UI.Text(b, 12, C.gold, "CENTER")
        b.label:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.label:SetPoint("RIGHT", b, "RIGHT", -4, 0)
        b.label:SetText(text or "")
        b:SetScript("OnEnter", function(self)
            if self.enabled ~= false then self.bg:SetVertexColor(unpack(C.hover)) end
        end)
        b:SetScript("OnLeave", function(self)
            self.bg:SetVertexColor(unpack(self.enabled == false and C.off or (self.active and C.active or C.button)))
        end)
    end
    b:RegisterForClicks("LeftButtonUp")
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    b:HookScript("OnEnter", ShowTip)
    b:HookScript("OnLeave", HideTip)
    -- PreClick stays when a view replaces OnClick later.
    b:SetScript("PreClick", function(self)
        UI.TraceClick(self.label:GetText(), self.enabled == false and "(off)" or "")
    end)
    b:SetScript("OnClick", function(self, mouse)
        if self.enabled == false then return end
        if onClick then onClick(self, mouse) end
    end)
    function b:SetLabel(t)
        if self.blizz then self:SetText(t) else self.label:SetText(t) end
    end
    function b:SetOn(on)
        self.enabled = on and true or false
        if self.blizz then
            if on then self:Enable() else self:Disable() end
        else
            self.bg:SetVertexColor(unpack(on and (self.active and C.active or C.button) or C.off))
            self.label:SetTextColor(unpack(on and C.gold or C.dim))
        end
    end
    function b:SetActive(on)
        self.active = on and true or false
        if self.blizz then
            if self.active then self:LockHighlight() else self:UnlockHighlight() end
        else
            self.bg:SetVertexColor(unpack(self.active and C.active or C.button))
            self.label:SetTextColor(unpack(self.active and { 1, 1, 1, 1 } or C.gold))
        end
    end
    return b
end

-- The game's check box with a label to its right.
function UI.Check(parent, text, onChange)
    local b, blizz = Make("CheckButton", parent, "UICheckButtonTemplate")
    b:SetSize(24, 24)
    if blizz and (b.Text or b.text) then
        b.label = b.Text or b.text
        b.label:SetFont(FONT, 12, "")
        b.label:SetTextColor(unpack(C.text))
    else
        b:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        b:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
        b:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
        b:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
        b.label = UI.Text(b, 12, C.text)
        b.label:SetPoint("LEFT", b, "RIGHT", 2, 0)
    end
    b.label:SetText(text or "")
    b:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        UI.TraceClick(self.label:GetText(), on and "-> on" or "-> off")
        if onChange then onChange(on) end
    end)
    b:SetChecked(false)
    return b
end

-- The game's input box.
function UI.EditBox(parent, width, numeric, maxLetters)
    local e, blizz = Make("EditBox", parent, "InputBoxTemplate")
    e:SetSize(width or 160, 20)
    e:SetAutoFocus(false)
    e.blizzInsets = blizz
    if blizz then
        e:SetTextInsets(0, 4, 0, 0)
    else
        e:SetFont(FONT, 12, "")
        e:SetTextColor(unpack(C.text))
        e:SetTextInsets(6, 6, 0, 0)
        e.bg = UI.Fill(e, C.row)
        UI.Border(e)
    end
    e:SetMaxLetters(maxLetters or 40)
    if numeric then e:SetNumeric(true) end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return e
end

-- A loose "x" at the end of an input box (a text button, not a red one) that empties it.
-- It shows only while the box has text. onClear() runs after the box is emptied.
function UI.AddClear(e, onClear)
    local x = CreateFrame("Button", nil, e)
    x:SetSize(16, 18)
    x:SetPoint("RIGHT", e, "RIGHT", -2, 0)
    x.label = UI.Text(x, 14, C.dim, "CENTER")
    x.label:SetAllPoints(x)
    x.label:SetText("x")
    x.tip = NS.L.UI_CLEAR
    x:RegisterForClicks("LeftButtonUp")
    x:SetScript("OnEnter", function(self)
        self.label:SetTextColor(1, 1, 1, 1)
        ShowTip(self)
    end)
    x:SetScript("OnLeave", function(self)
        self.label:SetTextColor(unpack(C.dim))
        HideTip(self)
    end)
    x:SetScript("PreClick", function() UI.TraceClick("x", "clear field") end)
    x:SetScript("OnClick", function()
        e:SetText("")
        e:ClearFocus()
        if onClear then onClear() end
    end)
    e:SetTextInsets(e.blizzInsets and 0 or 6, 20, 0, 0)
    e:HookScript("OnTextChanged", function(self)
        x:SetShown((self:GetText() or "") ~= "")
    end)
    x:SetShown((e:GetText() or "") ~= "")
    e.clear = x
    return x
end

-- A small square button with an icon (or an atlas), and a tooltip.
function UI.IconButton(parent, size, icon, atlas, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    if atlas and UI.HasAtlas(atlas) then
        b.icon:SetAtlas(atlas)
    else
        b.icon:SetTexture(icon)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.tip = tip
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", ShowTip)
    b:SetScript("OnLeave", HideTip)
    b:SetScript("PreClick", function(self) UI.TraceClick(self.tip or "icon") end)
    b:SetScript("OnClick", function(self, mouse) if onClick then onClick(self, mouse) end end)
    return b
end

function UI.ClassColor(classFile)
    local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if c then return { c.r, c.g, c.b, 1 } end
    return C.text
end

function UI.Hex(color)
    return ("|cff%02x%02x%02x"):format(color[1] * 255, color[2] * 255, color[3] * 255)
end

-- A list of rows that scrolls with the mouse wheel: a fixed set of row frames and an offset.
-- make(parent, i) builds row i; fill(row, item) shows an item on it.
function UI.List(parent, rowHeight, gap, make, fill)
    local list = CreateFrame("Frame", nil, parent)
    list.rows, list.items, list.offset = {}, {}, 0
    list:EnableMouseWheel(true)
    list.empty = UI.Text(list, 13, C.dim, "CENTER")
    list.empty:SetPoint("TOPLEFT", list, "TOPLEFT", 10, -30)
    list.empty:SetPoint("TOPRIGHT", list, "TOPRIGHT", -10, -30)
    list.empty:SetWordWrap(true)
    list.more = UI.Text(list, 11, C.dim, "RIGHT")
    list.more:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -4, -14)
    local function Visible()
        return math.max(1, math.floor((list:GetHeight() + gap) / (rowHeight + gap)))
    end
    function list:Refresh()
        local n = Visible()
        for i = #self.rows + 1, n do
            local row = make(self, i)
            row:SetHeight(rowHeight)
            row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(i - 1) * (rowHeight + gap))
            row:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -(i - 1) * (rowHeight + gap))
            self.rows[i] = row
        end
        local maxOffset = math.max(0, #self.items - n)
        self.offset = math.max(0, math.min(self.offset, maxOffset))
        for i, row in ipairs(self.rows) do
            local item = i <= n and self.items[i + self.offset]
            if item then
                row.item = item
                fill(row, item, i + self.offset)
                row:Show()
            else
                row.item = nil
                row:Hide()
            end
        end
        self.empty:SetShown(#self.items == 0)
        if maxOffset > 0 then
            self.more:SetText(("%d-%d / %d"):format(self.offset + 1, math.min(#self.items, self.offset + n), #self.items))
        else
            self.more:SetText("")
        end
    end
    function list:SetItems(items, emptyText)
        self.items = items or {}
        self.empty:SetText(emptyText or "")
        self:Refresh()
    end
    list:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta
        self:Refresh()
    end)
    return list
end

-- A tiny menu of text lines next to the mouse. items: { { text, fn, disabled } ... }
local menu
function UI.Menu(owner, items)
    if not menu then
        local blizz
        menu, blizz = Make("Frame", UIParent, "TooltipBackdropTemplate", "GuildMusterMenu")
        menu:SetFrameStrata("TOOLTIP")
        if not blizz then
            menu.bg = UI.Fill(menu, C.panel)
            UI.Border(menu)
        end
        menu.lines = {}
        menu:EnableMouse(true)
        menu:SetScript("OnUpdate", function(self, elapsed)
            -- closes by itself once the mouse has been away for a moment
            if self:IsMouseOver() or (self.owner and self.owner:IsMouseOver()) then
                self.away = 0
            else
                self.away = (self.away or 0) + elapsed
                if self.away > 1.5 then self:Hide() end
            end
        end)
    end
    for _, line in ipairs(menu.lines) do line:Hide() end
    local width, pad = 150, 5
    for i, it in ipairs(items) do
        local line = menu.lines[i]
        if not line then
            line = CreateFrame("Button", nil, menu)
            line:SetHeight(20)
            line.hl = UI.Fill(line, C.hover, "BACKGROUND")
            line.hl:Hide()
            line.text = UI.Text(line, 12, C.text)
            line.text:SetPoint("LEFT", line, "LEFT", 8, 0)
            line.text:SetPoint("RIGHT", line, "RIGHT", -8, 0)
            line:SetScript("OnEnter", function(self) if not self.disabled then self.hl:Show() end end)
            line:SetScript("OnLeave", function(self) self.hl:Hide() end)
            line:SetScript("OnClick", function(self)
                UI.TraceClick("menu: " .. tostring(self.text:GetText()), self.disabled and "(off)" or "")
                if self.disabled then return end
                menu:Hide()
                if self.fn then self.fn() end
            end)
            menu.lines[i] = line
        end
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", menu, "TOPLEFT", pad, -pad - (i - 1) * 20)
        line:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -pad, -pad - (i - 1) * 20)
        line.text:SetText(it[1])
        line.text:SetTextColor(unpack(it[3] and C.dim or (it.color or C.text)))
        line.fn, line.disabled = it[2], it[3]
        line:Show()
    end
    menu:SetSize(width, #items * 20 + 2 * pad)
    menu.owner = owner
    menu.away = 0
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", owner, "TOPRIGHT", 2, 0)
    menu:Show()
    return menu
end

function UI.HideMenu()
    if menu then menu:Hide() end
end

-- Yes/No question over the main window.
local confirm
function UI.Confirm(parent, text, yesText, onYes)
    if not confirm then
        confirm = UI.Dialog(parent)
        confirm:SetFrameStrata("DIALOG")
        confirm:SetSize(360, 124)
        confirm.text = UI.Text(confirm, 13, C.text, "CENTER")
        confirm.text:SetPoint("TOPLEFT", confirm, "TOPLEFT", 18, -18)
        confirm.text:SetPoint("TOPRIGHT", confirm, "TOPRIGHT", -18, -18)
        confirm.text:SetHeight(56)
        confirm.text:SetWordWrap(true)
        confirm.yes = UI.Button(confirm, "", 140, 24)
        confirm.yes:SetPoint("BOTTOMRIGHT", confirm, "BOTTOM", -6, 16)
        confirm.no = UI.Button(confirm, NS.L.UI_CANCEL, 140, 24, function() confirm:Hide() end)
        confirm.no:SetPoint("BOTTOMLEFT", confirm, "BOTTOM", 6, 16)
    end
    confirm:SetParent(parent)
    confirm:SetFrameStrata("DIALOG")
    confirm:ClearAllPoints()
    confirm:SetPoint("CENTER", parent, "CENTER", 0, 20)
    confirm.text:SetText(text)
    confirm.yes:SetLabel(yesText)
    confirm.yes:SetScript("OnClick", function()
        confirm:Hide()
        onYes()
    end)
    confirm:Show()
    return confirm
end

-- Role badge: the small round role icon of the group finder (a coloured square with the
-- role letter if the game has no such art).
function UI.RoleBadge(parent, role, size)
    size = size or 14
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints(f)
    f.text = UI.Text(f, math.max(8, size - 4), { 0, 0, 0, 1 }, "CENTER")
    f.text:SetAllPoints(f)
    function f:SetRole(r)
        local atlas = UI.ROLE_SMALL[r]
        if atlas and UI.HasAtlas(atlas) then
            self.icon:SetAtlas(atlas)
            self.icon:SetVertexColor(1, 1, 1, 1)
            self.text:SetText("")
        else
            self.icon:SetTexture(WHITE)
            self.icon:SetVertexColor(unpack(C[r] or C.dim))
            self.text:SetText(NS.L.ROLE_LETTER[r] or r)
        end
    end
    f:SetRole(role)
    return f
end

-- A role choice as in the game's group finder: the big round role icon with a check box on
-- its corner and the role's name beside it. Grey while not chosen. Same calls as a button:
-- SetActive(on) marks it, label holds the name, the click goes to onClick(self).
function UI.RoleToggle(parent, role, size, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or (size + 70), size)
    b.role = role
    local atlas = UI.ROLE_ICON[role]
    if atlas and UI.HasAtlas(atlas) then
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAtlas(atlas)
    else
        b.icon = UI.RoleBadge(b, role, size)
    end
    b.icon:SetSize(size, size)
    b.icon:SetPoint("LEFT", b, "LEFT", 0, 0)
    local box = math.max(14, math.floor(size * 0.6 + 0.5))
    local check = CreateFrame("CheckButton", nil, b)
    check:SetSize(box, box)
    check:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -math.floor(box / 4), -math.floor(box / 4))
    check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetScript("OnClick", function() b:Click() end)
    b.check = check
    b.label = UI.Text(b, 12, C.dim)
    b.label:SetPoint("LEFT", b, "LEFT", size + 6, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.label:SetText(NS.L.ROLE[role] or role)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", function(self)
        self.label:SetTextColor(unpack(self.active and C.gold or C.text))
        if self.tip then ShowTip(self) end
    end)
    b:SetScript("OnLeave", function(self)
        self.label:SetTextColor(unpack(self.active and C.gold or C.dim))
        HideTip(self)
    end)
    b:SetScript("PreClick", function(self)
        UI.TraceClick(self.label:GetText(), self.active and "-> off" or "-> on")
    end)
    b:SetScript("OnClick", function(self, mouse)
        if self.enabled == false then
            self.check:SetChecked(self.active)
            return
        end
        if onClick then onClick(self, mouse) end
        self.check:SetChecked(self.active)
    end)
    function b:SetActive(on)
        self.active = on and true or false
        self.check:SetChecked(self.active)
        if self.icon.SetDesaturated then self.icon:SetDesaturated(not self.active) end
        self.icon:SetAlpha(self.active and 1 or 0.6)
        self.label:SetTextColor(unpack(self.active and C.gold or C.dim))
    end
    function b:SetOn(on) self.enabled = on and true or false end
    b:SetActive(false)
    return b
end
