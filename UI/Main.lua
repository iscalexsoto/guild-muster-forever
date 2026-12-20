-- Guild Muster Forever: the main window. Three tabs (open groups, my groups, groups I manage) and the
-- detail views that open inside it (create/edit, group board, member sheet, member's view).
local _, NS = ...
local L, UI, Groups, Comm = NS.L, NS.UI, NS.Groups, NS.Comm
local C = UI.COLORS

-- The content area keeps the size it had (800 x 438) inside the game's frame.
local W, H = 826, 540
local ICON = "Interface\\AddOns\\GuildMusterForever\\Media\\Icon"
local TABS = {
    { "open", "TAB_OPEN", "Interface\\ICONS\\INV_SideTab_GroupBrowsing_c60" },
    { "mine", "TAB_MINE", "Interface\\ICONS\\INV_SideTab_GroupFinder_c60" },
    { "manage", "TAB_MANAGE", "Interface\\ICONS\\INV_SideTab_WhoList_c60" },
}
local Main = {}
UI.Main = Main
Main.views = {}

local frame
local picker -- role picker shown when asking to join

-- ---------------------------------------------------------------------------------------
-- Frame: the game's window with portrait, title bar, close button and inset (as the group
-- finder), with the view tabs on its right side.

local function SavePosition()
    local p, _, rp, x, y = frame:GetPoint(1)
    NS.db.pos = { p, rp, x, y }
end

local function Close()
    NS.Trace("window closed")
    frame:Hide()
end
Main.Close = Close

-- One side tab: the game's tab with an icon, its name as tooltip, and a count on it.
local function MakeTab(def, prev)
    local view, label, icon = def[1], L[def[2]], def[3]
    local tab, blizz = UI.Make("Frame", frame, "LargeSideTabButtonTemplate")
    local function Pick()
        UI.TraceClick(label)
        Main.Show(view)
    end
    if blizz and tab.Icon and tab.SetCustomOnMouseUpHandler then
        tab.Icon:SetTexture(icon)
        -- Fill the tab's inside like the group finder does (its fillToInterior): the icon is
        -- drawn at the tab's interior size and the tab's mask rounds it to the frame.
        if tab.SetFillToInterior then
            tab:SetFillToInterior(true, 50)
        else
            tab.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
            tab.Icon:SetSize(50, 50)
        end
        tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
            if button == "LeftButton" and upInside ~= false then Pick() end
        end)
    else
        tab:SetSize(44, 46)
        tab.bg = UI.Fill(tab, C.panel)
        UI.Border(tab)
        tab.Icon = tab:CreateTexture(nil, "ARTWORK")
        tab.Icon:SetTexture(icon)
        tab.Icon:SetSize(30, 30)
        tab.Icon:SetPoint("CENTER", tab, "CENTER", -2, 0)
        tab.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tab.sel = UI.Fill(tab, { 1, 0.82, 0, 0.25 }, "ARTWORK")
        tab:EnableMouse(true)
        tab:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then Pick() end end)
        tab:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT", -4, -4)
            GameTooltip:SetText(self.tooltipText)
            GameTooltip:Show()
        end)
        tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
        function tab:SetChecked(on) self.sel:SetShown(on) end
    end
    tab.tooltipText = label
    tab.view = view
    tab.badge = UI.Text(tab, 14, C.warn, "RIGHT")
    tab.badge:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
    tab.badge:SetPoint("TOPRIGHT", tab.Icon, "TOPRIGHT", 1, 1)
    if prev then
        tab:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -2)
    else
        tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -60)
    end
    return tab
end

