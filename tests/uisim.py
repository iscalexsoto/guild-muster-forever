"""Muster test bench (1.0.0): several pretend WoW Forever players, each with the whole AddOn
and its windows (wowstub.lua + mgame.lua), hidden messages carried between them a moment
later, clicks on the real buttons, and pictures of the windows.

    python3 -I uisim.py <Muster folder> <pictures folder>
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import render  # noqa: E402
from lupa.lua51 import LuaRuntime  # noqa: E402

ADDON = os.path.abspath(sys.argv[1])
render.OUT = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else os.path.join(HERE, "out")
# In WoW Forever a character has a first name and a surname ("Kandros Blackcliff"). The API
# hands the surname over where other versions put the realm: hidden messages and the roster
# read "Kandros Blackcliff", UnitFullName gives ("Kandros", "Blackcliff"), GetRealmName "".
SURNAME = {"Kandros": "Blackcliff", "Lyra": "Khan", "Mira": "Dawnfeather", "Thorn": "Ironbark",
           "Nobody": "Nowhere"}
# a guildmate who shares a first name with Lyra and the leader's surname (offline)
EXTRA_ROSTER = ["Lyra Blackcliff"]


def realm(n):
    return SURNAME[n]


def F(n):
    """full name, as the game shows it"""
    return n + " " + SURNAME[n]


def parse(name):
    """"First-Surname", "First Surname" or "First" -> (first, surname or None)"""
    for sep in ("-", " "):
        if sep in name:
            n, r = name.split(sep, 1)
            return n, r
    return name, None

GEAR_WARRIOR = {1: "19003::::::::50", 2: "18404::::::::50", 3: "19695::::::-19:1234567:50",
                5: "16966:1891:::::::50", 7: "16962::::::::50", 8: "16965::::::::50",
                11: "17063::::::::50", 13: "11815::::::::50", 15: "17102:849:::::::50",
                16: "17076:1900:::::::50"}
GEAR_PRIEST = {1: "16921::::::::60", 2: "18814::::::::60", 5: "16923:1891:::::::60",
               11: "19140::::::::60", 13: "19950::::::::60", 16: "18608:2505:::::::60"}

failed = []


def check(cond, label):
    print(("PASS " if cond else "FAIL ") + label)
    if not cond:
        failed.append(label)


class Client:
    def __init__(self, world, name, locale, cls, race, level, ilvl, gear, profs):
        self.world, self.name = world, name
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.G = self.lua.globals()
        self.picture = render.Picture()
        self.G.py_measure = lambda path, size, text, width, wrap, spacing: render.measure(path, size, text, width, bool(wrap), spacing)
        self.G.py_emit = self.picture.emit
        self.run(os.path.join(HERE, "wowstub.lua"))
        data = self.lua.table_from({
            "name": name, "locale": locale, "class": cls, "race": race, "level": level, "ilvl": ilvl,
            "version": "1.2.3", "gear": self.lua.table_from(gear), "profs": self.lua.table_from(profs),
        })
        data.route = lambda p, t, c, tg: world.route(self, p, t, c, tg)
        data.realm = realm(name)
        # In game (1.2.1) MemberExistsByName said no to most guildmates: imitate that.
        data.isGuild = lambda n: False
        data.rosterCount = lambda: len(world.guild) + len(EXTRA_ROSTER)
        data.rosterInfo = lambda i: world.roster_info(i)
        self.data = data
        self.run(os.path.join(HERE, "mgame.lua"), data)
        self.run(os.path.join(HERE, "templates.lua"))
        if os.environ.get("MUSTER_NO_TEMPLATES"):
            self.lua.execute("SIM.noTemplates = true")  # the plain-frame fallback
        self.ns = self.lua.table()
        toc = open(os.path.join(ADDON, "GuildMusterForever.toc"), encoding="utf-8").read().splitlines()
        files = [ln.strip() for ln in toc if ln.strip() and not ln.startswith("#")]
        for rel in files:
            self.run(os.path.join(ADDON, rel.replace("\\", "/")), "GuildMusterForever", self.ns)
        listed = {os.path.normpath(f.replace("\\", "/")) for f in files}
        for root, dirs, names in os.walk(ADDON):
            dirs[:] = [d for d in dirs if d not in ("tests", ".git", "docs")]
            for n in names:
                rel = os.path.normpath(os.path.relpath(os.path.join(root, n), ADDON))
                if n.endswith(".lua") and rel not in listed and n != "Probe.lua":
                    raise RuntimeError("Lua file not in the TOC: " + rel)
        self.G.SIM.fire("ADDON_LOADED", "GuildMusterForever")
        self.L = self.ns.L

    def run(self, path, *args):
        code = open(path, encoding="utf-8").read()
        res = self.lua.eval("loadstring")(code, "@" + os.path.basename(path))
        if isinstance(res, tuple):
            raise RuntimeError("syntax: " + str(res[1]))
        return res(*args)

    # ---- the player's hands
    def slash(self, text=""):
        self.G.SlashCmdList.GUILDMUSTER(text)

    def click(self, label, nth=1, mouse="LeftButton"):
        return self.G.SIM.click(label, nth, mouse)

    def has_button(self, label):
        b, _ = self.G.SIM.findButton(label)
        return b is not None

    def text(self):
        return self.G.SIM.visibleText()

    def chat(self):
        c = self.G.SIM.chat
        out = [c[i] for i in range(1, len(c) + 1)]
        self.lua.execute("SIM.chat = {}")
        return out

    def errors(self):
        e = self.G.SIM.errors
        return [e[i] for i in range(1, len(e) + 1)]

    def view(self, name):
        return self.ns.UI.Main.views[name]

    def main_shown(self):
        f = self.G.GuildMusterMainFrame
        return f is not None and f.IsVisible(f)

    def cursor_over(self, frame):
        l, b, r, t = self.G.SIM.rect(frame)
        self.G.SIM.cx, self.G.SIM.cy = (l + r) / 2, (b + t) / 2

    def shot(self, name, frame=None, margin=12):
        self.picture.items = []
        self.G.SIM.snapshot()
        crop = None
        extra = 44 if frame is None else 0  # the main window's side tabs stick out on the right
        frame = frame or self.G.GuildMusterMainFrame
        if frame is not None:
            l, b, r, t = self.G.SIM.rect(frame)
            crop = (l - margin, b - margin, r + margin + extra, t + margin)
        return self.picture.render(name, crop)

    def managed(self):
        return self.G.GuildMusterCharDB.managed

    def joined(self):
        return self.G.GuildMusterCharDB.joined


class World:
    def __init__(self, guild):
        self.guild = guild
        self.clients = {}
        self.online = set()
        self.inflight = []
        self.system = []
        self.log = []

    def add(self, *a, **k):
        c = Client(self, *a, **k)
        self.clients[c.name] = c
        return c

    def roster_info(self, i):
        if i > len(self.guild):
            return (EXTRA_ROSTER[i - len(self.guild) - 1], "Member", 1, 20, "Mage", "Zone", "", "", False)
        n = self.guild[i - 1]
        return (F(n), "Member", 1, 50, "Warrior", "Zone", "", "", n in self.online)

    def login(self, c):
        self.online.add(c.name)
        c.G.SIM.fire("PLAYER_LOGIN")

    def logout(self, c):
        self.online.discard(c.name)

    def route(self, sender, prefix, text, channel, target):
        self.log.append((sender.name, channel, target, text))
        if channel == "GUILD":
            dests = [n for n in self.guild if n in self.online]
        elif channel == "WHISPER":
            # Which spelling the game takes is not known yet: by default "First-Surname";
            # MUSTER_WHISPER_SPACE=1 makes only "First Surname" work, to test the second try.
            # A bare first name reaches nobody.
            space = os.environ.get("MUSTER_WHISPER_SPACE") == "1"
            t, r = parse(target)
            match = [n for n in self.online if r is not None and n.lower() == t.lower() and realm(n).lower() == r.lower()]
            if match and (("-" in target) == space):
                match = []
            if not match:
                # like the game: the send "works", then a system line says nobody is there
                self.system.append((sender.name, "No player named '%s' is currently playing." % target))
                return 0
            dests = match
        else:
            return 4
        for d in dests:
            self.inflight.append((d, prefix, text, channel, F(sender.name)))
        return 0

    def step(self, dt=0.1):
        for c in list(self.clients.values()):
            if c.name in self.online:
                c.G.SIM.advance(dt, dt)
        notes, self.system = self.system, []
        for who, msg in notes:
            if who in self.online:
                self.clients[who].G.SIM.system(msg)
        batch, self.inflight = self.inflight, []
        for d, prefix, text, channel, sender in batch:
            if d in self.online:
                self.clients[d].G.SIM.fire("CHAT_MSG_ADDON", prefix, text, channel, sender, d)

    def wait(self, seconds, dt=0.1):
        for _ in range(int(round(seconds / dt))):
            self.step(dt)


# ------------------------------------------------------------------------------------------
LEADER, HEALER, MIRA, THORN = "Kandros", "Lyra", "Mira", "Thorn"
HEALER_K = F(HEALER)
world = World([LEADER, HEALER, MIRA, THORN, "Nobody"])
k = world.add(LEADER, "enUS", "WARRIOR", "Tauren", 50, 44, GEAR_WARRIOR, {164: 206, 186: 229, 185: 245})
ly = world.add(HEALER, "esMX", "PRIEST", "NightElf", 60, 71, GEAR_PRIEST, {197: 300, 333: 280})
mi = world.add(MIRA, "enUS", "MAGE", "Human", 58, 60, {1: "16921::::::::58", 16: "18608::::::::58"}, {171: 150})
th = world.add(THORN, "enUS", "ROGUE", "Orc", 30, 25, {1: "19003::::::::30"}, {})
for c in (k, ly, mi):
    world.login(c)
world.wait(25, 0.2)
for c in (k, ly, mi):
    c.chat()

print("== 1. window opens, tabs, empty lists")
k.slash("")
check(k.main_shown(), "/muster opens the window")
check("No open groups right now" in k.text(), "Open groups tab explains it is empty")
k.shot("01_open_empty")
k.click("I manage")
check("You do not run any group" in k.text(), "I manage tab is empty")
k.click("Create group")
check(k.has_button("Create"), "create form shows")
cv = k.view("create")
check(cv.minlvl.GetText(cv.minlvl) == "60", "new group of 10 starts with minimum level 60")
k.click("5")
check(cv.minlvl.GetText(cv.minlvl) == "", "size 5 leaves the minimum level empty")
check(cv.minilvl.GetText(cv.minilvl) == "", "minimum item level starts empty")
k.view("create").name.SetText(k.view("create").name, "Thursday raid")
k.click("10")
check(k.view("create").t.GetText(k.view("create").t) == "2" and k.view("create").d.GetText(k.view("create").d) == "6",
      "size 10 fills 2/2/6")
check(cv.minlvl.GetText(cv.minlvl) == "60", "size 10 puts minimum level 60 back")
k.view("create").when.SetText(k.view("create").when, "Thursday 21:00")
k.view("create").note.SetText(k.view("create").note, "Molten Core. Bring fire resistance; flasks welcome.")
cv = k.view("create")
k.click("+", 1)   # tanks +1
k.click("-", 3)   # DPS -1
check(cv.t.GetText(cv.t) == "3" and cv.d.GetText(cv.d) == "5" and "Total: 10" in k.text(), "role steppers change only their own role")
k.click("-", 1)
k.click("+", 3)
check(cv.t.GetText(cv.t) == "2" and cv.d.GetText(cv.d) == "6", "steppers back to 2/2/6")
# day and time pickers write text; the loose x empties a box
k.click("Pick a day")
k.shot("02b_create_date")
k.click("28")
w = cv.when.GetText(cv.when)
check("Dec 28" in w and w.endswith("21:00"), "day picker writes the day and keeps the time: " + w)
k.click("Pick a time")
k.click("+", 4)   # hour stepper (after the three role steppers)
k.click("+", 5)   # minutes go in steps of 30
k.shot("02c_create_time")
k.click("Set")
w = cv.when.GetText(cv.when)
check("Dec 28" in w and w.endswith("22:30"), "time picker writes the time (30-minute steps) and keeps the day: " + w)
k.click("Pick a time")
k.click("+", 5)
hb = k.ns.UI.Pick.clock.hour.box
check(hb is not None and hb.GetText(hb) == "22", "hour is a box showing 22")
hb.SetText(hb, "7")
k.click("Set")
w = cv.when.GetText(cv.when)
check(w.endswith("07:00"), "typed hour 7 and minutes wrap 30 -> 00: " + w)
k.click("Pick a time")
hb.SetText(hb, "30")
k.click("+", 5)
k.click("Set")
w = cv.when.GetText(cv.when)
check(w.endswith("23:30"), "a typed hour past 23 snaps to 23: " + w)
k.click("Pick a time")
mb = k.ns.UI.Pick.clock.min.box
check(mb is not None and mb.GetText(mb) == "30", "minutes are a box showing 30")
mb.SetText(mb, "45")
hb.SetText(hb, "20")
k.click("Set")
w = cv.when.GetText(cv.when)
check(w.endswith("20:45"), "typed minutes 45 are kept: " + w)
k.click("Pick a time")
check(mb.GetText(mb) == "45", "the picker opens on the typed minutes")
k.click("+", 5)
check(mb.GetText(mb) == "00", "+ from 45 goes to the next half hour (wraps to 00)")
k.click("-", 5)
check(mb.GetText(mb) == "30", "- from 00 wraps to 30")
mb.SetText(mb, "75")
k.click("Set")
w = cv.when.GetText(cv.when)
check(w.endswith("20:59"), "typed minutes past 59 go to 59: " + w)
k.click("x", 2)   # name, when, note: the second x is the when box
check(cv.when.GetText(cv.when) == "" and cv.name.GetText(cv.name) == "Thursday raid", "x empties only its box")
check(not cv.when.clear.IsShown(cv.when.clear), "the x hides once the box is empty")
cv.when.SetText(cv.when, "Thursday 21:00")
k.shot("02_create")
k.click("x", 4)   # name, when, note, minimum level: Mira (58) and Thorn (30) join later
check(cv.minlvl.GetText(cv.minlvl) == "", "x empties the minimum level")
k.click("+", 1)
k.click("-", 1)
check(cv.minlvl.GetText(cv.minlvl) == "", "a cleared minimum level stays empty when the size changes")
k.click("Create")
check(k.ns.UI.Main.current == "board", "after Create the board opens")
gid = None
for key in k.managed().keys():
    gid = key
check(gid is not None and k.managed()[gid].t == 2, "group saved with 2 tanks")
check(k.has_button("Delete") and k.has_button("Add me"), "leader sees Delete and Add me")
k.shot("03_board_empty")

print("== 2. guild sees it; healer (Spanish client) asks to join")
world.wait(4)
ly.slash("")
check("Thursday raid" in ly.text(), "member sees the open group")
check(ly.has_button("Grupos abiertos") and "Gestor de grupos de la guild" in ly.text(), "Spanish client shows Spanish tabs and subtitle")
ly.click("Solicitar")
check("Unirse a 'Thursday raid'" in ly.text(), "role picker opens")
ly.click("Sanador")
ly.click("DPS")
ly.shot("04_open_picker_es")
ly.click("Enviar solicitud")
check(ly.joined()[gid].status == "pending" and ly.joined()[gid].roles == "HD", "request saved with roles HD")
mi.slash("")
mi.click("Ask to join")
mi.click("DPS")
mi.click("Send request")
world.wait(3)
check(HEALER_K in [n for n in k.managed()[gid].requests.keys()], "leader got Lyra's request")
check(any("asks to join" in m for m in k.chat()), "leader gets one chat line about the request")
check("Requests: 2" in k.text(), "board shows the two requests")
check(not any("F" == e[3].split("~")[1] for e in world.log if len(e[3].split("~")) > 2 and e[0] == HEALER),
      "no gear sent before approval")
k.shot("05_board_requests")
k.click("Accept")   # first chip (Lyra, sorted)
k.click("Accept")   # Mira
world.wait(4)
g = k.managed()[gid]
check(g.members[HEALER_K] is not None and g.members[HEALER_K].profile is not None, "Lyra approved and her data arrived")
check(g.members[F(MIRA)] is not None and g.members[F(MIRA)].profile is not None, "Mira approved and her data arrived")
check(ly.joined()[gid].status == "member" and ly.joined()[gid].sentOk is not None, "Lyra sees she is in and data was received")

print("== 3. leader adds himself; places members by dragging and by menu")
k.click("Add me")
k.click("Tank")
k.click("DPS")
k.click("Send request")
world.wait(4)
check(k.managed()[gid].members[F(LEADER)] is not None, "leader is a member of his own group")
check(k.managed()[gid].members[F(LEADER)].profile is not None, "leader's own data is on the board")
check(k.managed()[gid].members[F(LEADER)].slot == "T", "leader who picked Tank + DPS goes straight to Tanks")
check(not any(e[1] == "WHISPER" and e[2] and e[2].split("-")[0].lower() == e[0].lower() for e in world.log),
      "nothing is whispered to oneself over the network (handled inside the AddOn)")
tr = k.G.GuildMusterDB.trace
trace = [tr[i] for i in range(1, len(tr) + 1)]
check(any("click [Add me]" in t for t in trace) and any("action request" in t for t in trace)
      and any("self R" in t for t in trace), "step log records the click, the request and the self message")
board = k.view("board")
cols = board.cols


def card_of(client, name):
    for ci in range(1, 5):
        lst = client.view("board").cols[ci].list
        for ri in range(1, len(lst.rows) + 1):
            row = lst.rows[ri]
            if row.item is not None and row.item.name == name and row.IsVisible(row):
                return row
    return None


card = card_of(k, HEALER_K)
check(card is not None, "Lyra's card is on the board")
k.cursor_over(cols[2])  # Healers column
k.G.SIM.fireScript(card, "OnDragStart")
k.G.SIM.advance(0.1)
k.G.SIM.fireScript(card, "OnDragStop")
check(k.managed()[gid].members[HEALER_K].slot == "H", "dragging Lyra onto Healers places her")
k.G.SIM.fireScript(card_of(k, F(LEADER)), "OnClick", "RightButton")
k.click("Move to DPS")
check(k.managed()[gid].members[F(LEADER)].slot == "D", "right-click menu moves the leader to DPS")
k.G.SIM.fireScript(card_of(k, F(LEADER)), "OnClick", "RightButton")
k.click("Move to Tanks")
check(k.managed()[gid].members[F(LEADER)].slot == "T", "right-click menu places the leader as tank")
k.G.SIM.fireScript(card_of(k, F(MIRA)), "OnClick", "RightButton")
k.click("Move to Healers")
check(k.managed()[gid].members[F(MIRA)].slot == "H", "Mira moved to healers")
check("did not mark Healer" in k.text(), "warning: Mira did not mark healer")
k.G.SIM.fireScript(card_of(k, F(MIRA)), "OnClick", "RightButton")
k.click("Move to DPS")
k.G.SIM.advance(0.3)
k.shot("06_board")

print("== 4. member sheet, item tooltip, verify by inspect")
k.G.SIM.fireScript(card_of(k, HEALER_K), "OnClick", "LeftButton")
check(k.ns.UI.Main.current == "sheet", "clicking a card opens the sheet")
txt = k.text()
check("Benediction" in txt and "Halo of Transcendence" in txt, "sheet lists Lyra's items by name")
check("Night Elf" in txt and "Priest" in txt and "item level 71" in txt, "sheet shows race, class, item level")
check("Tailoring 300/300" in txt and "Enchanting 280/300" in txt, "sheet shows professions")
k.shot("07_sheet")
check("Target Lyra" in (k.click("Verify") and k.text()), "verify without target asks to target")
k.data.target = HEALER
k.data.targetRealm = SURNAME[HEALER]
k.data.targetGear = k.lua.table_from({1: 16921, 2: 18814, 5: 16923, 11: 19140, 13: 19950, 16: 19019})
k.click("Verify")
world.wait(1)
txt = k.text()
check("5 of 6 items match" in txt and "Main hand" in txt, "verify finds the changed weapon")
k.shot("08_sheet_verify")
k.click("Back")

print("== 5. ask for update: members see a note only when they open Muster")
k.click("Ask for update")
world.wait(3)
check(ly.joined()[gid].needsUpdate is not None, "Lyra has the update note")
check(not any("actualizar" in m.lower() for m in ly.chat()), "no chat message pops up for the member")
ly.click("Mis grupos")
check("te pidió actualizar" in ly.text(), "banner shows in My groups")
ly.shot("09_mine_es")
ly.click("Mandar mis datos ya")
world.wait(3)
check(ly.joined()[gid].needsUpdate is None, "sending clears the note")

print("== 6. member's view of the group (names and places, no gear)")
ly.click("Ver")
world.wait(2)
r = ly.G.GuildMusterCharDB and ly.ns.Groups.rosters[gid]
check(r is not None and len(r.members) == 3, "member got the list of 3 members")
txt = ly.text()
check(LEADER in txt and "Benediction" not in txt, "member view shows names but no gear")
ly.shot("10_roster_es")

print("== 7. admin: leader names Mira admin; she gets the board with the gear")
k.G.SIM.fireScript(card_of(k, F(MIRA)), "OnClick", "RightButton")
k.click("Make admin")
k.click("Make admin")  # confirm dialog button
world.wait(8)
check(mi.managed()[gid] is not None, "Mira has the group under I manage")
mg = mi.managed()[gid]
check(mg.members[HEALER_K] is not None and mg.members[HEALER_K].profile is not None, "Mira got Lyra's data from the leader")
check(any("now an admin" in m for m in mi.chat()), "Mira is told she is an admin")
check(mg.members[F(MIRA)].profile is not None, "the new admin also has her own data on her board")
mi.click("I manage")
mi.click("Open")
check(mi.ns.UI.Main.current == "board" and not mi.has_button("Delete"), "admin opens the board, without Delete")
mi.shot("11_admin_board")

print("== 8. offline member: request waits, admin approves, data arrives at login")
world.login(th)
world.wait(12, 0.2)
th.slash("")
th.click("Ask to join")
th.click("DPS")
th.click("Send request")
world.wait(3)
world.logout(th)
world.wait(1)
mi.click("Accept")
world.wait(4)
check(F(THORN) in [n for n in mi.managed()[gid].members.keys()], "admin approved Thorn")
check(F(THORN) in [n for n in k.managed()[gid].members.keys()], "leader's copy follows the admin's change")
check(mi.managed()[gid].members[F(THORN)].profile is None, "no data yet: Thorn is offline")
world.login(th)
world.wait(30, 0.2)
check(th.joined()[gid].status == "member", "Thorn learns he was accepted when he logs in")
check(k.managed()[gid].members[F(THORN)].profile is not None, "Thorn's data reaches the leader after login")

print("== 9. leaving, closing, archive, delete")
mi.view("board")
ly.click("Volver")
ly.click("Salir")
ly.click("Salir", 2) if ly.has_button("Salir") else None
world.wait(4)
check(HEALER_K not in [n for n in k.managed()[gid].members.keys()], "Lyra left: gone from leader")
check(HEALER_K not in [n for n in mi.managed()[gid].members.keys()], "Lyra left: gone from admin")
k.click("Close group")
world.wait(4)
check(k.managed()[gid].status == "c", "group closed")
ly.click("Grupos abiertos")
check("Thursday raid" not in ly.text(), "closed group not listed for others")
k.click("Archive")
world.wait(4)
check(mi.managed()[gid].status == "a", "archive reaches the admin")
k.click("Restore")
k.click("Delete")
k.click("Delete", 2) if k.has_button("Delete") else None
world.wait(4)
check(k.managed()[gid] is None, "deleted for the leader")
check(mi.managed()[gid] is None, "deleted for the admin")
check(th.joined()[gid] is None, "deleted for members")
check(k.ns.UI.Main.current == "manage", "after delete the window goes back to I manage")

print("== 9b. minimum level and minimum item level")
k.click("Create group")
cv = k.view("create")
k.click("5")
check(cv.minlvl.GetText(cv.minlvl) == "", "group of 5: no minimum level")
cv.name.SetText(cv.name, "Scholomance")
cv.minilvl.SetText(cv.minilvl, "50")
k.shot("02d_create_minilvl")
k.click("Create")
gid3 = None
for key in k.managed().keys():
    gid3 = key
check(gid3 is not None and k.managed()[gid3].minilvl == 50 and (k.managed()[gid3].minlvl or 0) == 0, "group saved with item level 50+ and no level")
check("iLvl 50+" in k.text(), "board shows iLvl 50+")
world.wait(4)
th.click("Open groups")
check("Scholomance" in th.text() and "iLvl 50+" in th.text(), "Thorn sees the group with iLvl 50+")
e3 = th.ns.Groups.Get(gid3)
ok3, why3 = th.ns.Groups.CanJoin(e3)
check(not ok3 and why3 == "ilvl", "Thorn (item level 25) cannot ask to join")
th.shot("13_open_ilvl_blocked")
mi.click("Open groups")
e3 = mi.ns.Groups.Get(gid3)
check(mi.ns.Groups.CanJoin(e3) is True, "Mira (item level 60) can ask to join")
k.click("Edit") if k.has_button("Edit") else None
if k.ns.UI.Main.current == "create":
    cv = k.view("create")
    check(cv.minilvl.GetText(cv.minilvl) == "50" and cv.minlvl.GetText(cv.minlvl) == "", "edit keeps item level 50 and empty level")
    k.click("Cancel")
k.click("Delete")
k.click("Delete", 2) if k.has_button("Delete") else None
world.wait(4)
check(k.managed()[gid3] is None, "second group deleted")

print("== 10. minimap button and settings")
mm = k.G.GuildMusterMinimapButton
check(mm is not None and mm.IsVisible(mm), "minimap button shown")
k.G.SIM.fireScript(mm, "OnClick", "LeftButton")
check(not k.main_shown(), "minimap click closes the window")
k.G.SIM.fireScript(mm, "OnClick", "LeftButton")
check(k.main_shown(), "minimap click opens it again")
k.G.SIM.fireScript(mm, "OnEnter")
k.shot("12_minimap", frame=k.G.Minimap, margin=60)
k.G.SIM.fireScript(mm, "OnLeave")
k.click("I manage")
before = k.G.GuildMusterDB.minimap.hide
k.click("Minimap button")
check(not mm.IsVisible(mm), "unticking 'Minimap button' hides it")
k.click("Send my data by itself when my gear changes")
check(k.G.GuildMusterCharDB.auto is False or k.G.GuildMusterCharDB.auto == 0 or not k.G.GuildMusterCharDB.auto, "auto update can be turned off")
k.G.GuildMuster_OnAddonCompartmentClick()
check(not k.main_shown(), "AddOns menu entry toggles the window")
k.slash("help")
check(any("/muster status" in m for m in k.chat()), "/muster help lists the commands")

print("== 10b. a leader stuck as 'request sent' in his own group (1.0.0) is fixed at login")
gid2 = k.ns.Groups.Create(k.lua.table_from({"name": "Stuck", "t": 1, "h": 1, "d": 3}))
k.joined()[gid2] = k.lua.table_from({"id": gid2, "leader": LEADER, "admins": k.lua.table(), "name": "Stuck",
                                     "roles": "T", "status": "pending", "asked": 1})
k.G.SIM.fire("PLAYER_LOGIN")
world.wait(15, 0.2)
check(k.joined()[gid2].status == "member" and k.managed()[gid2].members[F(LEADER)] is not None,
      "pending own request resolved after login")
k.slash("note probando add me")
check(any("NOTE probando add me" in k.G.GuildMusterDB.trace[i] for i in range(1, len(k.G.GuildMusterDB.trace) + 1)),
      "/muster note writes into the log")

print("== 11. no Lua errors, nothing unknown used")
for c in world.clients.values():
    errs = c.errors()
    check(not errs, "no Lua errors for " + c.name + (": " + "; ".join(errs[:3]) if errs else ""))
missing = {}
for c in world.clients.values():
    for kk, v in c.G.SIM.missing.items():
        missing[kk] = missing.get(kk, 0) + v
unknown = {}
for c in world.clients.values():
    for kk, v in c.G.SIM.unknown.items():
        unknown[kk] = unknown.get(kk, 0) + v
conflicts = set()
for c in world.clients.values():
    if c.G.SIM.conflicts:
        conflicts |= set(c.G.SIM.conflicts.keys())
check(not conflicts, "no text or frame anchored to two different heights" + (": " + "; ".join(sorted(conflicts)[:8]) if conflicts else ""))
print("globals read but not in the pretend game:", sorted(missing))
print("frame methods the stub does not know (ignored):", sorted(unknown))

print()
print("ALL PASS" if not failed else "FAILED: %d\n- " % len(failed) + "\n- ".join(failed))
sys.exit(1 if failed else 0)
