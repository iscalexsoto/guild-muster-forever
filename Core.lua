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

-- Names. WoW Forever hands hidden messages over as "Kandros Blackcliff" (name, space, realm),
-- the guild roster has its own form, and a guild mixes characters from several realms
-- (found in game, 1.2.1). The realm strings do not always agree between those sources (in
-- 1.2.1 GetNormalizedRealmName did not match the sender's realm), so since 1.2.2 a character
-- is identified by its name alone; the realm is kept only for display and to whisper. Inside
-- the AddOn a name is "Name" (our realm) or "Name-Realm"; on the wire it carries a realm.
local function Squash(realm) return (realm:gsub("[%s%-]", "")) end
local function Key(realm) return (Squash(realm):gsub("'", "")):lower() end

local aliases = {}     -- every spelling of our own realm seen so far
local echoRealm        -- our realm as the others see it (learned from our own guild echo)
local function AddAlias(realm)
    if type(realm) == "string" and realm ~= "" and not NS.IsSecret(realm) then aliases[Key(realm)] = true end
end
local aliasesLoaded = false
local function LoadAliases()
    if aliasesLoaded then return end
    aliasesLoaded = true
    AddAlias(NS.Try(GetRealmName))
    AddAlias(NS.Try(GetNormalizedRealmName))
    if UnitFullName then AddAlias(select(2, NS.Try(UnitFullName, "player"))) end
end

-- "Name-Realm", "Name Realm" or "Name" -> name, realm (nil when none is given).
local function Split(name)
    local n, r = name:match("^([^%-%s]+)[%-%s]+(.+)$")
    if n then return n, Squash(r) end
    return name, nil
end
NS.SplitName = Split

local function IsOwnRealm(realm)
    LoadAliases()
    return aliases[Key(realm)] == true
end

-- Our own guild message came back from "Kandros Blackcliff": that is our realm.
function NS.LearnOwnRealm(sender)
    if type(sender) ~= "string" or NS.IsSecret(sender) then return end
    local n, r = Split(sender)
    if r and n:lower() == (NS.PlayerName() or ""):lower() then
        LoadAliases()
        if not aliases[Key(r)] then NS.Trace("own realm also spelled %s", r) end
        AddAlias(r)
        echoRealm = r
    end
end

function NS.ShortName(name)
    if type(name) ~= "string" or NS.IsSecret(name) or name == "" then return name end
    local n, r = Split(name)
    if not r or IsOwnRealm(r) then return n end
    return n .. "-" .. r
end

-- Just the character name, lower case: what two names are compared by.
function NS.NamePart(name)
    if type(name) ~= "string" or NS.IsSecret(name) then return name end
    return (Split(name)):lower()
end

-- In game GetRealmName and GetNormalizedRealmName give "" and only UnitFullName has it (1.2.2 log).
local function WireRealm()
    if echoRealm then return echoRealm end
    local candidates = { NS.Try(GetRealmName), NS.Try(GetNormalizedRealmName) }
    if UnitFullName then table.insert(candidates, 1, (select(2, NS.Try(UnitFullName, "player")))) end
    for _, realm in ipairs(candidates) do
        if type(realm) == "string" and realm ~= "" and not NS.IsSecret(realm) then return Squash(realm) end
    end
end

-- The form that travels: "Name-Realm" (our own names get our realm).
function NS.WireName(name)
    if type(name) ~= "string" or name == "" or NS.IsSecret(name) then return name end
    local n, r = Split(name)
    if r and not IsOwnRealm(r) then return n .. "-" .. r end
    r = WireRealm()
    return r and (n .. "-" .. r) or n
end

function NS.EscName(name) return NS.Esc(NS.WireName(name or "")) end
function NS.UnescName(text) return NS.ShortName(NS.Unesc(text or "")) end

function NS.PlayerName()
    return (UnitName("player"))
end

function NS.IsSelf(name)
    return type(name) == "string" and NS.NamePart(name) == (NS.PlayerName() or ""):lower()
end

function NS.SameName(a, b)
    return type(a) == "string" and type(b) == "string" and NS.NamePart(a) == NS.NamePart(b)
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

-- Guild roster: who is in the guild and who is online right now, by character name.
NS.online = {}    -- name part -> true / false
NS.members = {}   -- name part -> the roster's own spelling ("Farath-Coronel"), good to whisper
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
    local online, members, sample = {}, {}, {}
    for i = 1, count do
        local name, _, _, _, _, _, _, _, isOnline = NS.Try(GetGuildRosterInfo, i)
        if type(name) == "string" and not NS.IsSecret(name) then
            local part = NS.NamePart(name)
            members[part] = name
            online[part] = isOnline and true or false
            if NS.IsSelf(name) then
                local _, r = NS.SplitName(name)
                if r then AddAlias(r) end
            end
            if isOnline and #sample < 6 then sample[#sample + 1] = name end
        end
    end
    NS.online, NS.members, rosterLoaded = online, members, true
    NS.rosterTime = GetTime()
    if not rosterLogged then
        rosterLogged = true
        NS.Trace("roster %d, online e.g. %s", count, table.concat(sample, ", "))
    end
    if NS.OnRosterOnline then
        for part, isOnline in pairs(online) do
            if isOnline and wasOnline[part] ~= true then NS.OnRosterOnline(members[part]) end
        end
    end
end

-- true / false when the roster knows, nil when it cannot tell (or its copy is old).
local ROSTER_FRESH = 120
function NS.IsOnline(name)
    if NS.IsSelf(name) then return true end
    if not NS.rosterTime or GetTime() - NS.rosterTime > ROSTER_FRESH then return nil end
    return NS.online[NS.NamePart(name)]
end

-- Is this character a member of our guild? Ourselves always counts.
function NS.IsGuildMember(name)
    if NS.IsSelf(name) then return true end
    if not (IsInGuild and IsInGuild()) then return false end
    if rosterLoaded then
        if NS.members[NS.NamePart(name)] then return true end
        -- the roster may be a little old: ask the game before saying no
        if C_GuildInfo and C_GuildInfo.MemberExistsByName then
            for _, n in ipairs({ name, NS.ShortName(name), (NS.SplitName(name)) }) do
                if NS.Try(C_GuildInfo.MemberExistsByName, n) == true then return true end
            end
        end
        return false
    end
    return true -- The game cannot tell us yet; do not block.
end

-- Where a whisper must go: our realm by bare name, another realm as "Name-Realm". In game the
-- roster and senders read "Name Realm" (1.2.2 log); squashing that to "NameRealm" reached
-- nobody. If the game answers "no player named", Comm tries "Name Realm" once.
function NS.WhisperName(name)
    if type(name) ~= "string" or NS.IsSecret(name) then return name end
    if NS.IsSelf(name) then return NS.PlayerName() end
    local short = NS.ShortName(name)
    if not short:find("-", 1, true) then
        -- a bare name: the roster knows the realm
        local roster = NS.members[NS.NamePart(name)]
        if roster then short = NS.ShortName(roster) end
    end
    return short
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
        g.leader = g.leader or UnitName("player")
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
    NS.Trace("realm %s, normalized %s, full %s", tostring(NS.Try(GetRealmName)), tostring(NS.Try(GetNormalizedRealmName)),
        tostring(UnitFullName and select(2, NS.Try(UnitFullName, "player"))))
    NS.RequestRoster()
    C_Timer.After(2, ReadRoster)
    -- Keep the online list fresh (the game itself limits how often it answers).
    C_Timer.NewTicker(60, function()
        if IsInGuild and IsInGuild() then NS.RequestRoster() end
    end)
end)
