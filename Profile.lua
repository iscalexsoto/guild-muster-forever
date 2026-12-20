-- Guild Muster Forever: reads this character's own data (the "ficha") and turns it into short text and back.
-- Only numbers travel: item id, enchant, gems, suffix... The receiver rebuilds the item from them.
local _, NS = ...
local L = NS.L

local Profile = {}
NS.Profile = Profile

-- 17 gear slots: no shirt (4) and no tabard (19).
Profile.SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

-- Profession skill lines (primary, then secondary).
Profile.PROFESSIONS = {
    171, 164, 333, 202, 182, 773, 755, 165, 186, 393, 197, -- Alchemy ... Tailoring
    185, 129, 356,                                         -- Cooking, First Aid, Fishing
}
local IS_PROFESSION = {}
for _, id in ipairs(Profile.PROFESSIONS) do IS_PROFESSION[id] = true end

-- "|cff...|Hitem:19019:1900:0:0:0:0:0:...|h[Name]|h|r" -> "19019:1900" (zeros emptied, tail trimmed)
function Profile.CompactItem(link)
    if type(link) ~= "string" or NS.IsSecret(link) then return nil end
    local s = link:match("|Hitem:([%-%d:]+)|h") or link:match("^item:([%-%d:]+)$")
    if not s then return nil end
    local fields = {}
    for field in (s .. ":"):gmatch("([^:]*):") do
        fields[#fields + 1] = (field == "0") and "" or field
    end
    while #fields > 1 and fields[#fields] == "" do fields[#fields] = nil end
    return table.concat(fields, ":")
end

function Profile.ItemString(compact)
    return "item:" .. compact
end

function Profile.ItemId(compact)
    return tonumber(compact:match("^(%-?%d+)"))
end

local function ReadProfessions()
    local found, list = {}, {}
    local function add(id, rank, maxRank)
        if found[id] or not rank or rank <= 0 then return end
        found[id] = true
        list[#list + 1] = { id = id, rank = rank, max = maxRank or 0 }
    end
    local byId = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if byId then
        for _, id in ipairs(Profile.PROFESSIONS) do
            local info = NS.Try(byId, id)
            if type(info) == "table" and not NS.IsSecret(info.rank) then
                add(id, info.rank, info.maxRank)
            end
        end
    end
    -- Second way: walk the skill list (only reaches lines under expanded headers).
    local count = C_SkillInfo and C_SkillInfo.GetNumSkillLines and NS.Try(C_SkillInfo.GetNumSkillLines)
    if count and not NS.IsSecret(count) then
        for i = 1, count do
            local info = NS.Try(C_SkillInfo.GetSkillLineInfo, i)
            if type(info) == "table" and IS_PROFESSION[info.skillID] and not NS.IsSecret(info.rank) then
                add(info.skillID, info.rank, info.maxRank)
            end
        end
    end
    return list
end

local function ReadItemLevel()
    if not GetAverageItemLevel then return nil end
    local avg, equipped = NS.Try(GetAverageItemLevel)
    local value = equipped or avg
    if type(value) ~= "number" or NS.IsSecret(value) then return nil end
    return math.floor(value)
end

-- This character's average item level (equipped), or nil when the game does not say.
Profile.ItemLevel = ReadItemLevel

-- Reads this character. Returns a table.
function Profile.ReadSelf()
    local _, classFile = UnitClass("player")
    local _, raceFile = UnitRace("player")
    local p = {
        class = classFile, race = raceFile, level = UnitLevel("player"),
        ilvl = ReadItemLevel(), profs = ReadProfessions(), gear = {},
    }
    for _, slot in ipairs(Profile.SLOTS) do
        local link = NS.Try(GetInventoryItemLink, "player", slot)
        p.gear[slot] = Profile.CompactItem(link)
    end
    return p
end

function Profile.CountGear(p)
    local n = 0
    for _, compact in pairs(p.gear or {}) do
        if compact then n = n + 1 end
    end
    return n
end

-- Table -> "c=WARRIOR;r=Human;l=60;i=63;p=164.300.300,186.275.300;g1=19019:1900;..."
function Profile.Encode(p)
    local out = {
        "c=" .. (p.class or ""), "r=" .. (p.race or ""), "l=" .. (p.level or 0),
        "i=" .. (p.ilvl or ""),
    }
    local profs = {}
    for _, pr in ipairs(p.profs or {}) do
        profs[#profs + 1] = pr.id .. "." .. pr.rank .. "." .. pr.max
    end
    out[#out + 1] = "p=" .. table.concat(profs, ",")
    for _, slot in ipairs(Profile.SLOTS) do
        if p.gear[slot] then out[#out + 1] = "g" .. slot .. "=" .. p.gear[slot] end
    end
    return table.concat(out, ";")
end

function Profile.Decode(text)
    local p = { gear = {}, profs = {} }
    for key, value in text:gmatch("([^;=]+)=([^;]*)") do
        if key == "c" then p.class = value
        elseif key == "r" then p.race = value
        elseif key == "l" then p.level = tonumber(value) or 0
        elseif key == "i" then p.ilvl = tonumber(value)
        elseif key == "p" then
            for id, rank, max in value:gmatch("(%d+)%.(%d+)%.(%d+)") do
                p.profs[#p.profs + 1] = { id = tonumber(id), rank = tonumber(rank), max = tonumber(max) }
            end
        else
            local slot = tonumber(key:match("^g(%d+)$"))
            if slot and value:match("^[%-%d:]+$") then p.gear[slot] = value end
        end
    end
    return p
end

-- Localized names for showing a profile.
function Profile.ClassName(classFile)
    local name = classFile and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]
    return name or classFile or "?"
end

function Profile.RaceName(raceFile)
    if raceFile and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
        for id = 1, 100 do
            local info = NS.Try(C_CreatureInfo.GetRaceInfo, id)
            if info and info.clientFileString == raceFile then return info.raceName end
        end
    end
    return raceFile or "?"
end

function Profile.ProfessionText(p)
    local parts = {}
    for _, pr in ipairs(p.profs or {}) do
        local name
        local info = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and NS.Try(C_SkillInfo.GetSkillLineInfoByID, pr.id)
        if type(info) == "table" and type(info.name) == "string" and not NS.IsSecret(info.name) then name = info.name end
        if not name and C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName then
            name = NS.Try(C_TradeSkillUI.GetTradeSkillDisplayName, pr.id)
        end
        parts[#parts + 1] = ("%s %d/%d"):format(name or L.PROF[pr.id] or ("#" .. pr.id), pr.rank, pr.max)
    end
    return table.concat(parts, ", ")
end

-- Clickable item link rebuilt from the short text, or nil while the game loads the item.
function Profile.ItemLink(compact)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _, link = NS.Try(getInfo, Profile.ItemString(compact))
    if link then return link end
    local id = Profile.ItemId(compact)
    if id and C_Item and C_Item.RequestLoadItemDataByID then NS.Try(C_Item.RequestLoadItemDataByID, id) end
    return nil
end
