-- Guild Muster Forever: one member's sheet, for managers: who they are, their professions and the 17 items
-- they sent. "Verify" compares the sheet with what the game shows when inspecting them.
local _, NS = ...
local L, UI, Groups, Profile = NS.L, NS.UI, NS.Groups, NS.Profile
local C = UI.COLORS
local Main = UI.Main

local Sheet = { tab = "manage", needsArg = true }
Main.Register("sheet", Sheet)

local SLOT_NAMES = {
    [1] = "HEADSLOT", [2] = "NECKSLOT", [3] = "SHOULDERSLOT", [15] = "BACKSLOT", [5] = "CHESTSLOT",
    [9] = "WRISTSLOT", [10] = "HANDSSLOT", [6] = "WAISTSLOT", [7] = "LEGSSLOT", [8] = "FEETSLOT",
    [11] = "FINGER0SLOT", [12] = "FINGER1SLOT", [13] = "TRINKET0SLOT", [14] = "TRINKET1SLOT",
    [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT", [18] = "RANGEDSLOT",
}
local ROW_H, ROW_GAP = 36, 2
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local function Member()
    local g = Sheet.id and NS.char.managed[Sheet.id]
    if not g then return end
    local key = NS.FindKey(g.members, Sheet.name)
    if not key then return g end
    return g, key, g.members[key]
end

local function Say(text, color)
    Sheet.msg:SetText(text or "")
    Sheet.msg:SetTextColor(unpack(color or C.dim))
end

local function EmptyIcon(slot)
    if not GetInventorySlotInfo then return QUESTION end
    local _, texture = NS.Try(GetInventorySlotInfo, SLOT_NAMES[slot])
    return texture or QUESTION
end

-- name, link, quality, item level, icon for a compact item (name nil while the game loads it)
local function ItemInfo(compact)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local itemString = Profile.ItemString(compact)
    local name, link, quality, level, _, _, _, _, _, icon = NS.Try(getInfo, itemString)
    local id = Profile.ItemId(compact)
    if not icon and id then
        local byId = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
        icon = NS.Try(byId, id)
    end
    if link and C_Item and C_Item.GetDetailedItemLevelInfo then
        level = NS.Try(C_Item.GetDetailedItemLevelInfo, link) or level
    end
    if not name and id and C_Item and C_Item.RequestLoadItemDataByID then
        NS.Try(C_Item.RequestLoadItemDataByID, id)
    end
    return name, link, quality, level, icon
end

local function QualityColor(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return { c.r, c.g, c.b, 1 } end
    return C.text
end

-- ---------------------------------------------------------------------------------------

local function MakeSlot(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(ROW_H)
    b.bg = UI.Fill(b, C.row)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ROW_H - 4, ROW_H - 4)
    b.icon:SetPoint("LEFT", b, "LEFT", 2, 0)
    b.name = UI.Text(b, 13, C.text)
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, -2)
    b.name:SetPoint("TOPRIGHT", b, "TOPRIGHT", -6, -4)
    b.sub = UI.Text(b, 10, C.dim)
    b.sub:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 8, 2)
    b.sub:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, 4)
    b.check = UI.Text(b, 11, C.good, "RIGHT")
    b.check:SetPoint("TOPRIGHT", b, "TOPRIGHT", -6, -4)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", function(self)
        self.bg:SetVertexColor(unpack(C.hover))
        if not self.compact then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        NS.Try(GameTooltip.SetHyperlink, GameTooltip, self.link or Profile.ItemString(self.compact))
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetVertexColor(unpack(C.row))
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self)
        if self.link and HandleModifiedItemClick then HandleModifiedItemClick(self.link) end
    end)
    return b
end