local function Build()
    local blizz
    frame, blizz = UI.Make("Frame", UIParent, "ButtonFrameTemplate", "GuildMusterMainFrame")
    Main.blizz = blizz
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetSize(W, H)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:Hide()
    _G.GuildMusterMainFrame = frame
    if UISpecialFrames then table.insert(UISpecialFrames, "GuildMusterMainFrame") end

    local pos = NS.db.pos
    if pos then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end

    local inset
    if blizz then
        if frame.SetTitle then frame:SetTitle("Guild Muster Forever")
        elseif frame.TitleContainer then frame.TitleContainer.TitleText:SetText("Guild Muster Forever") end
        if frame.SetPortraitToAsset then frame:SetPortraitToAsset(ICON) end
        -- the close button asks first; returning false keeps it from calling HideUIPanel
        frame.onCloseCallback = function() Close() return false end
        inset = frame.Inset
    end
    if not inset then
        -- no game template: a plain frame with the same parts
        frame.bg = UI.Fill(frame, C.bg)
        UI.Border(frame)
        local title = UI.Text(frame, 13, C.gold, "CENTER")
        title:SetPoint("TOP", frame, "TOP", 0, -6)
        title:SetText("Guild Muster Forever")
        local portrait = frame:CreateTexture(nil, "ARTWORK")
        portrait:SetTexture(ICON)
        portrait:SetSize(48, 48)
        portrait:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
        local close = UI.Button(frame, "X", 24, 22, Close)
        close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
        inset = UI.Panel(frame)
        inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -60)
        inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 26)
    end
    Main.inset = inset

    -- Under the title: what Guild Muster Forever is, and its version in small print.
    local sub = UI.Text(frame, 14, C.text)
    sub:SetPoint("TOPLEFT", frame, "TOPLEFT", 66, -33)
    sub:SetText(L.UI_SUBTITLE)
    local ver = UI.Text(frame, 10, C.dim)
    ver:SetPoint("BOTTOMLEFT", sub, "BOTTOMRIGHT", 8, 1)
    ver:SetText("v" .. tostring(NS.VERSION))
    Main.subtitle, Main.version = sub, ver

    -- Dragging the top of the window moves it.
    local drag = CreateFrame("Frame", nil, frame)
    drag:SetPoint("TOPLEFT", frame, "TOPLEFT", 60, 0)
    drag:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -28, 0)
    drag:SetHeight(56)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() frame:StartMoving() end)
    drag:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        SavePosition()
    end)

    -- Side tabs
    Main.tabs = {}
    local prev
    for _, def in ipairs(TABS) do
        prev = MakeTab(def, prev)
        Main.tabs[def[1]] = prev
    end

    -- Content area, inside the inset
    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -8)
    content:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 8)
    Main.content = content

    -- Footer: the player's own switches
    local auto = UI.Check(frame, L.UI_AUTO, function(v)
        NS.char.auto = v
        if v then Groups.UpdateAll(false) end
    end)
    auto:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 1)
    auto.tip = L.UI_AUTO_TIP
    auto:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(self.tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    auto:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Main.auto = auto
    local mm = UI.Check(frame, L.UI_MINIMAP, function(v)
        NS.db.minimap.hide = not v
        if UI.Minimap then UI.Minimap.Update() end
    end)
    mm:SetPoint("LEFT", auto.label, "RIGHT", 20, 0)
    Main.mm = mm
    local status = UI.Text(frame, 11, C.dim, "RIGHT")
    status:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 8)
    Main.status = status

    frame:SetScript("OnShow", function() Main.Refresh() end)
    frame:SetScript("OnHide", function()
        UI.HideMenu()
        UI.Pick.HideAll()
    end)
end

-- ---------------------------------------------------------------------------------------
-- Views

function Main.Register(name, view) Main.views[name] = view end

function Main.Show(name, arg)
    if not frame then Build() end
    NS.Trace("view %s %s", tostring(name), type(arg) == "table" and (tostring(arg.id) .. " " .. tostring(arg.name)) or tostring(arg or ""))
    UI.HideMenu()
    UI.Pick.HideAll()
    if picker then picker:Hide() end
    for vname, v in pairs(Main.views) do
        if v.frame and vname ~= name then v.frame:Hide() end
    end
    local v = Main.views[name]
    if not v.frame then v.frame = v.Build(Main.content) end
    v.frame:SetAllPoints(Main.content)
    Main.current, Main.arg = name, arg
    if v.Open then v.Open(arg) end
    v.frame:Show()
    local tab = v.tab or name
    for tname, b in pairs(Main.tabs) do b:SetChecked(tname == tab) end
    if not frame:IsShown() then frame:Show() end
    Main.Refresh()
