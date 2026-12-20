-- mgame.lua: the parts of WoW Forever that Guild Muster Forever reads, for one pretend player.
-- `client` comes from Python: name, locale, class, race, level, ilvl, gear, profs, and
-- functions route(prefix, text, channel, target), roster(), isGuild(name).
local client = ...

SIM.errors = {}
SIM.chat = {}
function geterrorhandler() return function(err) table.insert(SIM.errors, tostring(err)) end end
function time(t) if t then return os.time(t) end return 1766052000 + math.floor(SIM.time) end
function date(fmt, t) return os.date(fmt or "%c", t or time()) end
function GetLocale() return client.locale end
function InCombatLockdown() return client.combat == true end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
UISpecialFrames = {}
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) table.insert(SIM.chat, (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end }
SIM.chatFilters = {}
function ChatFrame_AddMessageEventFilter(event, fn) table.insert(SIM.chatFilters, { event, fn }) end
-- a system line from the game, through the AddOns' chat filters
function SIM.system(msg)
    for _, f in ipairs(SIM.chatFilters) do
        if f[1] == "CHAT_MSG_SYSTEM" and f[2](nil, "CHAT_MSG_SYSTEM", msg) then return end
    end
    table.insert(SIM.chat, msg)
end
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8,
         NotInGuild = 10, AddOnMessageLockdown = 11, TargetOffline = 12 } }
C_AddOns = { GetAddOnMetadata = function(_, key) if key == "Version" then return client.version end end }

LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", PRIEST = "Priest", MAGE = "Mage", DRUID = "Druid",
    PALADIN = "Paladin", ROGUE = "Rogue", SHAMAN = "Shaman", HUNTER = "Hunter", WARLOCK = "Warlock" }
if client.locale == "esMX" then
    LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Guerrero", PRIEST = "Sacerdote", MAGE = "Mago", DRUID = "Druida",
        PALADIN = "Paladín", ROGUE = "Pícaro", SHAMAN = "Chamán", HUNTER = "Cazador", WARLOCK = "Brujo" }
end
RAID_CLASS_COLORS = {
    WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, PRIEST = { r = 1, g = 1, b = 1 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 },
    DRUID = { r = 1, g = 0.49, b = 0.04 }, PALADIN = { r = 0.96, g = 0.55, b = 0.73 }, ROGUE = { r = 1, g = 0.96, b = 0.41 },
    SHAMAN = { r = 0, g = 0.44, b = 0.87 }, HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, WARLOCK = { r = 0.53, g = 0.53, b = 0.93 },
}
ITEM_QUALITY_COLORS = {
    [0] = { r = 0.62, g = 0.62, b = 0.62 }, [1] = { r = 1, g = 1, b = 1 }, [2] = { r = 0.12, g = 1, b = 0 },
    [3] = { r = 0, g = 0.44, b = 0.87 }, [4] = { r = 0.64, g = 0.21, b = 0.93 }, [5] = { r = 1, g = 0.5, b = 0 },
}
local RACES = { [1] = { "Human", "Human" }, [2] = { "Orc", "Orc" }, [4] = { "NightElf", "Night Elf" },
                [6] = { "Tauren", "Tauren" }, [5] = { "Scourge", "Undead" } }
C_CreatureInfo = { GetRaceInfo = function(id)
    local r = RACES[id]
    if r then return { clientFileString = r[1], raceName = r[2] } end
end }

-- the player
function UnitName(unit)
    if unit == "player" then return client.name end
    if unit == "target" and client.target then
        -- like the game: the surname comes apart (where the realm goes), and only when it is not ours
        local r = client.targetRealm
        if r == client.realm then r = nil end
        return client.target, r
    end
end
function UnitExists(unit) return unit == "player" or (unit == "target" and client.target ~= nil) end
function UnitIsPlayer() return true end
function UnitGUID(unit) local n = UnitName(unit) return n and ("Player-1-" .. n) end
function UnitClass() return LOCALIZED_CLASS_NAMES_MALE[client.class], client.class, 1 end
function UnitRace() return client.race, client.race, 1 end
function UnitLevel() return client.level end
function IsInGuild() return true end
function GetGuildInfo() return "Corazon de Dragon" end
function Ambiguate(name) return name end -- worst case: the game leaves the realm on
-- In game (1.2.2 log) both realm functions give "" and only UnitFullName knows the realm.
function GetRealmName() return "" end
function GetNormalizedRealmName() return "" end
function UnitFullName(unit) if unit == "player" then return client.name, client.realm end end
function GetAverageItemLevel() return client.ilvl + 0.4, client.ilvl + 0.2 end
function GetInventoryItemLink(unit, slot)
    local s = client.gear[slot]
    if not s then return nil end
    return "|cffa335ee|Hitem:" .. s .. "|h[x]|h|r"
end
function GetInventorySlotInfo(name) return 1, "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. name end

-- inspecting someone else: Python fills client.targetGear (slot -> item id)
function CanInspect(unit) return unit == "target" and client.target ~= nil end
function NotifyInspect(unit)
    local guid = UnitGUID(unit)
    C_Timer.After(0.4, function() SIM.fire("INSPECT_READY", guid) end)
end
function ClearInspectPlayer() client.inspectCleared = true end
function GetInventoryItemID(unit, slot)
    if unit == "target" and client.targetGear then return client.targetGear[slot] end
end
function HandleModifiedItemClick(link) client.linked = link return true end

