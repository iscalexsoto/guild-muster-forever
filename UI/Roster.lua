-- Guild Muster Forever: a group as its members see it: who is in it and where the leader put them (no gear),
-- plus this character's own roles and data.
local _, NS = ...
local L, UI, Groups = NS.L, NS.UI, NS.Groups
local C = UI.COLORS
local Main = UI.Main

local Roster = { tab = "mine", needsArg = true }
Main.Register("roster", Roster)

local COLUMNS = { "T", "H", "D", "" }

local function MakeName(list)
    local row = CreateFrame("Frame", nil, list)
    row.bg = UI.Fill(row, C.row)
    row.name = UI.Text(row, 12, C.text)
    row.name:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -50, 0)
    row.roles = UI.Text(row, 10, C.dim, "RIGHT")
    row.roles:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    return row
end

local function FillName(row, m)
    row.name:SetText(m.name)
    row.name:SetTextColor(unpack(NS.IsSelf(m.name) and C.gold or C.text))
    local s = ""
    for r in Groups.NormRoles(m.roles):gmatch(".") do s = s .. UI.RoleMarkup(r, 12) end
    row.roles:SetText(s)
end

function Roster.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    Roster.frame = f
    Roster.title = UI.Text(f, 16, C.gold)
    Roster.title:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    Roster.title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -110, -2)
    Roster.info = UI.Text(f, 11, C.dim)
    Roster.info:SetPoint("TOPLEFT", Roster.title, "BOTTOMLEFT", 0, -5)
    Roster.info:SetPoint("TOPRIGHT", Roster.title, "BOTTOMRIGHT", 0, -5)
    local back = UI.Button(f, L.UI_BACK, 100, 24, function() Main.Show("mine") end)
    back:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)

    -- my part
    local mine = UI.Panel(f, C.panel)
    mine:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -42)
    mine:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -42)
    mine:SetHeight(64)
    local lab = UI.Text(mine, 12, C.text)
    lab:SetPoint("TOPLEFT", mine, "TOPLEFT", 10, -10)
    lab:SetText(L.UI_MY_ROLES_LABEL)
    Roster.roleButtons = {}
    local prev
    for _, role in ipairs(Groups.ROLES) do
        local b = UI.RoleToggle(mine, role, 26, 96, function()
            local j = NS.char.joined[Roster.id]
            if not j then return end
            local roles = j.roles or ""
            if roles:find(role, 1, true) then roles = roles:gsub(role, "") else roles = roles .. role end
            roles = Groups.NormRoles(roles)
            if roles == "" then return end -- at least one
            Groups.SetRoles(Roster.id, roles)
        end)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("LEFT", lab, "RIGHT", 14, 0) end
        b.role = role
        prev = b
        Roster.roleButtons[#Roster.roleButtons + 1] = b
    end
    Roster.update = UI.Button(mine, L.UI_UPDATE_NOW, 150, 22, function()
        Groups.SendProfile(Roster.id, true)
    end)
    Roster.update:SetPoint("TOPRIGHT", mine, "TOPRIGHT", -10, -8)
    Roster.update.tip = L.UI_UPDATE_TIP
    Roster.sent = UI.Text(mine, 11, C.dim)
    Roster.sent:SetPoint("BOTTOMLEFT", mine, "BOTTOMLEFT", 10, 10)
    Roster.sent:SetPoint("BOTTOMRIGHT", mine, "BOTTOMRIGHT", -10, 10)

    Roster.status = UI.Text(f, 11, C.dim)
    Roster.status:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -116)
    Roster.status:SetPoint("TOPRIGHT", f, "TOPRIGHT", -110, -116)
    local refresh = UI.Button(f, L.UI_REFRESH, 100, 22, function() Roster.Ask() end)
    refresh:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -112)

    Roster.cols = {}
    local colW = (800 - 3 * 8) / 4
    for i, role in ipairs(COLUMNS) do
        local col = UI.Panel(f, C.panel)
        col:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (colW + 8), -142)
        col:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", (i - 1) * (colW + 8), 14)
        col:SetWidth(colW)
        col.role = role
        col.head = UI.Text(col, 13, role == "" and C.dim or C[role])
        col.head:SetPoint("TOPLEFT", col, "TOPLEFT", 8, -6)
        col.head:SetHeight(18)
        col.list = UI.List(col, 24, 2, MakeName, FillName)
        col.list:SetPoint("TOPLEFT", col, "TOPLEFT", 5, -30)
        col.list:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", -5, 14)
        Roster.cols[i] = col
    end
    return f
end

function Roster.Ask()
    Roster.asked = Groups.AskRoster(Roster.id) or false
    Roster.askedAt = time()
    Main.Refresh()
end

function Roster.Open(id)
    Roster.id = id
    Roster.Ask()
end

function Roster.Refresh()
    local j = Roster.id and NS.char.joined[Roster.id]
    if not j then return Main.Show("mine") end
    local e = Groups.Get(Roster.id) or j
    Roster.title:SetText(e.name or "?")
    local parts = { L.UI_LEADER:format(j.leader or "?") }
    local admins = Groups.SortedKeys(j.admins)
    if #admins > 0 then parts[#parts + 1] = L.UI_ADMINS:format(table.concat(admins, ", ")) end
    if (e.when or "") ~= "" then parts[#parts + 1] = e.when end
    if (e.note or "") ~= "" then parts[#parts + 1] = e.note end
    Roster.info:SetText(table.concat(parts, "   ·   "))

    for _, b in ipairs(Roster.roleButtons) do b:SetActive((j.roles or ""):find(b.role, 1, true) ~= nil) end
    local member = j.status == "member"
    Roster.update:SetOn(member)
    if not member then
        Roster.sent:SetText(L.UI_WAITING_APPROVAL)
    elseif j.needsUpdate then
        Roster.sent:SetText("|cffff9933" .. L.ALERT_UPDATE_SHORT:format(j.leader, j.name or "?") .. "|r")
    elseif j.sentOk then
        Roster.sent:SetText(L.UI_SENT_OK:format(NS.Age(time() - j.sentOk)) .. "   ·   " .. L.UI_ONLY_MANAGERS)
    else
        Roster.sent:SetText((j.sentAt and L.UI_SENT_WAIT or "") .. "   ·   " .. L.UI_ONLY_MANAGERS)
    end

    local r = Groups.rosters[Roster.id]
    local byRole = { T = {}, H = {}, D = {}, [""] = {} }
    if r then
        for _, m in ipairs(r.members) do
            local slot = byRole[m.slot or ""] and (m.slot or "") or ""
            table.insert(byRole[slot], m)
        end
        Roster.status:SetText(L.UI_ROSTER_AT:format(NS.Age(time() - r.time)))
    elseif Roster.asked then
        Roster.status:SetText(L.UI_ROSTER_ASKING:format(Roster.asked))
    else
        Roster.status:SetText(L.UI_ROSTER_NOBODY)
    end
    for _, col in ipairs(Roster.cols) do
        local items = byRole[col.role]
        if col.role == "" then
            col.head:SetText(L.UI_UNASSIGNED_N:format(#items))
        else
            local want = r and r.comp[col.role] or (e[Groups.ROLE_FIELD[col.role]] or 0)
            col.head:SetText(("%s %s  %d/%d"):format(UI.RoleMarkup(col.role, 18), L.ROLE_PLURAL[col.role], #items, want))
        end
        col.list:SetItems(items, "")
    end
end