end

function Main.Refresh()
    if not frame or not frame:IsShown() then return end
    -- tab badges
    local pending = Groups.PendingRequests()
    Main.tabs.manage.badge:SetText(pending > 0 and tostring(pending) or "")
    Main.tabs.manage.tooltipText = pending > 0 and (L.TAB_MANAGE .. "  |cffff9933(" .. L.UI_REQUESTS_N:format(pending) .. ")|r") or L.TAB_MANAGE
    local notes = #Groups.UpdateRequests()
    Main.tabs.mine.badge:SetText(notes > 0 and "!" or "")
    Main.tabs.mine.tooltipText = notes > 0 and (L.TAB_MINE .. "  |cffff9933(" .. L.UI_NEEDS_UPDATE .. ")|r") or L.TAB_MINE
    Main.auto:SetChecked(NS.char.auto)
    Main.mm:SetChecked(not NS.db.minimap.hide)
    local waiting = Comm.OutboxCount() + Comm.QueueSize()
    if Comm.InLockdown() then
        Main.status:SetText(L.UI_LOCKDOWN)
    elseif waiting > 0 then
        Main.status:SetText(L.UI_WAITING:format(waiting))
    else
        Main.status:SetText("")
    end
    local v = Main.views[Main.current]
    if v and v.Refresh and v.frame and v.frame:IsShown() then v.Refresh() end
end

function Main.Toggle()
    if frame and frame:IsShown() then return Close() end
    -- Opening goes where there is something to see.
    local view = Main.current or "open"
    if not Main.current then
        if Groups.PendingRequests() > 0 then view = "manage"
        elseif #Groups.UpdateRequests() > 0 then view = "mine" end
    end
    if Main.views[view].needsArg and not Main.arg then view = "open" end
    Main.Show(view, Main.arg)
end

function Main.IsShown() return frame and frame:IsShown() end
function Main.Frame() return frame end

Groups.OnChange(Main.Refresh)

-- ---------------------------------------------------------------------------------------
-- Shared bits of a group row

function Main.SlotsText(e)
    local function part(role, filled, wanted)
        return ("%s %s%s|r %d/%d"):format(UI.RoleMarkup(role, 15), UI.Hex(C[role]), L.ROLE_PLURAL[role], filled or 0, wanted or 0)
    end
    return part("T", e.ft, e.t) .. "   " .. part("H", e.fh, e.h) .. "   " .. part("D", e.fd, e.d)
end

