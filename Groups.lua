-- Guild Muster Forever: groups. Leaders create them and may name admins; guild members ask to join; a
-- manager (leader or admin) approves; approved members send their profile to every manager.
-- Assignments are symbolic and live only in the AddOn.
--
-- Messages (kind letter, sent by, channel):
--   L  anyone   GUILD    "who has groups?" (at login); managers answer with G by whisper
--   G  manager  GUILD/W  group summary: id, name, leader, admins, composition, filled, status...
--   X  leader   GUILD/W  group deleted
--   S  manager  WHISPER  full group state for the other managers (no gear), newest wins
--   Z  manager  WHISPER  one member's profile, handed to a new admin
--   R  member   WHISPER  request to join (only the group id: the name is the sender)
--   C  member   WHISPER  cancel request / leave
--   Y  manager  WHISPER  request approved        N  manager  WHISPER  request rejected
--   K  manager  WHISPER  removed from the group  U  manager  WHISPER  please update your data
--   F  member   WHISPER  profile for a group     A  manager  WHISPER  profile received
--   V  member   WHISPER  "show me the group"     W  manager  WHISPER  member list, no gear
--   P/Q                  ping / pong
local _, NS = ...
local L = NS.L
local Comm, Profile = NS.Comm, NS.Profile

local Groups = {}
NS.Groups = Groups

local KNOWN_MAX_AGE = 30 * 86400
Groups.ROLES = { "T", "H", "D" }
Groups.ROLE_FIELD = { T = "t", H = "h", D = "d" }
Groups.MAX_SIZE = 40
Groups.MAX_NAME = 40
Groups.MAX_NOTE = 80

local function Char() return NS.char end

