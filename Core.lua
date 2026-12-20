-- Guild Muster Forever: shared helpers, saved data, guild roster and the event frame.
local ADDON, NS = ...
local L = NS.L

NS.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "0.1.0"

function NS.Print(fmt, ...)
    local text = select("#", ...) > 0 and fmt:format(...) or fmt
    DEFAULT_CHAT_FRAME:AddMessage("|cff8fb8ffGuild Muster Forever|r: " .. text)
end

-- True when the value is one of the game's hidden ("secret") values.
function NS.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end

-- Step log ("trace"): what the player clicked, every hidden message in and out, and any
-- error. Saved in GuildMusterDB.trace, so it lands in WTF\Account\<account>\SavedVariables\GuildMusterForever.lua
-- when the game saves (logout, exit or /reload).
local TRACE_MAX = 4000
local early = {}
function NS.Trace(fmt, ...)
    local ok, text = pcall(function(...)
        return select("#", ...) > 0 and fmt:format(...) or fmt
    end, ...)
    if not ok then text = tostring(fmt) end
    local stamp = (date and date("%Y-%m-%d %H:%M:%S") or "?") .. string.format(" %.1f ", GetTime and GetTime() or 0)
    local line = stamp .. tostring(text):gsub("|", "!")
    local list = NS.db and NS.db.trace or early
    list[#list + 1] = line
    if #list > TRACE_MAX then
        local keep = {}
        for i = #list - TRACE_MAX + 500, #list do keep[#keep + 1] = list[i] end
        if NS.db then NS.db.trace = keep else early = keep end
    end
end

-- A bug in Guild Muster Forever: shown like any other Lua error (when the game shows them), written to the
-- step log, and it never stops the other handlers.
function NS.Error(err)
    NS.Trace("ERROR %s | %s", tostring(err), debugstack and debugstack(2, 8, 0) or "")
    local handler = geterrorhandler and geterrorhandler()
    if handler then pcall(handler, err) end
end

-- Calls fn safely and returns its results, or nil if it fails or does not exist.
function NS.Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil end
    return unpack(results, 2)
end

-- Names. In WoW Forever a character has a first name and a surname: "Kandros Blackcliff".
-- The game's API hands the surname over where other versions put the realm: hidden messages
-- and the guild roster read "Kandros Blackcliff", UnitName gives "Kandros" and UnitFullName
-- "Kandros", "Blackcliff", while GetRealmName gives "" (1.2.2 log; told by Alejandro, 1.2.3).
-- Two characters may share a first name ("Jindo Shadowblade", "Jindo Shadowmark"), so inside
-- the AddOn and on the wire a character is always "First Surname". A whisper goes to
-- "First-Surname", and once more to "First Surname" if the game says nobody has that name.

-- "First-Surname", "First Surname" or "First" -> first, surname (nil when none is given).
local function Split(name)
    local first, surname = name:match("^([^%-%s]+)[%-%s]+(.+)$")
    if first then return first, surname end
    return name, nil
end
NS.SplitName = Split

local ownSurname
local function OwnSurname()
    if ownSurname then return ownSurname end
    if UnitFullName then
        local _, surname = NS.Try(UnitFullName, "player")
        if type(surname) == "string" and surname ~= "" and not NS.IsSecret(surname) then ownSurname = surname end
    end
    return ownSurname
end

-- Our own guild message came back from "Kandros Blackcliff": that is our surname (only used
-- when UnitFullName did not tell).
function NS.LearnOwnSurname(sender)
    if OwnSurname() or type(sender) ~= "string" or NS.IsSecret(sender) then return end
    local first, surname = Split(sender)
    if surname and first:lower() == (UnitName("player") or ""):lower() then
        ownSurname = surname
        NS.Trace("own surname learned: %s", surname)
    end
end

-- This character's full name ("Kandros Blackcliff"), or the first name while the surname is unknown.
function NS.PlayerName()
    local first = UnitName("player")
    local surname = OwnSurname()
    if first and surname then return first .. " " .. surname end
    return first
end

NS.rosterFirst = {}  -- lower first name -> the one guild member with it (false when several)

-- Any spelling -> "First Surname". A bare first name is ours, or the only guildmate with it.
function NS.ShortName(name)
    if type(name) ~= "string" or NS.IsSecret(name) or name == "" then return name end
    local first, surname = Split(name)
    if surname then return first .. " " .. surname end
    if first:lower() == (UnitName("player") or ""):lower() then return NS.PlayerName() end
    local full = NS.rosterFirst[first:lower()]
    if full then return full end
    return first
end
NS.FullName = NS.ShortName

-- What two names are compared by.
function NS.NameKey(name)
    if type(name) ~= "string" or NS.IsSecret(name) then return name end
    return NS.ShortName(name):lower()
end

function NS.WireName(name) return NS.ShortName(name) end
function NS.EscName(name) return NS.Esc(NS.WireName(name or "")) end
function NS.UnescName(text) return NS.ShortName(NS.Unesc(text or "")) end

function NS.IsSelf(name)
    return type(name) == "string" and NS.NameKey(name) == (NS.NameKey(NS.PlayerName() or "") or "")
end

function NS.SameName(a, b)
    return type(a) == "string" and type(b) == "string" and NS.NameKey(a) == NS.NameKey(b)
end

-- Same name typed in any letter case finds the stored entry.
function NS.FindKey(tbl, name)
    if not name or name == "" then return nil end
    if tbl[name] then return name end
    for key in pairs(tbl) do
        if NS.SameName(key, name) then return key end
    end
end

-- Text typed by people travels escaped, so it can never break a message apart.
function NS.Esc(s)
    return (tostring(s or ""):gsub("[%%;=,~|:%.\n]", function(c) return ("%%%02X"):format(c:byte()) end))
end

function NS.Unesc(s)
    return (tostring(s or ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- "a=1;b=2" -> { a = "1", b = "2" }
function NS.Fields(text)
    local t = {}
    for key, value in (text or ""):gmatch("([^;=]+)=([^;]*)") do t[key] = value end
    return t
end

function NS.Age(seconds)
    seconds = math.max(0, seconds or 0)
    if seconds < 60 then return L.AGE_NOW end
    if seconds < 3600 then return L.AGE_MIN:format(math.floor(seconds / 60)) end
    if seconds < 86400 then return L.AGE_HOUR:format(math.floor(seconds / 3600)) end
    return L.AGE_DAY:format(math.floor(seconds / 86400))
end

-- Runs fn once, delay seconds after the last call with the same key.
local pending = {}
function NS.Debounce(key, delay, fn)
    pending[key] = (pending[key] or 0) + 1
    local ticket = pending[key]
    C_Timer.After(delay, function()
        if pending[key] == ticket then fn() end
    end)
end

local frame = CreateFrame("Frame")
NS.frame = frame
local handlers = {}

function NS.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then NS.Error(err) end
    end
end)

-- Guild roster: who is in the guild and who is online right now, by full name.
NS.online = {}    -- name key -> true / false
NS.members = {}   -- name key -> "First Surname"
local rosterLoaded = false
local rosterLogged = false

function NS.RequestRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then NS.Try(C_GuildInfo.GuildRoster)
    elseif GuildRoster then NS.Try(GuildRoster) end
end

local function ReadRoster()
    local count = GetNumGuildMembers and NS.Try(GetNumGuildMembers)
    if type(count) ~= "number" or count == 0 or not GetGuildRosterInfo then return end
    local wasOnline = NS.online
    local online, members, firsts, sample = {}, {}, {}, {}
    for i = 1, count do
        local name, _, _, _, _, _, _, _, isOnline = NS.Try(GetGuildRosterInfo, i)
        if type(name) == "string" and not NS.IsSecret(name) then
            local first, surname = Split(name)
            local full = surname and (first .. " " .. surname) or first
            local key = full:lower()
            members[key] = full
            online[key] = isOnline and true or false
            local f = first:lower()
            if firsts[f] == nil then firsts[f] = full elseif firsts[f] ~= full then firsts[f] = false end
            if isOnline and #sample < 6 then sample[#sample + 1] = name end
        end
    end
    local rosterFirst = {}
    for f, full in pairs(firsts) do if full then rosterFirst[f] = full end end
    NS.online, NS.members, NS.rosterFirst, rosterLoaded = online, members, rosterFirst, true
    NS.rosterTime = GetTime()
    if not rosterLogged then
        rosterLogged = true
        NS.Trace("roster %d, online e.g. %s", count, table.concat(sample, ", "))
    end
    if NS.OnRosterOnline then
        for key, isOnline in pairs(online) do
            if isOnline and wasOnline[key] ~= true then NS.OnRosterOnline(members[key]) end
        end
    end
end

-- true / false when the roster knows, nil when it cannot tell (or its copy is old).
local ROSTER_FRESH = 120
function NS.IsOnline(name)
    if NS.IsSelf(name) then return true end
    if not NS.rosterTime or GetTime() - NS.rosterTime > ROSTER_FRESH then return nil end
    return NS.online[NS.NameKey(name)]
end

-- Is this character a member of our guild? Ourselves always counts.
function NS.IsGuildMember(name)
    if NS.IsSelf(name) then return true end
    if not (IsInGuild and IsInGuild()) then return false end
    if rosterLoaded then
        if NS.members[NS.NameKey(name)] then return true end
        -- the roster may be a little old: ask the game before saying no
        if C_GuildInfo and C_GuildInfo.MemberExistsByName then
            local first, surname = Split(name)
            for _, n in ipairs({ name, surname and (first .. "-" .. surname) or first }) do
                if NS.Try(C_GuildInfo.MemberExistsByName, n) == true then return true end
            end
        end
        return false
    end
    return true -- The game cannot tell us yet; do not block.
end

-- Where a whisper goes: "First-Surname" (Comm tries "First Surname" if the game says no one).
function NS.WhisperName(name)
    if type(name) ~= "string" or NS.IsSecret(name) then return name end
    local first, surname = Split(NS.ShortName(name))
    if surname then return first .. "-" .. surname end
    return first
end

NS.On("GUILD_ROSTER_UPDATE", ReadRoster)

NS.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    GuildMusterDB = GuildMusterDB or {}
    NS.db = GuildMusterDB
    GuildMusterDB.trace = GuildMusterDB.trace or {}
    for _, line in ipairs(early) do table.insert(GuildMusterDB.trace, line) end
    early = {}
    GuildMusterDB.received = nil -- phase 0 test data, no longer used
    GuildMusterDB.minimap = GuildMusterDB.minimap or { angle = 200 }
    GuildMusterCharDB = GuildMusterCharDB or {}
    local c = GuildMusterCharDB
    -- groups this character leads or helps to run (0.1.0 called them "owned")
    c.managed = c.managed or c.owned or {}
    c.owned = nil
    for _, g in pairs(c.managed) do
        g.leader = g.leader or NS.PlayerName()
        g.admins = g.admins or {}
        g.members = g.members or {}
        g.requests = g.requests or {}
    end
    c.known = c.known or {}     -- groups seen in the guild
    c.joined = c.joined or {}   -- groups this character asked to join or is in
    c.outbox = c.outbox or {}   -- messages waiting for someone to come online
    if c.auto == nil then c.auto = true end
    NS.char = c
end)

NS.On("PLAYER_LOGIN", function()
    NS.Trace("==== login %s, Guild Muster Forever %s, locale %s, guild %s, level %s", tostring(NS.PlayerName()), NS.VERSION,
        tostring(GetLocale and GetLocale()), tostring(IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")),
        tostring(UnitLevel and UnitLevel("player")))
    NS.Trace("full name %s (realm %s, normalized %s, UnitFullName %s)", tostring(NS.PlayerName()),
        tostring(NS.Try(GetRealmName)), tostring(NS.Try(GetNormalizedRealmName)),
        tostring(UnitFullName and select(2, NS.Try(UnitFullName, "player"))))
    NS.RequestRoster()
    C_Timer.After(2, ReadRoster)
    -- Keep the online list fresh (the game itself limits how often it answers).
    C_Timer.NewTicker(60, function()
        if IsInGuild and IsInGuild() then NS.RequestRoster() end
    end)
end)