local function MakeGroupRow(list, i)
    local row = CreateFrame("Button", nil, list)
    row.bg = UI.Fill(row, (i % 2 == 0) and C.rowAlt or C.row)
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row.hl:SetBlendMode("ADD")
    row.hl:SetAllPoints(row)
    row.hl:SetAlpha(0.25)
    row.name = UI.Text(row, 14, C.text)
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -7)
    row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -250, -7)
    row.line2 = UI.Text(row, 11, C.dim)
    row.line2:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.line2:SetPoint("TOPRIGHT", row.name, "BOTTOMRIGHT", 0, -4)
    row.line3 = UI.Text(row, 11, C.text)
    row.line3:SetPoint("TOPLEFT", row.line2, "BOTTOMLEFT", 0, -4)
    row.line3:SetPoint("TOPRIGHT", row.line2, "BOTTOMRIGHT", 0, -4)
    row.state = UI.Text(row, 12, C.dim, "RIGHT")
    row.state:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -8)
    row.state:SetWidth(230)
    row.buttons = {}
    for b = 1, 3 do
        local btn = UI.Button(row, "", 74, 22)
        btn:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10 - (b - 1) * 80, 8)
        row.buttons[b] = btn
    end
    row:SetScript("OnEnter", function(self)
        local e = self.item
        if not e or ((e.note or "") == "" and (e.when or "") == "") then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(e.name, 1, 0.82, 0.3)
        if (e.when or "") ~= "" then GameTooltip:AddLine(L.UI_WHEN .. ": " .. e.when, 1, 1, 1, true) end
        if (e.note or "") ~= "" then GameTooltip:AddLine(e.note, 0.9, 0.9, 0.9, true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end
Main.MakeGroupRow = MakeGroupRow

-- buttons: { { text, fn, enabled, tip } ... } from the right
function Main.SetRowButtons(row, buttons)
    for b, btn in ipairs(row.buttons) do
        local def = buttons[b]
        if def then
            btn:SetLabel(def[1])
            btn:SetScript("OnClick", function(self) if self.enabled ~= false then def[2](self) end end)
            btn:SetOn(def[3] ~= false)
            btn.tip = def[4]
            btn:Show()
        else
            btn:Hide()
        end
    end
end

function Main.GroupLine2(e)
    local parts = { L.UI_LEADER:format(e.leader or "?") }
    if (e.when or "") ~= "" then parts[#parts + 1] = e.when end
    if (e.minlvl or 0) > 0 then parts[#parts + 1] = L.UI_MINLVL:format(e.minlvl) end
    if (e.minilvl or 0) > 0 then parts[#parts + 1] = L.UI_MINILVL:format(e.minilvl) end
    parts[#parts + 1] = L.UI_MEMBERS:format(e.count or 0)
    return table.concat(parts, "   ·   ")
end

-- ---------------------------------------------------------------------------------------
-- Tab: open groups

local Open = {}
Main.Register("open", Open)


local function ShowPicker(row, e)
    if not picker then
        picker = UI.Dialog(Main.content)
        picker:SetFrameStrata("DIALOG")
        picker:SetSize(304, 156)
        picker.title = UI.Text(picker, 13, C.gold)
        picker.title:SetPoint("TOPLEFT", picker, "TOPLEFT", 16, -16)
        picker.title:SetPoint("TOPRIGHT", picker, "TOPRIGHT", -16, -16)
        picker.help = UI.Text(picker, 11, C.dim)
        picker.help:SetPoint("TOPLEFT", picker.title, "BOTTOMLEFT", 0, -4)
        picker.help:SetPoint("TOPRIGHT", picker.title, "BOTTOMRIGHT", 0, -4)
        picker.help:SetHeight(28)
        picker.help:SetWordWrap(true)
        picker.help:SetText(L.UI_PICK_HELP)
        picker.roles = {}
        for i, r in ipairs(Groups.ROLES) do
            local b = UI.RoleToggle(picker, r, 32, 86, function(self)
                self.picked = not self.picked
                self:SetActive(self.picked)
                picker.send:SetOn(picker.Roles() ~= "")
            end)
            b:SetPoint("TOPLEFT", picker, "TOPLEFT", 18 + (i - 1) * 92, -68)
            picker.roles[i] = b
        end
        function picker.Roles()
            local s = ""
            for _, b in ipairs(picker.roles) do if b.picked then s = s .. b.role end end
            return Groups.NormRoles(s)
        end
        picker.send = UI.Button(picker, L.UI_SEND_REQUEST, 132, 22)
        picker.send:SetPoint("BOTTOMRIGHT", picker, "BOTTOM", -4, 16)
        local cancel = UI.Button(picker, L.UI_CANCEL, 132, 22, function() picker:Hide() end)
        cancel:SetPoint("BOTTOMLEFT", picker, "BOTTOM", 4, 16)
    end
    picker.title:SetText(L.UI_PICK_TITLE:format(e.name))
    for _, b in ipairs(picker.roles) do
        b.picked = false
        b:SetActive(false)
    end
    picker.send:SetOn(false)
    picker.send:SetScript("OnClick", function(self)
        if self.enabled == false then return end
        local waits = Groups.Request(e, picker.Roles())
        picker:Hide()
        if waits then NS.Print(L.JOIN_SENT_OFFLINE, e.name, e.leader) end
        Main.Refresh()
    end)
    picker:ClearAllPoints()
    if row.buttons then
        picker:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", -10, 4)
    else
        picker:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, -4)
    end
    picker:Show()
end
Main.ShowPicker = ShowPicker

function Open.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    local head = UI.Text(f, 12, C.dim)
    head:SetPoint("TOPLEFT", f, "TOPLEFT", 2, 0)
    head:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, 0)
    head:SetText(L.UI_OPEN_HELP)
    Open.list = UI.List(f, 66, 4, MakeGroupRow, function(row, e)
        row.name:SetText(e.name)
        row.line2:SetText(Main.GroupLine2(e))
        row.line3:SetText(Main.SlotsText(e))
        local can, why = Groups.CanJoin(e)
        local state, buttons = "", {}
        if e.managed and Groups.AmLeader(e.managed) then
            state = L.ST_LEADER
        elseif e.managed then
            state = L.ST_ADMIN
        end
        if e.joined then
            state = e.joined.status == "member" and L.ST_MEMBER or L.ST_PENDING
        end
        if can then
            buttons = { { L.UI_REQUEST, function() ShowPicker(row, e) end } }
        elseif why == "level" then
            state = L.UI_MINLVL:format(e.minlvl)
            buttons = { { L.UI_REQUEST, function() end, false, L.UI_LEVEL_TIP } }
        elseif why == "ilvl" then
            state = L.UI_MINILVL:format(e.minilvl)
            buttons = { { L.UI_REQUEST, function() end, false, L.UI_ILVL_TIP:format(NS.Profile.ItemLevel() or 0) } }
        end
        if e.managed then
            buttons[#buttons + 1] = { L.UI_OPEN_BOARD, function() Main.Show("board", e.id) end }
        end
        row.state:SetText(state)
        Main.SetRowButtons(row, buttons)
    end)
    Open.list:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -22)
    Open.list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 16)
    return f
end

function Open.Refresh()
    local items = {}
    for _, e in ipairs(Groups.List()) do
        if e.status == "o" then items[#items + 1] = e end
    end
    local emptyText = (IsInGuild and IsInGuild()) and L.UI_OPEN_EMPTY or L.STATUS_NOGUILD
    Open.list:SetItems(items, emptyText)
end

function Open.Open()
    if picker then picker:Hide() end
end

-- ---------------------------------------------------------------------------------------
-- Tab: my groups

local Mine = {}
Main.Register("mine", Mine)

function Mine.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    Mine.banner = UI.Panel(f, { 0.25, 0.17, 0.05, 1 })
    Mine.banner:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    Mine.banner:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    Mine.banner:SetHeight(34)
    Mine.banner.text = UI.Text(Mine.banner, 12, C.warn)
    Mine.banner.text:SetPoint("LEFT", Mine.banner, "LEFT", 10, 0)
    Mine.banner.text:SetPoint("RIGHT", Mine.banner, "RIGHT", -190, 0)
    local upd = UI.Button(Mine.banner, L.UI_UPDATE_NOW, 170, 22, function()
        Groups.UpdateAll(true)
        NS.Print(L.UPDATE_DONE, Groups.Count(NS.char.joined))
    end)
    upd:SetPoint("RIGHT", Mine.banner, "RIGHT", -8, 0)

    Mine.list = UI.List(f, 66, 4, MakeGroupRow, function(row, e)
        local j = e.joined
        row.name:SetText(e.name or "?")
        row.line2:SetText(Main.GroupLine2(e))
        if j.status == "member" then
            local sent = j.sentOk and L.UI_SENT_OK:format(NS.Age(time() - j.sentOk))
                or (j.sentAt and L.UI_SENT_WAIT or "")
            row.line3:SetText(L.UI_MY_ROLES:format(Groups.RoleNames(j.roles)) .. "   ·   " .. sent)
            row.state:SetText(j.needsUpdate and ("|cffff9933" .. L.UI_NEEDS_UPDATE .. "|r") or L.ST_MEMBER)
        else
            row.line3:SetText(L.UI_MY_ROLES:format(Groups.RoleNames(j.roles)) .. "   ·   " .. L.UI_WAITING_APPROVAL)
            row.state:SetText(L.ST_PENDING)
        end
        local buttons = {
            { j.status == "member" and L.UI_LEAVE or L.UI_CANCEL_REQUEST, function()
                UI.Confirm(Main.Frame(), L.UI_LEAVE_Q:format(e.name or "?"), L.UI_LEAVE, function()
                    Groups.Leave(e.id)
                end)
            end },
        }
        if j.status == "member" then
            table.insert(buttons, 1, { L.UI_UPDATE, function()
                Groups.SendProfile(e.id, true)
            end, true, L.UI_UPDATE_TIP })
            table.insert(buttons, 1, { L.UI_VIEW, function() Main.Show("roster", e.id) end })
        end
        Main.SetRowButtons(row, buttons)
    end)
    return f
end

function Mine.Refresh()
    local notes = Groups.UpdateRequests()
    if #notes > 0 then
        local who = {}
        for _, j in ipairs(notes) do who[#who + 1] = L.ALERT_UPDATE_SHORT:format(j.leader, j.name or "?") end
        Mine.banner.text:SetText(table.concat(who, "  "))
        Mine.banner:Show()
    else
        Mine.banner:Hide()
    end
    Mine.list:ClearAllPoints()
    Mine.list:SetPoint("TOPLEFT", Mine.frame, "TOPLEFT", 0, #notes > 0 and -40 or 0)
    Mine.list:SetPoint("BOTTOMRIGHT", Mine.frame, "BOTTOMRIGHT", 0, 16)
    local items = {}
    for _, e in ipairs(Groups.List()) do
        if e.joined then items[#items + 1] = e end
    end
    Mine.list:SetItems(items, L.UI_MINE_EMPTY)
end

-- ---------------------------------------------------------------------------------------
-- Tab: groups I manage

local Manage = {}
Main.Register("manage", Manage)

function Manage.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    local create = UI.Button(f, L.UI_CREATE, 160, 24, function() Main.Show("create") end)
    create:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    local head = UI.Text(f, 12, C.dim)
    head:SetPoint("LEFT", f, "TOPLEFT", 2, -12)
    head:SetPoint("RIGHT", create, "LEFT", -10, 0)
    head:SetText(L.UI_MANAGE_HELP)
    Manage.list = UI.List(f, 66, 4, MakeGroupRow, function(row, e)
        local g = e.managed
        local status = g.status == "o" and L.OPEN or (g.status == "c" and L.CLOSED or L.ARCHIVED)
        row.name:SetText(e.name)
        row.line2:SetText(Main.GroupLine2(e) .. "   ·   " .. status)
        row.line3:SetText(Main.SlotsText(e))
        local n = Groups.Count(g.requests)
        local state = Groups.AmLeader(g) and L.ST_LEADER or L.ST_ADMIN
        if n > 0 then state = "|cffff9933" .. L.UI_REQUESTS_N:format(n) .. "|r   " .. state end
        row.state:SetText(state)
        Main.SetRowButtons(row, { { L.UI_OPEN_BOARD, function() Main.Show("board", e.id) end } })
    end)
    Manage.list:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -32)
    Manage.list:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 16)
    return f
end

function Manage.Refresh()
    local items = {}
    for _, e in ipairs(Groups.List()) do
        if e.managed then items[#items + 1] = e end
    end
    Manage.list:SetItems(items, L.UI_MANAGE_EMPTY)
end
