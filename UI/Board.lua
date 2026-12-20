-- Guild Muster Forever: the board a manager sees for one group. Four columns (tanks, healers, damage,
-- unassigned) with a card per member, the requests waiting for an answer and the group's tools.
local _, NS = ...
local L, UI, Groups, Profile = NS.L, NS.UI, NS.Groups, NS.Profile
local C = UI.COLORS
local Main = UI.Main

local Board = { tab = "manage", needsArg = true }
Main.Register("board", Board)

local COLUMNS = { "T", "H", "D", "" }
local CARD_H, CARD_GAP = 36, 3

-- Profiles are text; decoding one is cheap but the board redraws often.
local decoded = {}
local decodedCount = 0
function Board.Decode(text)
    if not text then return nil end
    local p = decoded[text]
    if not p then
        if decodedCount > 300 then decoded, decodedCount = {}, 0 end
        p = Profile.Decode(text)
        decoded[text] = p
        decodedCount = decodedCount + 1
    end
    return p
end

local function Group() return Board.id and NS.char.managed[Board.id] end

local function Say(text, color)
    Board.msg:SetText(text or "")
    Board.msg:SetTextColor(unpack(color or C.dim))
end

local function DoAssign(name, role)
    local key, problem = Groups.Assign(Board.id, name, role)
    if not key then
        Say(problem == "full" and L.ASSIGN_FULL:format(L.ROLE_PLURAL[role]) or L.MEMBER_NONE:format(name), C.bad)
    elseif problem == "mismatch" then
        Say(L.ASSIGN_MISMATCH:format(key, L.ROLE[role]), C.warn)
    else
        Say(role == "" and L.ASSIGN_UNSET:format(key) or L.ASSIGN_DONE:format(key, L.ROLE[role]), C.good)
    end
    Board.Refresh()
end

-- ---------------------------------------------------------------------------------------
-- Dragging a card

local ghost
local function Ghost()
    if ghost then return ghost end
    ghost = UI.Panel(UIParent, C.hover)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetSize(170, 24)
    ghost.text = UI.Text(ghost, 12, C.text, "CENTER")
    ghost.text:SetAllPoints(ghost)
    ghost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale + 12, y / scale - 12)
        for _, col in ipairs(Board.cols) do
            col.drop:SetShown(col:IsMouseOver())
        end
    end)
    ghost:Hide()
    return ghost
end

local function DragStart(card)
    if not card.item then return end
    Board.dragging = card.item
    local g = Ghost()
    g.text:SetText(card.item.name)
    g:Show()
end

local function DragStop(card)
    card.dragged = GetTime()
    if ghost then ghost:Hide() end
    local item = Board.dragging
    Board.dragging = nil
    for _, col in ipairs(Board.cols) do
        col.drop:Hide()
        if item and col:IsMouseOver() and col.role ~= (item.slot or "") then
            DoAssign(item.name, col.role)
        end
    end
end

-- ---------------------------------------------------------------------------------------
-- Cards