function Sheet.Build(parent)
    local f = CreateFrame("Frame", nil, parent)
    Sheet.frame = f
    Sheet.title = UI.Text(f, 17, C.gold)
    Sheet.title:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    Sheet.title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -330, -2)
    Sheet.line1 = UI.Text(f, 12, C.text)
    Sheet.line1:SetPoint("TOPLEFT", Sheet.title, "BOTTOMLEFT", 0, -5)
    Sheet.line1:SetWidth(790)
    Sheet.line2 = UI.Text(f, 11, C.dim)
    Sheet.line2:SetPoint("TOPLEFT", Sheet.line1, "BOTTOMLEFT", 0, -4)
    Sheet.line2:SetWidth(790)
    Sheet.line3 = UI.Text(f, 11, C.dim)
    Sheet.line3:SetPoint("TOPLEFT", Sheet.line2, "BOTTOMLEFT", 0, -4)
    Sheet.line3:SetWidth(790)

    local back = UI.Button(f, L.UI_BACK, 90, 24, function() Main.Show("board", Sheet.id) end)
    back:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    Sheet.kick = UI.Button(f, L.UI_KICK, 90, 24, function()
        local g, key = Member()
        if not key then return end
        UI.Confirm(Main.Frame(), L.UI_KICK_Q:format(key, g.name), L.UI_KICK, function()
            Groups.Kick(Sheet.id, key)
            NS.Print(L.KICK_DONE, key)
            Main.Show("board", Sheet.id)
        end)
    end)
    Sheet.kick:SetPoint("RIGHT", back, "LEFT", -6, 0)
    Sheet.verify = UI.Button(f, L.UI_VERIFY, 120, 24, function() Sheet.Verify() end)
    Sheet.verify:SetPoint("RIGHT", Sheet.kick, "LEFT", -6, 0)
    Sheet.verify.tip = L.UI_VERIFY_TIP

    -- quick assignment
    Sheet.slotButtons = {}
    local prev
    for _, role in ipairs({ "", "D", "H", "T" }) do
        local b = UI.Button(f, role == "" and "-" or (UI.RoleMarkup(role, 14) .. " " .. L.ROLE[role]), role == "" and 30 or 92, 22, function()
            local _, key = Member()
            if not key then return end
            local ok, problem = Groups.Assign(Sheet.id, key, role)
            if not ok then
                Say(problem == "full" and L.ASSIGN_FULL:format(L.ROLE_PLURAL[role]) or "", C.bad)
            elseif problem == "mismatch" then
                Say(L.ASSIGN_MISMATCH:format(key, L.ROLE[role]), C.warn)
            else
                Say("")
            end
        end)
        if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -78 - 8 * (ROW_H + ROW_GAP) - 4) end
        b.role = role
        prev = b
        Sheet.slotButtons[#Sheet.slotButtons + 1] = b
    end
    local slotLabel = UI.Text(f, 11, C.dim, "RIGHT")
    slotLabel:SetPoint("RIGHT", prev, "LEFT", -6, 0)
    slotLabel:SetText(L.UI_SLOT_LABEL)

    Sheet.slots = {}
    local colW = (800 - 10) / 2
    for i, slot in ipairs(Profile.SLOTS) do
        local b = MakeSlot(f)
        local col = (i <= 9) and 0 or 1
        local rowIdx = (i <= 9) and (i - 1) or (i - 10)
        b:SetWidth(colW)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", col * (colW + 10), -78 - rowIdx * (ROW_H + ROW_GAP))
        b.slot = slot
        Sheet.slots[i] = b
    end
    Sheet.msg = UI.Text(f, 11, C.dim)
    Sheet.msg:SetPoint("TOPLEFT", f, "TOPLEFT", colW + 10, -78 - 8 * (ROW_H + ROW_GAP) - 28)
    Sheet.msg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -78 - 8 * (ROW_H + ROW_GAP) - 28)
    Sheet.msg:SetHeight(26)
    Sheet.msg:SetWordWrap(true)
    Sheet.msg:SetJustifyV("TOP")
    return f
end

function Sheet.Open(arg)
    if not arg then return end
    if Sheet.id ~= arg.id or Sheet.name ~= arg.name then
        Sheet.verified = nil
        if Sheet.msg then Say("") end
    end
    Sheet.id, Sheet.name = arg.id, arg.name
end

function Sheet.Refresh()
    local g, key, m = Member()
    if not g then return Main.Show("manage") end
    if not key then return Main.Show("board", Sheet.id) end
    local p = m.profile and Profile.Decode(m.profile)
    local color = UI.ClassColor(p and p.class)
    Sheet.title:SetText(key)
    Sheet.title:SetTextColor(unpack(color))
    local badge = Groups.IsLeader(g, key) and L.UI_BADGE_LEADER or (NS.FindKey(g.admins, key) and L.UI_BADGE_ADMIN)
    local slotName = (m.slot or "") == "" and L.UNASSIGNED or L.ROLE[m.slot]
    if p then
        Sheet.line1:SetText(L.UI_LEVEL_RACE_CLASS:format(p.level or 0, Profile.RaceName(p.race), Profile.ClassName(p.class))
            .. "   ·   " .. L.UI_ILVL:format(p.ilvl or "?") .. (badge and ("   ·   " .. badge) or ""))
        local profs = Profile.ProfessionText(p)
        Sheet.line2:SetText(L.UI_PROFS:format(profs ~= "" and profs or "-"))
    else
        Sheet.line1:SetText(L.UI_NO_DATA_YET .. (badge and ("   ·   " .. badge) or ""))
        Sheet.line2:SetText("")
    end
    local age = m.updated and L.UI_UPDATED_AGO:format(NS.Age(time() - m.updated)) or ""
    Sheet.line3:SetText(L.UI_WANTS:format(Groups.RoleNames(m.roles)) .. "   ·   "
        .. L.UI_SLOT_IS:format(slotName) .. (age ~= "" and ("   ·   " .. age) or ""))
    Sheet.kick:SetShown(not Groups.IsLeader(g, key))
    Sheet.verify:SetOn(p ~= nil)
    for _, b in ipairs(Sheet.slotButtons) do b:SetActive((m.slot or "") == b.role) end

    for _, b in ipairs(Sheet.slots) do
        local compact = p and p.gear[b.slot]
        b.compact, b.link = compact, nil
        local slotText = L.SLOT[b.slot] or ("#" .. b.slot)
        if compact then
            local name, link, quality, level, icon = ItemInfo(compact)
            b.link = link
            b.icon:SetTexture(icon or QUESTION)
            b.icon:SetDesaturated(false)
            b.name:SetText(name or L.UI_LOADING)
            b.name:SetTextColor(unpack(QualityColor(quality)))
            b.sub:SetText(level and (slotText .. "   ·   " .. L.UI_ILVL:format(level)) or slotText)
        else
            b.icon:SetTexture(EmptyIcon(b.slot))
            b.icon:SetDesaturated(true)
            b.name:SetText(L.UI_EMPTY_SLOT)
            b.name:SetTextColor(unpack(C.dim))
            b.sub:SetText(slotText)
        end
        local v = Sheet.verified and Sheet.verified.slots[b.slot]
        if v == true then
            b.check:SetText(L.UI_SAME)
            b.check:SetTextColor(unpack(C.good))
        elseif v == false then
            b.check:SetText(L.UI_DIFFERENT)
            b.check:SetTextColor(unpack(C.bad))
        else
            b.check:SetText("")
        end
    end
