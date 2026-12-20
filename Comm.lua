-- Guild Muster Forever: hidden addon messages. Splits long data into pieces, keeps a queue that respects
-- the game's limits (throttle, boss/M+/PvP lockdown) and joins the pieces again on arrival.
--
-- Every piece looks like: 1~K~ID~i~n~data
--   1    protocol version
--   K    kind of message (one letter)
--   ID   4-letter id shared by all pieces of one message
--   i/n  piece number and total pieces
local ADDON, NS = ...
local L = NS.L

local Comm = {}
NS.Comm = Comm

Comm.PREFIX = "GuildMuster"
Comm.PROTOCOL = "1"
local MAX_LEN = 255
local HEADER_RESERVE = 20       -- room for "1~K~ID~i~n~" with up to 3-digit counts
local CHUNK = MAX_LEN - HEADER_RESERVE
local BUCKET_MAX, BUCKET_REGEN = 10, 1   -- the game's documented allowance per prefix
local TICK = 0.2
local PARTIAL_TIMEOUT = 120     -- seconds to keep an incomplete message

local queue = {}
Comm.recentWhisper = {}
local recentItems = {}   -- whispers sent in the last seconds, to try again under another spelling
local recentGuild = {}   -- guild texts we sent, to recognise our own echo
local tokens = BUCKET_MAX
local handlers = {}
local partial = {}

local RESULT = (Enum and Enum.SendAddonMessageResult) or {}
local R_SUCCESS   = RESULT.Success or 0
local R_THROTTLE  = RESULT.AddonMessageThrottle or 3
local R_CHTHROT   = RESULT.ChannelThrottle or 8
local R_NOTGUILD  = RESULT.NotInGuild or 10
local R_LOCKDOWN  = RESULT.AddOnMessageLockdown or 11
local R_OFFLINE   = RESULT.TargetOffline or 12

function Comm.On(kind, fn) handlers[kind] = fn end

function Comm.InLockdown()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        return NS.Try(C_ChatInfo.InChatMessagingLockdown) == true
    end
    return false
end

function Comm.QueueSize() return #queue end