local function CardMenu(card)
    local m = card.item
    local g = Group()
    if not m or not g then return end
    local items = { { m.name, nil, true } }
    for _, role in ipairs(COLUMNS) do
        local label = role == "" and L.UI_TO_UNASSIGNED or L.UI_MOVE_TO:format(L.ROLE_PLURAL[role])
        items[#items + 1] = { label, function() DoAssign(m.name, role) end, (m.slot or "") == role }
    end
    items[#items + 1] = { L.UI_VIEW_GEAR, function() Main.Show("sheet", { id = Board.id, name = m.name }) end }
    if Groups.AmLeader(g) and not m.leader then
        if m.admin then
            items[#items + 1] = { L.UI_REMOVE_ADMIN, function()
                Groups.SetAdmin(Board.id, m.name, false)
                Say(L.UI_ADMIN_OFF:format(m.name), C.good)
            end }
        else
            items[#items + 1] = { L.UI_MAKE_ADMIN, function()
                UI.Confirm(Main.Frame(), L.UI_MAKE_ADMIN_Q:format(m.name), L.UI_MAKE_ADMIN, function()
                    Groups.SetAdmin(Board.id, m.name, true)
                    Say(L.UI_ADMIN_ON:format(m.name), C.good)
                end)
            end }
        end
    end
    if not m.leader then
        items[#items + 1] = { L.UI_KICK, function()
            UI.Confirm(Main.Frame(), L.UI_KICK_Q:format(m.name, g.name), L.UI_KICK, function()
                Groups.Kick(Board.id, m.name)
                Say(L.KICK_DONE:format(m.name), C.good)
            end)
        end, false, color = C.bad }
    end
    UI.Menu(card, items)
end

local function MakeCard(list, i)
    local card = CreateFrame("Button", nil, list)
    card.bg = UI.Fill(card, C.row)
    card.hl = card:CreateTexture(nil, "HIGHLIGHT")
    card.hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    card.hl:SetBlendMode("ADD")
    card.hl:SetAllPoints(card)
    card.hl:SetAlpha(0.3)
    card.bar = card:CreateTexture(nil, "ARTWORK")
    card.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
    card.bar:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    card.bar:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
    card.bar:SetWidth(3)
    card.name = UI.Text(card, 13, C.text)
    card.name:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -4)
    card.name:SetPoint("TOPRIGHT", card, "TOPRIGHT", -46, -4)
    card.info = UI.Text(card, 10, C.dim)
    card.info:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 8, 5)
    card.info:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -4, 5)
    card.badge = UI.Text(card, 10, C.gold, "RIGHT")
    card.badge:SetPoint("TOPRIGHT", card, "TOPRIGHT", -5, -5)
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", function(self)
        NS.Trace("drag start %s", self.item and self.item.name or "?")
        DragStart(self)
    end)
    card:SetScript("OnDragStop", function(self)
        local over = "-"
        for _, col in ipairs(Board.cols) do if col:IsMouseOver() then over = col.role == "" and "unassigned" or col.role end end
        NS.Trace("drag stop %s over %s", self.item and self.item.name or "?", over)
        DragStop(self)
    end)
    card:SetScript("PreClick", function(self, mouse)
        NS.Trace("click card %s %s", self.item and self.item.name or "?", tostring(mouse))
    end)
    card:SetScript("OnClick", function(self, mouse)
        if not self.item then return end
        if mouse == "RightButton" then return CardMenu(self) end
        if GetTime() - (self.dragged or 0) < 0.3 then return end
        Main.Show("sheet", { id = Board.id, name = self.item.name })
    end)
    card:SetScript("OnEnter", function(self)
        local m = self.item
        if not m then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(m.name, 1, 0.82, 0.3)
        local p = m.p
        if p then
            GameTooltip:AddLine(L.UI_LEVEL_RACE_CLASS:format(p.level or 0, Profile.RaceName(p.race), Profile.ClassName(p.class)), 1, 1, 1)
            if p.ilvl then GameTooltip:AddLine(L.UI_ILVL:format(p.ilvl), 1, 1, 1) end
            local profs = Profile.ProfessionText(p)
            if profs ~= "" then GameTooltip:AddLine(profs, 0.8, 0.8, 0.8, true) end
        else
            GameTooltip:AddLine(L.UI_NO_DATA_YET, 0.8, 0.8, 0.8, true)
        end
        GameTooltip:AddLine(L.UI_WANTS:format(Groups.RoleNames(m.roles)), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(L.UI_CARD_HINT, 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    card:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return card
end

local function FillCard(card, m)
    local p = m.p
    local color = UI.ClassColor(p and p.class)
    card.bar:SetVertexColor(unpack(color))
    card.name:SetText(m.name)
    card.name:SetTextColor(unpack(color))
    local roles = Groups.NormRoles(m.roles)
    local rolesText = ""
    for r in roles:gmatch(".") do rolesText = rolesText .. UI.RoleMarkup(r, 12) end
    if rolesText == "" then rolesText = "-" end
    if m.slot ~= "" and not roles:find(m.slot, 1, true) and roles ~= "" then
        rolesText = rolesText .. " |cffff9933(!)|r"
    end
    if p then
        local age = m.updated and NS.Age(time() - m.updated) or "?"
        card.info:SetText(L.UI_CARD_INFO:format(p.level or 0, p.ilvl or "?", rolesText, age))
    else
        card.info:SetText(rolesText .. "   " .. L.UI_NO_DATA_YET)
    end
    card.badge:SetText(m.leader and (UI.LeaderMarkup(12) .. L.UI_BADGE_LEADER) or (m.admin and L.UI_BADGE_ADMIN or ""))
end

-- ---------------------------------------------------------------------------------------
-- Requests strip

local function MakeChip(parent)
    local chip = UI.Panel(parent, { 0.16, 0.12, 0.05, 0.85 })
    chip:SetSize(236, 26)
    chip.name = UI.Text(chip, 12, C.text)
    chip.name:SetPoint("LEFT", chip, "LEFT", 8, 0)
    chip.name:SetPoint("RIGHT", chip, "RIGHT", -128, 0)
    chip.yes = UI.Button(chip, L.UI_APPROVE, 60, 20)
    chip.yes:SetPoint("RIGHT", chip, "RIGHT", -64, 0)
    chip.no = UI.Button(chip, L.UI_REJECT, 58, 20)
    chip.no:SetPoint("RIGHT", chip, "RIGHT", -3, 0)
    chip.yes:SetScript("OnClick", function()
        local key = Groups.Approve(Board.id, chip.who)
        if key then Say(L.APPROVE_DONE:format(key), C.good) end
        Board.Refresh()
    end)
    chip.no:SetScript("OnClick", function()
        local key = Groups.Reject(Board.id, chip.who)
        if key then Say(L.REJECT_DONE:format(key), C.good) end
        Board.Refresh()
    end)
    chip:EnableMouse(true)
    chip:SetScript("OnEnter", function(self)
        if not self.when then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L.UI_ASKED_AGO:format(NS.Age(time() - self.when)), 1, 1, 1)
        GameTooltip:AddLine(L.UI_APPROVE_TIP, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    chip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return chip
end

-- ---------------------------------------------------------------------------------------
-- Building

function Board.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    Board.frame = f

    Board.title = UI.Text(f, 16, C.gold)
    Board.title:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    Board.title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -110, -2)
    Board.info = UI.Text(f, 11, C.dim)
    Board.info:SetPoint("TOPLEFT", Board.title, "BOTTOMLEFT", 0, -5)
    Board.info:SetPoint("TOPRIGHT", Board.title, "BOTTOMRIGHT", 0, -5)
    local back = UI.Button(f, L.UI_BACK, 100, 24, function() Main.Show("manage") end)
    back:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)

    -- toolbar
    local tools = {}
    local function Tool(text, w, fn)
        local b = UI.Button(f, text, w, 22, fn)
        if #tools == 0 then
            b:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -44)
        else
            b:SetPoint("LEFT", tools[#tools], "RIGHT", 6, 0)
        end
        tools[#tools + 1] = b
        return b
    end
    Board.edit = Tool(L.UI_EDIT, 70, function() Main.Show("create", Board.id) end)
    Board.ask = Tool(L.UI_ASK_UPDATE, 140, function()
        local n = Groups.RequestUpdates(Board.id)
        Say(L.REFRESH_DONE:format(n), C.good)
    end)
    Board.ask.tip = L.UI_ASK_UPDATE_TIP
    Board.openClose = Tool(L.UI_CLOSE_GROUP, 110, function()
        local g = Group()
        if not g then return end
        Groups.SetStatus(Board.id, g.status == "o" and "c" or "o")
        Say(g.status == "o" and L.OPEN_DONE:format(g.name) or L.CLOSE_DONE:format(g.name), C.good)
    end)
    Board.archive = Tool(L.UI_ARCHIVE, 90, function()
        local g = Group()
        if not g then return end
        Groups.SetStatus(Board.id, g.status == "a" and "c" or "a")
        Say(g.status == "a" and L.UI_ARCHIVED_DONE or L.UI_RESTORED_DONE, C.good)
    end)
    Board.del = Tool(L.UI_DELETE, 80, function()
        local g = Group()
        if not g then return end
        UI.Confirm(Main.Frame(), L.UI_DELETE_Q:format(g.name), L.UI_DELETE, function()
            local name = g.name
            if Groups.Delete(Board.id) then
                NS.Print(L.DELETE_DONE, name)
                Main.Show("manage")
            end
        end)
    end)
    Board.join = Tool(L.UI_JOIN_SELF, 110, function(self)
        local e = Groups.Get(Board.id)
        if e then Main.ShowPicker(self, e) end
    end)
    Board.join.tip = L.UI_JOIN_SELF_TIP
    Board.msg = UI.Text(f, 11, C.dim, "RIGHT")
    Board.msg:SetPoint("LEFT", tools[#tools], "RIGHT", 10, 0)
    Board.msg:SetPoint("RIGHT", f, "TOPRIGHT", -2, -55)

    -- requests
    local req = CreateFrame("Frame", nil, f)
    req:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -74)
    req:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -74)
    req:SetHeight(26)
    req:EnableMouseWheel(true)
    req.offset = 0
    req.label = UI.Text(req, 12, C.warn)
    req.label:SetPoint("LEFT", req, "LEFT", 2, 0)
    req.label:SetWidth(96)
    req.chips = {}
    for i = 1, 3 do
        local chip = MakeChip(req)
        chip:SetPoint("LEFT", req, "LEFT", 100 + (i - 1) * 242, 0)
        req.chips[i] = chip
    end
    req.more = UI.Text(req, 10, C.dim, "RIGHT")
    req.more:SetPoint("RIGHT", req, "RIGHT", 0, 0)
    -- the strip stays visible with none waiting, so it is clear where requests show up (1.2.3)
    req.none = UI.Text(req, 12, C.dim)
    req.none:SetPoint("LEFT", req, "LEFT", 104, 0)
    req.none:SetText(L.UI_NO_REQUESTS)
    req:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta
        Board.Refresh()
    end)
    Board.req = req

    -- columns
    Board.cols = {}
    local colW = (800 - 3 * 8) / 4
    for i, role in ipairs(COLUMNS) do
        local col = UI.Panel(f, C.panel)
        col.role = role
        col:SetWidth(colW)
        col.head = UI.Text(col, 13, role == "" and C.dim or C[role])
        col.head:SetPoint("TOPLEFT", col, "TOPLEFT", 8, -6)
        col.head:SetHeight(18)
        col.drop = UI.Fill(col, { 1, 0.82, 0.3, 0.12 }, "ARTWORK")
        col.drop:Hide()
        col.list = UI.List(col, CARD_H, CARD_GAP, MakeCard, FillCard)
        col.list:SetPoint("TOPLEFT", col, "TOPLEFT", 5, -30)
        col.list:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", -5, 16)
        Board.cols[i] = col
        col.index = i
        col.colW = colW
    end

    local hint = UI.Text(f, 10, C.dim)
    hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 2, 0)
    hint:SetText(L.UI_BOARD_HINT)
    return f
end

local function PlaceColumns(top)
    for i, col in ipairs(Board.cols) do
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", Board.frame, "TOPLEFT", (i - 1) * (col.colW + 8), top)
        col:SetPoint("BOTTOMLEFT", Board.frame, "BOTTOMLEFT", (i - 1) * (col.colW + 8), 16)
    end
end

function Board.Open(id)
    if Board.id ~= id then
        Board.req.offset = 0
        if Board.msg then Say("") end
    end
    Board.id = id
end

function Board.Refresh()
    local g = Group()
    if not g then
        Board.id = nil
        Main.Show("manage")
        return
    end
    local leader = Groups.AmLeader(g)
    Board.title:SetText(g.name)
    local status = g.status == "o" and ("|cff66dd66" .. L.OPEN .. "|r")
        or (g.status == "c" and ("|cffff9933" .. L.CLOSED .. "|r") or L.ARCHIVED)
    local parts = { status, L.UI_LEADER:format(g.leader or "?") }
    local admins = {}
    for _, name in ipairs(Groups.SortedKeys(g.admins)) do admins[#admins + 1] = name end
    if #admins > 0 then parts[#parts + 1] = L.UI_ADMINS:format(table.concat(admins, ", ")) end
    if (g.when or "") ~= "" then parts[#parts + 1] = g.when end
    if (g.minlvl or 0) > 0 then parts[#parts + 1] = L.UI_MINLVL:format(g.minlvl) end
    if (g.minilvl or 0) > 0 then parts[#parts + 1] = L.UI_MINILVL:format(g.minilvl) end
    if (g.note or "") ~= "" then parts[#parts + 1] = g.note end
    Board.info:SetText(table.concat(parts, "   ·   "))

    Board.openClose:SetLabel(g.status == "o" and L.UI_CLOSE_GROUP or L.UI_REOPEN)
    Board.openClose:SetOn(g.status ~= "a")
    Board.archive:SetLabel(g.status == "a" and L.UI_RESTORE or L.UI_ARCHIVE)
    Board.del:SetShown(leader)
    Board.join:SetShown(not NS.FindKey(g.members, NS.PlayerName()))

    -- requests
    local names = Groups.SortedKeys(g.requests)
    local req = Board.req
    req:Show()
    req.none:SetShown(#names == 0)
    if #names > 0 then
        req.offset = math.max(0, math.min(req.offset, #names - #req.chips))
        req.label:SetText(L.UI_REQUESTS_N:format(#names))
        for i, chip in ipairs(req.chips) do
            local who = names[i + req.offset]
            chip.who, chip.when = who, who and g.requests[who]
            chip.name:SetText(who or "")
            chip:SetShown(who ~= nil)
        end
        req.more:SetText(#names > #req.chips and ("%d-%d / %d"):format(req.offset + 1,
            math.min(#names, req.offset + #req.chips), #names) or "")
    else
        req.label:SetText(L.UI_REQUESTS_N:format(0))
        for _, chip in ipairs(req.chips) do chip.who, chip.when = nil, nil chip:Hide() end
        req.more:SetText("")
    end
    PlaceColumns(-106)

    -- members by column
    local byRole = { T = {}, H = {}, D = {}, [""] = {} }
    for name, m in pairs(g.members) do
        local slot = byRole[m.slot or ""] and (m.slot or "") or ""
        table.insert(byRole[slot], {
            name = name, roles = m.roles or "", slot = slot, updated = m.updated,
            p = Board.Decode(m.profile), leader = Groups.IsLeader(g, name),
            admin = NS.FindKey(g.admins, name) ~= nil,
        })
    end
    local f = Groups.Filled(g)
    for _, col in ipairs(Board.cols) do
        local items = byRole[col.role]
        table.sort(items, function(a, b) return a.name:lower() < b.name:lower() end)
        if col.role == "" then
            col.head:SetText(L.UI_UNASSIGNED_N:format(#items))
        else
            local want = g[Groups.ROLE_FIELD[col.role]] or 0
            local full = f[col.role] >= want
            col.head:SetText(("%s %s  %s%d/%d|r"):format(UI.RoleMarkup(col.role, 18), L.ROLE_PLURAL[col.role],
                full and "|cff66dd66" or "|cffffffff", f[col.role], want))
        end
        col.list:SetItems(items, col.role == "" and L.UI_UNASSIGNED_EMPTY or L.UI_DROP_HERE)
    end
end