-- Something changed: the windows redraw (shortly, once).
local listeners = {}
function Groups.OnChange(fn) listeners[#listeners + 1] = fn end
function Groups.Notify()
    NS.Debounce("ui", 0.1, function()
        for _, fn in ipairs(listeners) do
            local ok, err = pcall(fn)
            if not ok then NS.Error(err) end
        end
    end)
end

local function NewGroupId()
    local chars = "0123456789abcdefghijklmnopqrstuvwxyz"
    while true do
        local id = {}
        for i = 1, 6 do
            local n = math.random(1, #chars)
            id[i] = chars:sub(n, n)
        end
        id = table.concat(id)
        if not Char().managed[id] and not Char().known[id] then return id end
    end
end

local function Count(tbl)
    local n = 0
    for _ in pairs(tbl or {}) do n = n + 1 end
    return n
end
Groups.Count = Count

local function SortedKeys(tbl)
    local out = {}
    for k in pairs(tbl or {}) do out[#out + 1] = k end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end
Groups.SortedKeys = SortedKeys

-- Roles: "T", "H", "D" in any combination, always in that order.
function Groups.NormRoles(s)
    local out = {}
    for _, r in ipairs(Groups.ROLES) do
        if (s or ""):find(r, 1, true) then out[#out + 1] = r end
    end
    return table.concat(out)
end

function Groups.RoleNames(roles)
    local out = {}
    for _, r in ipairs(Groups.ROLES) do
        if (roles or ""):find(r, 1, true) then out[#out + 1] = L.ROLE[r] end
    end
    return #out > 0 and table.concat(out, "/") or "-"
end

function Groups.Filled(g)
    local f = { T = 0, H = 0, D = 0 }
    for _, m in pairs(g.members or {}) do
        if f[m.slot] then f[m.slot] = f[m.slot] + 1 end
    end
    return f
end

-- Managers: the leader and the admins the leader named.
function Groups.IsLeader(g, name) return NS.SameName(g.leader, name) end
function Groups.IsManager(g, name)
    if not g or not name then return false end
    if NS.SameName(g.leader, name) then return true end
    return NS.FindKey(g.admins or {}, name) ~= nil
end
function Groups.Managers(g)
    local out = { g.leader }
    for _, name in ipairs(SortedKeys(g.admins)) do
        if not NS.SameName(name, g.leader) then out[#out + 1] = name end
    end
    return out
end
function Groups.AmLeader(g) return Groups.IsLeader(g, NS.PlayerName()) end

local function OtherManagers(g)
    local out = {}
    for _, name in ipairs(Groups.Managers(g)) do
        if not NS.IsSelf(name) then out[#out + 1] = name end
    end
    return out
end

local function NameList(tbl)
    local out = {}
    for _, name in ipairs(SortedKeys(tbl)) do out[#out + 1] = NS.EscName(name) end
    return table.concat(out, ",")
end

local function ParseNames(text)
    local out = {}
    for part in (text or ""):gmatch("[^,]+") do out[NS.UnescName(part)] = true end
    return out
end

-- ---------------------------------------------------------------------------------------
-- Listing: everything this character can see, oldest first, with a stable number.

function Groups.List()
    local c, map = Char(), {}
    for id, g in pairs(c.managed) do
        local f = Groups.Filled(g)
        map[id] = { id = id, managed = g, name = g.name, leader = g.leader, admins = g.admins,
                    created = g.created, t = g.t, h = g.h, d = g.d, ft = f.T, fh = f.H, fd = f.D,
                    status = g.status, count = Count(g.members), note = g.note, when = g.when,
                    minlvl = g.minlvl, minilvl = g.minilvl }
    end
    for id, k in pairs(c.known) do
        local j = c.joined[id]
        if not map[id] and (k.status == "o" or (j and k.status ~= "a")) then
            map[id] = { id = id, name = k.name, leader = k.leader, admins = k.admins, created = k.created,
                        t = k.t, h = k.h, d = k.d, ft = k.ft, fh = k.fh, fd = k.fd, status = k.status,
                        count = k.count, note = k.note, when = k.when, minlvl = k.minlvl,
                        minilvl = k.minilvl }
        end
    end
    for id, j in pairs(c.joined) do
        local k = c.known[id]
        if not map[id] and not (k and k.status == "a") then
            map[id] = { id = id, name = j.name, leader = j.leader, admins = j.admins,
                        created = j.asked or 0, status = "?" }
        end
        if map[id] then map[id].joined = j end
    end
    local list = {}
    for _, e in pairs(map) do list[#list + 1] = e end
    table.sort(list, function(a, b)
        if (a.created or 0) ~= (b.created or 0) then return (a.created or 0) < (b.created or 0) end
        return a.id < b.id
    end)
    for i, e in ipairs(list) do e.index = i end
    return list
end

function Groups.Get(id)
    for _, e in ipairs(Groups.List()) do
        if e.id == id then return e end
    end
end

-- ---------------------------------------------------------------------------------------
-- Managers: what goes out

local function Summary(id)
    local g = Char().managed[id]
    local f = Groups.Filled(g)
    return table.concat({
        "i=" .. id, "n=" .. NS.Esc(g.name), "L=" .. NS.EscName(g.leader), "a=" .. NameList(g.admins),
        "c=" .. g.t .. "." .. g.h .. "." .. g.d, "f=" .. f.T .. "." .. f.H .. "." .. f.D,
        "m=" .. Count(g.members), "s=" .. g.status, "t=" .. g.created,
        "w=" .. NS.Esc(g.when or ""), "x=" .. NS.Esc(g.note or ""), "v=" .. (g.minlvl or 0),
        "y=" .. (g.minilvl or 0),
    }, ";")
end

local function Snapshot(id)
    local g = Char().managed[id]
    local members, requests = {}, {}
    for _, name in ipairs(SortedKeys(g.members)) do
        local m = g.members[name]
        members[#members + 1] = NS.EscName(name) .. "." .. (m.roles or "") .. "." .. (m.slot or "") .. "." .. (m.joined or 0)
    end
    for _, name in ipairs(SortedKeys(g.requests)) do
        requests[#requests + 1] = NS.EscName(name) .. "." .. (g.requests[name] or 0)
    end
    return Summary(id) .. ";r=" .. (g.rev or 0) .. ";e=" .. NS.EscName(g.editor or "")
        .. ";M=" .. table.concat(members, ",") .. ";Q=" .. table.concat(requests, ",")
end

local function SendSnapshot(id, extra)
    local g = Char().managed[id]
    if not g then return end
    local data = Snapshot(id)
    local sent = {}
    for _, name in ipairs(OtherManagers(g)) do
        sent[name:lower()] = true
        Comm.SendTo(name, "S", data, "S" .. id)
    end
    for _, name in ipairs(extra or {}) do
        if not sent[name:lower()] and not NS.IsSelf(name) then Comm.SendTo(name, "S", data, "S" .. id) end
    end
end

-- Something about a managed group changed here: tell the guild (summary) and the other
-- managers (full state), a moment after the last change.
local pendingExtra = {}
function Groups.Changed(id, extra)
    local g = Char().managed[id]
    if not g then return end
    g.rev = (g.rev or 0) + 1
    g.editor = NS.PlayerName()
    pendingExtra[id] = pendingExtra[id] or {}
    for _, name in ipairs(extra or {}) do table.insert(pendingExtra[id], name) end
    NS.Debounce("G" .. id, 2, function()
        local still = Char().managed[id]
        local more = pendingExtra[id]
        pendingExtra[id] = nil
        if not still then return end
        if still.status ~= "a" then Comm.Send("G", Summary(id), "GUILD") end
        SendSnapshot(id, more)
    end)
    Groups.Notify()
end

-- ---------------------------------------------------------------------------------------
-- Managers: actions

-- opts: name, t, h, d, note, when, minlvl, minilvl
function Groups.Create(opts)
    NS.Trace("action create %s %s/%s/%s", tostring(opts.name), tostring(opts.t), tostring(opts.h), tostring(opts.d))
    local id = NewGroupId()
    Char().managed[id] = {
        id = id, name = opts.name, t = opts.t, h = opts.h, d = opts.d, status = "o",
        created = time(), leader = NS.PlayerName(), admins = {}, members = {}, requests = {},
        note = opts.note, when = opts.when, minlvl = opts.minlvl, minilvl = opts.minilvl, rev = 0,
    }
    Groups.Changed(id)
    return id
end

function Groups.Edit(id, opts)
    NS.Trace("action edit %s", id)
    local g = Char().managed[id]
    for _, k in ipairs({ "name", "t", "h", "d", "note", "when", "minlvl", "minilvl" }) do
        if opts[k] ~= nil then g[k] = opts[k] end
    end
    Groups.Changed(id)
end

function Groups.Approve(id, name)
    NS.Trace("action approve %s %s", id, tostring(name))
    local g = Char().managed[id]
    local key = NS.FindKey(g.requests, name)
    if not key then return false end
    g.requests[key] = nil
    g.members[key] = { joined = time(), slot = "", roles = "" }
    Comm.SendTo(key, "Y", "i=" .. id, "Y" .. id)
    Groups.Changed(id)
    return key
end

function Groups.Reject(id, name)
    NS.Trace("action reject %s %s", id, tostring(name))
    local g = Char().managed[id]
    local key = NS.FindKey(g.requests, name)
    if not key then return false end
    g.requests[key] = nil
    Comm.SendTo(key, "N", "i=" .. id, "Y" .. id)
    Groups.Changed(id)
    return key
end

function Groups.Kick(id, name)
    NS.Trace("action kick %s %s", id, tostring(name))
    local g = Char().managed[id]
    local key = NS.FindKey(g.members, name)
    if not key then return false end
    if Groups.IsLeader(g, key) then return false end
    g.members[key] = nil -- the profile goes with it
    local wasAdmin = NS.FindKey(g.admins, key)
    if wasAdmin and Groups.AmLeader(g) then g.admins[wasAdmin] = nil end
    Comm.SendTo(key, "K", "i=" .. id, "Y" .. id)
    Groups.Changed(id, wasAdmin and { key } or nil)
    return key
end

-- role: "T", "H", "D" or "" (back to unassigned). Returns key, problem.
function Groups.Assign(id, name, role)
    NS.Trace("action assign %s %s -> %s", id, tostring(name), tostring(role))
    local g = Char().managed[id]
    local key = NS.FindKey(g.members, name)
    if not key then return nil, "nomember" end
    local m = g.members[key]
    if role ~= "" and m.slot ~= role then
        local f = Groups.Filled(g)
        if f[role] >= g[Groups.ROLE_FIELD[role]] then return nil, "full" end
    end
    m.slot = role
    Groups.Changed(id)
    local warn = role ~= "" and m.roles ~= "" and not m.roles:find(role, 1, true)
    return key, warn and "mismatch" or nil
end

function Groups.SetStatus(id, status)
    NS.Trace("action status %s %s", id, tostring(status))
    local g = Char().managed[id]
    local was = g.status
    g.status = status
    if status == "a" and was ~= "a" then
        -- Archived: nobody but the managers sees it any more.
        Comm.Send("G", Summary(id), "GUILD")
    end
    Groups.Changed(id)
end

-- Only the leader names or removes admins. An admin must be a member of the group.
function Groups.SetAdmin(id, name, on)
    NS.Trace("action admin %s %s %s", id, tostring(name), tostring(on))
    local g = Char().managed[id]
    if not Groups.AmLeader(g) then return false end
    local key = NS.FindKey(g.members, name)
    if not key or Groups.IsLeader(g, key) then return false end
    local current = NS.FindKey(g.admins, key)
    if on and not current then
        g.admins[key] = true
        Groups.Changed(id)
        -- The new admin gets the state (with the next snapshot) and every stored profile.
        NS.Debounce("Z" .. id .. key, 3, function()
            local gg = Char().managed[id]
            if not gg then return end
            for member, m in pairs(gg.members) do
                if m.profile then
                    Comm.SendTo(key, "Z", "q=" .. id .. ";u=" .. NS.EscName(member) .. ";k=" .. (m.updated or 0)
                        .. ";" .. m.profile)
                end
            end
        end)
    elseif not on and current then
        g.admins[current] = nil
        Groups.Changed(id, { current })
    end
    return key
end

function Groups.Delete(id)
    NS.Trace("action delete %s", id)
    local g = Char().managed[id]
    if not Groups.AmLeader(g) then return false end
    for name in pairs(g.members) do
        if not NS.IsSelf(name) then Comm.SendTo(name, "K", "i=" .. id .. ";d=1", "Y" .. id) end
    end
    for name in pairs(g.requests) do Comm.SendTo(name, "N", "i=" .. id, "Y" .. id) end
    for _, name in ipairs(OtherManagers(g)) do Comm.SendTo(name, "X", "i=" .. id, "S" .. id) end
    Char().managed[id] = nil
    Char().joined[id] = nil
    Char().known[id] = nil
    Comm.Send("X", "i=" .. id, "GUILD")
    Groups.Notify()
    return true
end

-- Asks every member to update. Nothing pops up for them: they see a note in Guild Muster Forever.
function Groups.RequestUpdates(id)
    NS.Trace("action ask update %s", id)
    local n = 0
    for name in pairs(Char().managed[id].members) do
        if NS.IsSelf(name) then
            local j = Char().joined[id]
            if j then j.needsUpdate = time() end
        else
            Comm.SendTo(name, "U", "i=" .. id, "U" .. id)
        end
        n = n + 1
    end
    Groups.Notify()
    return n
end

-- ---------------------------------------------------------------------------------------
-- Members

local function ManagersOfEntry(e)
    return Groups.Managers({ leader = e.leader, admins = e.admins or {} })
end

function Groups.CanJoin(e)
    if e.joined or (e.managed and NS.FindKey(e.managed.members, NS.PlayerName())) then return false, "already" end
    if e.status ~= "o" then return false, "closed" end
    if (e.minlvl or 0) > 0 and (UnitLevel("player") or 0) < e.minlvl then return false, "level" end
    if (e.minilvl or 0) > 0 then
        local ilvl = Profile.ItemLevel()
        if ilvl and ilvl < e.minilvl then return false, "ilvl" end
    end
    return true
end

-- Returns true when no manager is online now (the request waits for them).
function Groups.Request(e, roles)
    NS.Trace("action request %s (%s) roles %s leader %s", e.id, tostring(e.name), tostring(roles), tostring(e.leader))
    Char().joined[e.id] = {
        id = e.id, leader = e.leader, admins = e.admins or {}, name = e.name, roles = roles,
        status = "pending", asked = time(),
    }
    local managers = ManagersOfEntry(e)
    for _, name in ipairs(managers) do
        Comm.SendTo(name, "R", "i=" .. e.id, "R" .. e.id)
    end
    Groups.Notify()
    for _, name in ipairs(managers) do
        if NS.IsOnline(name) ~= false then return false end
    end
    return true
end

function Groups.Leave(id)
    NS.Trace("action leave %s", id)
    local j = Char().joined[id]
    if not j then return end
    Char().joined[id] = nil
    for _, name in ipairs(Groups.Managers(j)) do
        Comm.SendTo(name, "C", "i=" .. id, "R" .. id)
    end
    Groups.Notify()
end

function Groups.SetRoles(id, roles)
    NS.Trace("action roles %s %s", id, tostring(roles))
    local j = Char().joined[id]
    j.roles = roles
    if j.status == "member" then Groups.SendProfile(id, true) end
    Groups.Notify()
end

-- Sends this character's profile to every manager of one group (only if it changed, unless forced).
function Groups.SendProfile(id, force)
    NS.Trace("send profile %s force=%s", id, tostring(force))
    local j = Char().joined[id]
    if not j or j.status ~= "member" then return false end
    local data = "q=" .. id .. ";o=" .. (j.roles or "") .. ";" .. Profile.Encode(Profile.ReadSelf())
    if not force and data == j.lastSent then return false end
    j.lastSent = data
    j.needsUpdate = nil
    j.sentAt = time()
    for _, name in ipairs(Groups.Managers(j)) do
        Comm.SendTo(name, "F", data, "F" .. id)
    end
    Groups.Notify()
    return true
end

function Groups.UpdateAll(force)
    local n = 0
    for id in pairs(Char().joined) do
        if Groups.SendProfile(id, force) then n = n + 1 end
    end
    return n
end

-- Asks a manager who is online for the member list. Returns the name asked, or nil.
function Groups.AskRoster(id)
    local j = Char().joined[id]
    if not j then return nil end
    for _, name in ipairs(Groups.Managers(j)) do
        if NS.IsOnline(name) ~= false then
            Comm.SendTo(name, "V", "i=" .. id)
            return name
        end
    end
end

Groups.rosters = {} -- id -> { time, comp, members } received from a manager (not saved)

function Groups.UpdateRequests()
    local list = {}
    for _, j in pairs(Char().joined) do
        if j.needsUpdate and j.status == "member" then list[#list + 1] = j end
    end
    return list
end

function Groups.PendingRequests()
    local n = 0
    for _, g in pairs(Char().managed) do n = n + Count(g.requests) end
    return n
end

-- Automatic update when gear or professions change (each player can turn it off).
local waitingCombat = false
local function AutoUpdate()
    if not Char() or not Char().auto then return end
    if InCombatLockdown and InCombatLockdown() then waitingCombat = true return end
    Groups.UpdateAll(false)
end

NS.On("PLAYER_EQUIPMENT_CHANGED", function() NS.Debounce("auto", 8, AutoUpdate) end)
NS.On("SKILL_LINES_CHANGED", function() NS.Debounce("autoskill", 60, AutoUpdate) end)
NS.On("PLAYER_REGEN_ENABLED", function()
    if waitingCombat then
        waitingCombat = false
        NS.Debounce("auto", 3, AutoUpdate)
    end
end)

-- ---------------------------------------------------------------------------------------
-- Message handlers

local function Managed(fields) return fields.i and Char().managed[fields.i] end

-- A message about a group this character joined, accepted only from one of its managers.
local function JoinedFrom(sender, fields)
    local j = fields.i and Char().joined[fields.i]
    if j and Groups.IsManager(j, sender) then return j end
    NS.Trace("ignored: %s is not a manager of joined group %s", tostring(sender), tostring(fields.i))
end

local function ParseComp(text)
    local a, b, c = (text or ""):match("^(%d+)%.(%d+)%.(%d+)$")
    return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
end

Comm.On("L", function(sender)
    Comm.Flush(sender)
    if NS.IsSelf(sender) then return end
    for id, g in pairs(Char().managed) do
        local involved = NS.FindKey(g.members, sender) or NS.FindKey(g.requests, sender)
        if g.status == "o" or (involved and g.status ~= "a") then
            Comm.Send("G", Summary(id), "WHISPER", sender)
        end
    end
end)

Comm.On("G", function(sender, data)
    local f = NS.Fields(data)
    if not f.i then return end
    Comm.Flush(sender)
    if Char().managed[f.i] then return end
    local leader = f.L and NS.UnescName(f.L) or NS.ShortName(sender)
    local old = Char().known[f.i]
    local j = Char().joined[f.i]
    local ref = old or j
    if ref then
        if not NS.SameName(ref.leader, leader) then return end
        if not Groups.IsManager(ref, sender) then return end
    elseif not NS.SameName(leader, sender) then
        return -- the first word about a group must come from its leader
    end
    local admins = (ref and ref.admins) or {}
    if NS.SameName(sender, leader) then admins = ParseNames(f.a) end
    local t, h, d = ParseComp(f.c)
    local ft, fh, fd = ParseComp(f.f)
    Char().known[f.i] = {
        id = f.i, leader = leader, admins = admins, name = NS.Unesc(f.n), status = f.s,
        t = t, h = h, d = d, ft = ft, fh = fh, fd = fd, count = tonumber(f.m) or 0,
        created = tonumber(f.t) or 0, seen = time(), when = NS.Unesc(f.w or ""),
        note = NS.Unesc(f.x or ""), minlvl = tonumber(f.v) or 0, minilvl = tonumber(f.y) or 0,
    }
    if j then
        j.name = NS.Unesc(f.n)
        j.admins = admins
    end
    Groups.Notify()
end)

Comm.On("X", function(sender, data)
    local f = NS.Fields(data)
    local g = Managed(f)
    if g and Groups.IsLeader(g, sender) and not Groups.AmLeader(g) then
        Char().managed[f.i] = nil
    end
    local k = f.i and Char().known[f.i]
    if k and NS.SameName(k.leader, sender) then Char().known[f.i] = nil end
    local j = f.i and Char().joined[f.i]
    if j and NS.SameName(j.leader, sender) then
        Char().joined[f.i] = nil
        NS.Print(L.N_DELETED, j.name or "?", NS.ShortName(sender))
    end
    Groups.Notify()
end)

-- Full state from another manager. Newest revision wins (ties: editor name).
Comm.On("S", function(sender, data)
    local f = NS.Fields(data)
    if not f.i then return end
    local leader = NS.UnescName(f.L or "")
    local admins = ParseNames(f.a)
    local g = Char().managed[f.i]
    if g then
        if not Groups.IsManager(g, sender) then return end
        if not NS.SameName(g.leader, leader) then return end
        local rev, editor = tonumber(f.r) or 0, NS.UnescName(f.e or "")
        if rev < (g.rev or 0) then return end
        if rev == (g.rev or 0) and editor:lower() <= (g.editor or ""):lower() then return end
    else
        -- A new copy only when the group's leader (or an admin) says this character is an admin.
        local claimed = { leader = leader, admins = admins }
        if not Groups.IsManager(claimed, NS.PlayerName()) or not Groups.IsManager(claimed, sender) then return end
        if Groups.IsLeader(claimed, NS.PlayerName()) then return end -- a leader never takes its group from others
        g = { id = f.i, members = {}, requests = {}, admins = {}, leader = leader }
        Char().managed[f.i] = g
        NS.Print(L.N_ADMIN, NS.Unesc(f.n), leader)
    end
    -- Only the leader changes who the admins are.
    if NS.SameName(sender, leader) then g.admins = admins end
    if not Groups.IsManager(g, NS.PlayerName()) then
        Char().managed[f.i] = nil -- no longer an admin: drop the state and every profile
        NS.Print(L.N_NOT_ADMIN, NS.Unesc(f.n), leader)
        Groups.Notify()
        return
    end
    g.name, g.status, g.created = NS.Unesc(f.n), f.s, tonumber(f.t) or 0
    g.t, g.h, g.d = ParseComp(f.c)
    g.when, g.note, g.minlvl = NS.Unesc(f.w or ""), NS.Unesc(f.x or ""), tonumber(f.v) or 0
    g.minilvl = tonumber(f.y) or 0
    g.rev, g.editor = tonumber(f.r) or 0, NS.UnescName(f.e or "")
    local members = {}
    for entry in (f.M or ""):gmatch("[^,]+") do
        local name, roles, slot, joined = entry:match("^([^%.]*)%.([^%.]*)%.([^%.]*)%.(%d*)$")
        if name then
            name = NS.UnescName(name)
            local old = g.members[NS.FindKey(g.members, name) or name] or {}
            members[name] = { roles = roles, slot = slot, joined = tonumber(joined) or 0,
                              profile = old.profile, updated = old.updated }
        end
    end
    g.members = members -- anyone not listed is gone, with their profile
    local requests = {}
    for entry in (f.Q or ""):gmatch("[^,]+") do
        local name, when = entry:match("^([^%.]*)%.(%d*)$")
        if name then requests[NS.UnescName(name)] = tonumber(when) or 0 end
    end
    g.requests = requests
    Groups.Notify()
end)

-- A profile handed over to a new admin.
Comm.On("Z", function(sender, data)
    local f = NS.Fields(data)
    local g = f.q and Char().managed[f.q]
    if not g or not Groups.IsManager(g, sender) then return end
    local key = NS.FindKey(g.members, NS.UnescName(f.u or ""))
    if not key then return end
    local m = g.members[key]
    local updated = tonumber(f.k) or 0
    if m.updated and m.updated >= updated then return end
    m.profile = data:gsub("^q=[^;]*;u=[^;]*;k=[^;]*;", "")
    m.updated = updated
    local roles = NS.Fields(m.profile).o
    if roles then m.roles = Groups.NormRoles(roles) end
    Groups.Notify()
end)

-- A manager who adds themself goes straight into the first role they picked that still has room
-- (tank, healer, DPS); with no room in any of them they stay unassigned.
local function PlaceSelf(id, key)
    local g, j = Char().managed[id], Char().joined[id]
    local m = g and g.members[key]
    if not m or not j then return end
    local roles = Groups.NormRoles(j.roles or "")
    if m.roles == "" then m.roles = roles end
    local filled = Groups.Filled(g)
    for _, role in ipairs(Groups.ROLES) do
        if roles:find(role, 1, true) and filled[role] < (g[Groups.ROLE_FIELD[role]] or 0) then
            NS.Trace("self placed %s in %s", id, role)
            m.slot = role
            Groups.Changed(id)
            return
        end
    end
end

Comm.On("R", function(sender, data)
    local f = NS.Fields(data)
    local g = Managed(f)
    if not g then NS.Trace("ignored R: no group %s here", tostring(f.i)) return end
    local name = NS.ShortName(sender)
    if NS.FindKey(g.members, name) then
        Comm.SendTo(name, "Y", "i=" .. f.i, "Y" .. f.i)
        return
    end
    if NS.IsSelf(name) then
        -- A manager adding themself: accepted at once, even in a closed group, and placed in a column.
        g.requests[NS.FindKey(g.requests, name) or name] = time()
        local key = Groups.Approve(f.i, name)
        if key then PlaceSelf(f.i, key) end
        return
    end
    if g.status ~= "o" then
        Comm.SendTo(name, "N", "i=" .. f.i, "Y" .. f.i)
        return
    end
    if NS.FindKey(g.requests, name) then return end
    g.requests[name] = time()
    Groups.Changed(f.i)
    NS.Print(L.N_REQUEST, name, g.name)
end)

Comm.On("C", function(sender, data)
    local f = NS.Fields(data)
    local g = Managed(f)
    if not g then return end
    local changed = false
    local req = NS.FindKey(g.requests, sender)
    if req then g.requests[req] = nil changed = true end
    local mem = NS.FindKey(g.members, sender)
    if mem and not Groups.IsLeader(g, mem) then
        g.members[mem] = nil -- the profile goes with it
        local adm = NS.FindKey(g.admins, mem)
        if adm and Groups.AmLeader(g) then g.admins[adm] = nil end
        changed = true
        if not NS.IsSelf(sender) then NS.Print(L.N_LEFT, mem, g.name) end
    end
    if changed then Groups.Changed(f.i) end
end)

Comm.On("Y", function(sender, data)
    local f = NS.Fields(data)
    local j = JoinedFrom(sender, f)
    if not j then return end
    local first = j.status ~= "member"
    j.status = "member"
    j.approved = j.approved or time()
    if first and not NS.IsSelf(sender) then NS.Print(L.N_APPROVED, j.name or "?", NS.ShortName(sender)) end
    Groups.SendProfile(f.i, true)
    Groups.Notify()
end)

Comm.On("N", function(sender, data)
    local f = NS.Fields(data)
    local j = JoinedFrom(sender, f)
    if not j then return end
    Char().joined[f.i] = nil
    NS.Print(L.N_REJECTED, j.name or "?", NS.ShortName(sender))
    Groups.Notify()
end)

Comm.On("K", function(sender, data)
    local f = NS.Fields(data)
    local j = JoinedFrom(sender, f)
    if not j then return end
    Char().joined[f.i] = nil
    if f.d then Char().known[f.i] = nil end
    NS.Print(f.d and L.N_DELETED or L.N_KICKED, j.name or "?", NS.ShortName(sender))
    Groups.Notify()
end)

Comm.On("U", function(sender, data)
    local j = JoinedFrom(sender, NS.Fields(data))
    if j and j.status == "member" then
        j.needsUpdate = time()
        Groups.Notify()
    end
end)

Comm.On("F", function(sender, data)
    local f = NS.Fields(data)
    local id = f.q
    local g = id and Char().managed[id]
    if not g then return end
    local key = NS.FindKey(g.members, sender)
    if not key then NS.Trace("ignored F: %s is not a member of %s", tostring(sender), id) return end
    local m = g.members[key]
    local first = m.profile == nil
    m.profile = data
    m.roles = Groups.NormRoles(f.o or "")
    m.updated = time()
    Comm.SendTo(key, "A", "i=" .. id)
    if first and not NS.IsSelf(key) then NS.Print(L.N_PROFILE, key, g.name) end
    for _, compact in pairs(Profile.Decode(data).gear) do Profile.ItemLink(compact) end
    Groups.Notify()
end)

Comm.On("A", function(sender, data)
    local j = JoinedFrom(sender, NS.Fields(data))
    if j then
        j.sentOk = time()
        Groups.Notify()
    end
end)

Comm.On("V", function(sender, data)
    local f = NS.Fields(data)
    local g = Managed(f)
    if not g or not (NS.FindKey(g.members, sender) or NS.IsSelf(sender)) then return end
    local list = {}
    for _, name in ipairs(SortedKeys(g.members)) do
        local m = g.members[name]
        list[#list + 1] = NS.EscName(name) .. "." .. (m.roles or "") .. "." .. (m.slot or "")
    end
    Comm.SendTo(NS.ShortName(sender), "W", Summary(f.i) .. ";l=" .. table.concat(list, ","))
end)

Comm.On("W", function(sender, data)
    local f = NS.Fields(data)
    local j = JoinedFrom(sender, f)
    if not j then return end
    local members = {}
    for entry in (f.l or ""):gmatch("[^,]+") do
        local name, roles, slot = entry:match("^([^%.]*)%.([^%.]*)%.([^%.]*)$")
        if name then members[#members + 1] = { name = NS.UnescName(name), roles = roles, slot = slot } end
    end
    local t, h, d = ParseComp(f.c)
    Groups.rosters[f.i] = { time = time(), comp = { T = t, H = h, D = d }, members = members }
    Groups.Notify()
end)

Comm.On("P", function(sender)
    Comm.Send("Q", NS.VERSION, "WHISPER", sender)
end)

Comm.On("Q", function(sender, version)
    if Groups.OnPong then Groups.OnPong(sender, version) end
end)

-- ---------------------------------------------------------------------------------------
-- Login: ask the guild for groups, announce ours, forget groups not seen for a month.

NS.On("PLAYER_LOGIN", function()
    local now = time()
    for id, k in pairs(Char().known) do
        if now - (k.seen or 0) > KNOWN_MAX_AGE and not Char().joined[id] then Char().known[id] = nil end
    end
    C_Timer.After(8, function()
        if not (IsInGuild and IsInGuild()) then return end
        Comm.Send("L", "", "GUILD")
        for id, g in pairs(Char().managed) do
            if g.status ~= "a" then Comm.Send("G", Summary(id), "GUILD") end
        end
    end)
    C_Timer.After(20, AutoUpdate)
    -- Requests still waiting go out again (a manager ignores one it already has).
    C_Timer.After(12, function()
        for id, j in pairs(Char().joined) do
            if j.status == "pending" then
                NS.Trace("request %s still pending: sent again", id)
                for _, name in ipairs(Groups.Managers(j)) do
                    Comm.SendTo(name, "R", "i=" .. id, "R" .. id)
                end
            end
        end
    end)
end)