-- items: id -> name, quality, item level
ITEMS = {
    [19019] = { "Thunderfury, Blessed Blade of the Windseeker", 5, 80 },
    [18404] = { "Onyxia Tooth Pendant", 4, 74 }, [19695] = { "Mantle of the Bear", 3, 61 },
    [16966] = { "Breastplate of Wrath", 4, 76 }, [17076] = { "Bonereaver's Edge", 4, 77 },
    [17063] = { "Band of Accuria", 4, 78 }, [11815] = { "Hand of Justice", 3, 58 },
    [17102] = { "Cloak of the Shrouded Mists", 4, 74 }, [16962] = { "Legplates of Wrath", 4, 76 },
    [16965] = { "Sabatons of Wrath", 4, 76 }, [16921] = { "Halo of Transcendence", 4, 76 },
    [16923] = { "Robes of Transcendence", 4, 76 }, [18814] = { "Choker of the Fire Lord", 4, 78 },
    [19003] = { "Head of Nefarian", 4, 83 }, [18608] = { "Benediction", 5, 75 },
    [19140] = { "Cauterizing Band", 4, 71 }, [19950] = { "Zandalarian Hero Charm", 4, 68 },
}
local function ItemIdOf(s)
    s = tostring(s)
    return tonumber(s:match("item:(%-?%d+)") or s:match("^(%d+)$"))
end
C_Item = {
    GetItemInfo = function(s)
        local id = ItemIdOf(s)
        local it = ITEMS[id]
        if not it or client.slowItems then return nil end
        return it[1], "|cffa335ee|Hitem:" .. id .. "|h[" .. it[1] .. "]|h|r", it[2], it[3], 0, "Armor", "Plate", 1, "", "Interface\\Icons\\Item" .. id
    end,
    GetItemIconByID = function(id) return "Interface\\Icons\\Item" .. id end,
    GetDetailedItemLevelInfo = function(link) local it = ITEMS[ItemIdOf(link)] return it and it[3] end,
    RequestLoadItemDataByID = function() end,
}
C_SkillInfo = {
    GetSkillLineInfoByID = function(id)
        local r = client.profs[id]
        if r then return { skillID = id, name = "Skill" .. id, rank = r, maxRank = 300 } end
    end,
    GetNumSkillLines = function() return 0 end,
    GetSkillLineInfo = function() return nil end,
}

-- guild and hidden messages
function GetNumGuildMembers() return client.rosterCount() end
function GetGuildRosterInfo(i) return client.rosterInfo(i) end
C_GuildInfo = {
    GuildRoster = function() C_Timer.After(0.2, function() SIM.fire("GUILD_ROSTER_UPDATE") end) end,
    MemberExistsByName = function(name) return client.isGuild(name) end,
}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(p) client.prefix = p return 0 end,
    IsAddonMessagePrefixRegistered = function(p) return client.prefix == p end,
    InChatMessagingLockdown = function() return client.lockdown == true end,
    AreOutgoingAddonChatMessagesRestricted = function() return false end,
    SendAddonMessage = function(prefix, text, channel, target)
        assert(#text <= 255, "message too long: " .. #text)
        assert(not client.lockdown, "sent during lockdown")
        assert(#prefix <= 16, "prefix too long")
        return client.route(prefix, text, channel, target)
    end,
}

-- the minimap
Minimap = CreateFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
Minimap:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -20)
local disc = Minimap:CreateTexture(nil, "BACKGROUND")
disc:SetTexture("Interface\\Buttons\\WHITE8X8")
disc:SetVertexColor(0.2, 0.35, 0.25, 1)
disc:SetAllPoints(Minimap)

-- helpers for the test: find a visible button by its label, click it
function SIM.findButton(text, nth)
    local found = 0
    local hits = {}
    local function walk(f)
        if not f:IsVisible() then return end
        local label = rawget(f, "label") or (f._.kind == "Button" and rawget(f, "text"))
        local tip = rawget(f, "tooltipText") or rawget(f, "tip")
        if type(tip) == "string" and not (label and label._) then label = { _ = { text = tip } } end
        if label and label._ then
            local t = label._.text:gsub("|A[^|]*|a", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", "")
            if t == text or t:sub(1, #text + 2) == text .. "  " then hits[#hits + 1] = f end
        end
        for _, c in ipairs(f._.children) do walk(c) end
    end
    walk(UIParent)
    table.sort(hits, function(a, b)
        local _, _, _, ta = SIM.rect(a)
        local _, _, _, tb = SIM.rect(b)
        if ta ~= tb then return ta > tb end
        return SIM.rect(a) < SIM.rect(b)
    end)
    return hits[nth or 1], #hits
end
function SIM.click(text, nth, mouse)
    local b, n = SIM.findButton(text, nth)
    if not b then error("no visible button '" .. tostring(text) .. "'", 2) end
    if b._.disabled then return n end -- the game does not click a greyed-out button
    if not b._.scripts.OnClick and b._.scripts.OnMouseUp then
        SIM.fireScript(b, "OnMouseDown", mouse or "LeftButton")
        SIM.fireScript(b, "OnMouseUp", mouse or "LeftButton", true)
        return n
    end
    SIM.fireScript(b, "PreClick", mouse or "LeftButton")
    if b._.kind == "CheckButton" then b:SetChecked(not b:GetChecked()) end
    SIM.fireScript(b, "OnClick", mouse or "LeftButton")
    return n
end
-- every visible text, to check what a window says
function SIM.visibleText()
    local out = {}
    local function walk(f)
        if not f:IsVisible() then return end
        for _, r in ipairs(f._.regions) do
            if r._.kind == "FontString" and r._.shown and r._.text ~= "" then out[#out + 1] = r._.text end
        end
        if f._.kind == "EditBox" and f._.text ~= "" then out[#out + 1] = f._.text end
        for _, c in ipairs(f._.children) do walk(c) end
    end
    walk(UIParent)
    return table.concat(out, "\n")
end