end

-- Item info arrives a moment after it is asked for.
NS.On("GET_ITEM_INFO_RECEIVED", function()
    if Main.IsShown() and Main.current == "sheet" then NS.Debounce("sheetitems", 0.3, Main.Refresh) end
end)

-- ---------------------------------------------------------------------------------------
-- Verify: inspect the member (target, mouseover, party or raid) and compare item ids.

local function FindUnit(name)
    local units = { "target", "mouseover", "focus" }
    for i = 1, 4 do units[#units + 1] = "party" .. i end
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
    for _, unit in ipairs(units) do
        if UnitExists(unit) and UnitIsPlayer(unit) then
            local uname, urealm = NS.Try(UnitName, unit)
            if type(uname) == "string" and not NS.IsSecret(uname) then
                -- UnitName gives the surname apart, where other versions put the realm, and
                -- leaves it out when it is the same as ours
                if type(urealm) == "string" and urealm ~= "" and not NS.IsSecret(urealm) then
                    uname = uname .. " " .. urealm
                elseif NS.PlayerName():find(" ", 1, true) then
                    uname = uname .. NS.PlayerName():match("( .+)$")
                end
                if NS.SameName(uname, name) then return unit end
            end
        end
    end
end

local inspecting
function Sheet.Verify()
    local g, key, m = Member()
    if not key or not m.profile then return end
    local unit = FindUnit(key)
    if not unit then return Say(L.UI_VERIFY_NOUNIT:format(key), C.warn) end
    if CanInspect and not CanInspect(unit) then return Say(L.UI_VERIFY_FAR:format(key), C.warn) end
    if not NotifyInspect then return Say(L.UI_VERIFY_FAR:format(key), C.warn) end
    inspecting = { unit = unit, name = key, guid = UnitGUID(unit), id = Sheet.id, started = GetTime() }
    NotifyInspect(unit)
    Say(L.UI_VERIFY_WAIT, C.dim)
    C_Timer.After(6, function()
        if inspecting and inspecting.started and GetTime() - inspecting.started >= 5.9 then
            inspecting = nil
            if ClearInspectPlayer then ClearInspectPlayer() end
            Say(L.UI_VERIFY_TIMEOUT, C.warn)
        end
    end)
end

NS.On("INSPECT_READY", function(guid)
    local job = inspecting
    if not job or (guid and job.guid and guid ~= job.guid) then return end
    inspecting = nil
    local g = NS.char.managed[job.id]
    local key = g and NS.FindKey(g.members, job.name)
    local m = key and g.members[key]
    if not m or not m.profile then return end
    local p = Profile.Decode(m.profile)
    local result = { slots = {} }
    local same, total, diff = 0, 0, {}
    for _, slot in ipairs(Profile.SLOTS) do
        local real = NS.Try(GetInventoryItemID, job.unit, slot)
        if NS.IsSecret(real) then real = nil end
        local sent = p.gear[slot] and Profile.ItemId(p.gear[slot])
        if real or sent then
            total = total + 1
            local ok = real == sent
            result.slots[slot] = ok
            if ok then same = same + 1 else diff[#diff + 1] = L.SLOT[slot] or ("#" .. slot) end
        end
    end
    if ClearInspectPlayer then ClearInspectPlayer() end
    if Sheet.id == job.id and NS.SameName(Sheet.name, job.name) then
        Sheet.verified = result
        if #diff == 0 then
            Say(L.UI_VERIFY_OK:format(same, total), C.good)
        else
            Say(L.UI_VERIFY_DIFF:format(same, total, table.concat(diff, ", ")), C.warn)
        end
        Main.Refresh()
    end
end)