local function NewId()
    local chars = "0123456789abcdefghijklmnopqrstuvwxyz"
    local id = {}
    for i = 1, 4 do
        local n = math.random(1, #chars)
        id[i] = chars:sub(n, n)
    end
    return table.concat(id)
end

local function Split(data)
    local parts = {}
    if data == "" then return { "" } end
    for i = 1, #data, CHUNK do
        parts[#parts + 1] = data:sub(i, i + CHUNK - 1)
    end
    return parts
end

-- Number of pieces some data needs, without sending it.
function Comm.CountParts(data) return #Split(data) end

-- Queues a message. channel is "GUILD" or "WHISPER" (target = character name).
-- onFail(reason, code) is called once if the game refuses it for good.
local function Short(text)
    text = tostring(text or "")
    if #text > 140 then return text:sub(1, 140) .. "...(" .. #text .. ")" end
    return text
end

function Comm.Send(kind, data, channel, target, onFail)
    -- To ourselves: handled here at once, never sent over the network.
    if channel == "WHISPER" and target and NS.IsSelf(target) then
        NS.Trace("self %s: %s", kind, Short(data))
        C_Timer.After(0.05, function()
            local fn = handlers[kind]
            if fn then
                local ok, err = pcall(fn, NS.PlayerName(), data or "", "WHISPER", 1)
                if not ok then NS.Error(err) end
            end
        end)
        return 1
    end
    if channel == "WHISPER" and target then target = NS.WhisperName(target) end
    NS.Trace("out %s %s %s: %s", channel, tostring(target or ""), kind, Short(data))
    local parts = Split(data or "")
    local id = NewId()
    local failed = false
    local function fail(reason, code)
        if failed then return end
        failed = true
        for i = #queue, 1, -1 do
            if queue[i].id == id then table.remove(queue, i) end
        end
        if onFail then onFail(reason, code) end
    end
    for i, piece in ipairs(parts) do
        queue[#queue + 1] = {
            id = id, channel = channel, target = target, fail = fail,
            text = table.concat({ Comm.PROTOCOL, kind, id, i, #parts, piece }, "~"),
        }
    end
    return #parts
end

local function Reason(result)
    if result == R_OFFLINE then return L.ERR_TARGET_OFFLINE end
    if result == R_NOTGUILD then return L.ERR_NOT_IN_GUILD end
    return L.ERR_GENERAL:format(tostring(result))
end

local function RawSend(item)
    local fn = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    local ok, result = pcall(fn, Comm.PREFIX, item.text, item.channel, item.target)
    if not ok then return "error", tostring(result), nil end
    if result == nil or result == true or result == R_SUCCESS then return "sent" end
    if result == false then return "retry" end
    if result == R_THROTTLE or result == R_CHTHROT or result == R_LOCKDOWN then return "retry" end
    return "error", Reason(result), result
end

local function Pump()
    tokens = math.min(BUCKET_MAX, tokens + BUCKET_REGEN * TICK)
    local now = GetTime()
    for key, p in pairs(partial) do
        if now - p.time > PARTIAL_TIMEOUT then partial[key] = nil end
    end
    for text, t in pairs(recentGuild) do
        if now - t > 30 then recentGuild[text] = nil end
    end
    if #queue == 0 or Comm.InLockdown() then return end
    while #queue > 0 and tokens >= 1 do
        local item = queue[1]
        local status, reason, code = RawSend(item)
        if status == "retry" then return end
        tokens = tokens - 1
        table.remove(queue, 1)
        if NS.db and NS.db.log then
            NS.Print(L.LOG_OUT, item.channel, item.target or "", item.text)
        end
        if item.channel == "GUILD" then recentGuild[item.text] = GetTime() end
        if item.channel == "WHISPER" then
            Comm.recentWhisper[(item.target or ""):lower()] = GetTime()
            recentItems[#recentItems + 1] = { item = item, time = GetTime() }
            while #recentItems > 40 do table.remove(recentItems, 1) end
        end
        if status == "error" then
            NS.Trace("send failed %s %s: %s (%s)", item.channel, tostring(item.target or ""), tostring(reason), tostring(code))
            item.fail(reason, code)
        end
    end
end

C_Timer.NewTicker(TICK, Pump)

local function OnAddonMessage(prefix, text, channel, sender)
    if prefix ~= Comm.PREFIX then return end
    if NS.IsSecret(text) or NS.IsSecret(sender) then return end
    if channel == "GUILD" and recentGuild[text] and GetTime() - recentGuild[text] < 10 then NS.LearnOwnSurname(sender) end
    sender = NS.ShortName(sender) -- "Name" for our realm, "Name-Realm" for another
    if NS.db and NS.db.log then NS.Print(L.LOG_IN, channel, sender, text) end
    local proto, kind, id, i, n, piece = text:match("^(%d+)~(%a)~(%w+)~(%d+)~(%d+)~(.*)$")
    if proto ~= Comm.PROTOCOL then return end
    if not NS.IsGuildMember(sender) then
        NS.Trace("ignored (not in guild) %s %s", tostring(sender), kind)
        if NS.db and NS.db.log then NS.Print(L.RECV_IGNORED, sender) end
        return
    end
    i, n = tonumber(i), tonumber(n)
    local data
    if n == 1 then
        data = piece
    else
        local key = sender .. "/" .. id
        local p = partial[key] or { time = GetTime(), parts = {}, count = 0 }
        partial[key] = p
        if not p.parts[i] then
            p.parts[i] = piece
            p.count = p.count + 1
        end
        if p.count < n then return end
        partial[key] = nil
        data = table.concat(p.parts, "", 1, n)
    end
    NS.Trace("in %s from %s %s: %s", channel, tostring(sender), kind, Short(data))
    local fn = handlers[kind]
    if fn then fn(sender, data, channel, n) end
end

NS.On("CHAT_MSG_ADDON", OnAddonMessage)

NS.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        NS.Try(C_ChatInfo.RegisterAddonMessagePrefix, Comm.PREFIX)
    elseif RegisterAddonMessagePrefix then
        NS.Try(RegisterAddonMessagePrefix, Comm.PREFIX)
    end
end)

Comm.OFFLINE = R_OFFLINE

-- Outbox: whispers for someone who is offline wait in the saved data and go out when the
-- game shows that person online again (guild roster, or any message from them).
-- key: a later message with the same key replaces the waiting one (e.g. a newer profile).
local OUTBOX_MAX_AGE = 30 * 86400
local OUTBOX_MAX = 60

local function Store(name, kind, data, key)
    local box = NS.char.outbox
    local target = NS.FindKey(box, name) or NS.ShortName(name)
    box[target] = box[target] or {}
    local list = box[target]
    if key then
        for i = #list, 1, -1 do
            if list[i].key == key then table.remove(list, i) end
        end
    end
    list[#list + 1] = { kind = kind, data = data, key = key, time = time() }
    while #list > OUTBOX_MAX do table.remove(list, 1) end
end

function Comm.SendTo(name, kind, data, key)
    if NS.IsOnline(name) == false then
        NS.Trace("stored for %s (offline) %s", tostring(name), kind)
        Store(name, kind, data, key)
        return "stored"
    end
    Comm.Send(kind, data, "WHISPER", name, function(reason, code)
        if code == R_OFFLINE then
            NS.Trace("stored for %s (game says offline) %s", tostring(name), kind)
            Store(name, kind, data, key)
        elseif NS.db and NS.db.log then
            NS.Print(L.SEND_FAIL, name, reason)
        end
    end)
    return "sent"
end

function Comm.Flush(name)
    local box = NS.char and NS.char.outbox
    if not box then return end
    local target = NS.FindKey(box, NS.ShortName(name))
    if not target then return end
    local list = box[target]
    box[target] = nil
    local now = time()
    for _, item in ipairs(list) do
        if now - (item.time or now) < OUTBOX_MAX_AGE then
            Comm.SendTo(target, item.kind, item.data, item.key)
        end
    end
end

function Comm.OutboxCount()
    local n = 0
    for _, list in pairs(NS.char and NS.char.outbox or {}) do n = n + #list end
    return n
end

NS.OnRosterOnline = function(name) Comm.Flush(name) end

-- The game said nobody by that name is playing: a whisper to "Name-Realm" goes out again
-- once as "Name Realm" (the way this client writes names), and the step log says so.
local function NotFound(name)
    local now = GetTime()
    local again = {}
    for _, r in ipairs(recentItems) do
        local it = r.item
        if now - r.time < 6 and (it.target or ""):lower() == name:lower() and not it.alt then
            local n, realm = it.target:match("^([^%-]+)%-(.+)$")
            if n then again[#again + 1] = it end
        end
    end
    if #again == 0 then
        NS.Trace("game: no player named %s", name)
        return
    end
    for _, it in ipairs(again) do
        it.alt = true
        local n, realm = it.target:match("^([^%-]+)%-(.+)$")
        NS.Trace("game: no player named %s, trying \"%s %s\"", name, n, realm)
        queue[#queue + 1] = { id = it.id, channel = it.channel, target = n .. " " .. realm, fail = it.fail,
                              text = it.text, alt = true }
    end
end

-- Hide the game's "no player named ... is playing" line caused by our own hidden whispers.
if ChatFrame_AddMessageEventFilter and ERR_CHAT_PLAYER_NOT_FOUND_S then
    local pattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
        if type(msg) ~= "string" or NS.IsSecret(msg) then return false end
        local now = GetTime()
        local who = msg:match(pattern)
        if not who then return false end
        for name, t in pairs(Comm.recentWhisper) do
            if now - t < 6 and who:lower() == name then
                NS.Try(NotFound, who)
                return true
            end
        end
        return false
    end)
end
