-- Guild Muster Forever: /muster opens the window. The few commands left are for checking that it works.
local _, NS = ...
local L = NS.L
local Comm, Profile, Groups = NS.Comm, NS.Profile, NS.Groups

local PING_WAIT = 10

local function YesNo(v)
    if v == nil then return L.UNKNOWN end
    return v and L.YES or L.NO
end

local function Out(key, ...) NS.Print(L[key], ...) end

-- ---------------------------------------------------------------------------------------
-- Help, status, profile

local function Help()
    Out("HELP_TITLE", NS.VERSION)
    for _, key in ipairs({ "HELP_OPEN", "HELP_STATUS", "HELP_ME", "HELP_PING", "HELP_MINIMAP",
                           "HELP_RESET", "HELP_NOTE", "HELP_CLEARLOG", "HELP_LOG" }) do
        NS.Print(L[key])
    end
end

local function Status()
    local guild = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    if guild then Out("STATUS_GUILD", guild) else Out("STATUS_NOGUILD") end
    local registered = C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered
        and NS.Try(C_ChatInfo.IsAddonMessagePrefixRegistered, Comm.PREFIX)
    Out("STATUS_PREFIX", YesNo(registered))
    Out("STATUS_LOCK", YesNo(Comm.InLockdown()))
    local restricted = C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
        and NS.Try(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted)
    Out("STATUS_RESTRICT", YesNo(restricted))
    Out("STATUS_QUEUE", Comm.QueueSize())
    Out("STATUS_OUTBOX", Comm.OutboxCount())
    Out("STATUS_AUTO", YesNo(NS.char.auto))
end

local function ShowProfile(p, header)
    NS.Print(header)
    local profs = Profile.ProfessionText(p)
    if profs ~= "" then Out("ME_PROFS", profs) else Out("ME_NOPROFS") end
    for _, slot in ipairs(Profile.SLOTS) do
        local compact = p.gear[slot]
        local text = L.ME_EMPTY
        if compact then
            text = Profile.ItemLink(compact) or L.SHOW_LOADING:format(Profile.ItemId(compact) or 0)
        end
        Out("ME_SLOT", L.SLOT[slot] or tostring(slot), text)
    end
end

local function Me()
    local p = Profile.ReadSelf()
    ShowProfile(p, L.ME_HEADER:format(Profile.RaceName(p.race), Profile.ClassName(p.class),
        p.level or 0, p.ilvl and tostring(p.ilvl) or "?"))
    local data = Profile.Encode(p)
    Out("ME_SIZE", #data, Comm.CountParts(data))
end

-- ---------------------------------------------------------------------------------------
-- Ping

local pingAnswers

local function Ping()
    if not (IsInGuild and IsInGuild()) then Out("PING_NOGUILD") return end
    pingAnswers = {}
    Comm.Send("P", NS.VERSION, "GUILD")
    Out("PING_SENT", PING_WAIT)
    C_Timer.After(PING_WAIT, function()
        local n = 0
        for _ in pairs(pingAnswers or {}) do n = n + 1 end
        Out("PING_DONE", n)
        pingAnswers = nil
    end)
end

Groups.OnPong = function(sender, version)
    if not pingAnswers or pingAnswers[sender] then return end
    pingAnswers[sender] = version
    Out("PING_REPLY", NS.ShortName(sender), version)
end

-- ---------------------------------------------------------------------------------------

local COMMANDS = {
    help = Help, status = Status, me = Me, ping = Ping,
    log = function()
        NS.db.log = not NS.db.log
        Out(NS.db.log and "LOG_ON" or "LOG_OFF")
    end,
    minimap = function()
        NS.db.minimap.hide = not NS.db.minimap.hide
        NS.UI.Minimap.Update()
        Out(NS.db.minimap.hide and "MINIMAP_OFF" or "MINIMAP_ON")
        NS.UI.Main.Refresh()
    end,
    note = function(rest)
        NS.Trace("NOTE %s", rest ~= "" and rest or "-")
        Out("NOTE_DONE", rest ~= "" and rest or "-")
    end,
    clearlog = function()
        NS.db.trace = {}
        NS.Trace("log cleared")
        Out("CLEARLOG_DONE")
    end,
    reset = function()
        NS.db.pos = nil
        local f = NS.UI.Main.Frame()
        if f then
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        end
        Out("RESET_DONE")
    end,
}

SLASH_GUILDMUSTER1 = "/muster"
SLASH_GUILDMUSTER2 = "/guildmuster"
SlashCmdList.GUILDMUSTER = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    NS.Trace("command /muster %s", msg or "")
    local fn = COMMANDS[cmd]
    if cmd == "" then
        NS.UI.Main.Toggle()
    elseif fn then
        fn(rest or "")
    else
        Help()
    end
end
