# Guild Muster Forever

Guild groups for WoW Forever. A leader creates a group with a composition (for example 2 tanks,
2 healers, 6 DPS). Guild members ask to join (only their name travels); once a leader or admin
accepts them, their AddOn sends their own gear, class, race, level, average item level and
professions to the group's leader and admins by hidden whisper. Managers place members into
tanks / healers / DPS. Assignments are symbolic and live only in the AddOn. Standalone: not
part of the Adventurer's suite. Interface in English or Spanish, following the game's language.

## Version 1.2.3

1.2.3 gathers everything since 1.2.2 (the work numbered 1.2.3 and 1.2.4 during testing was never
released on its own):

- Time picker: the hour and the minutes are boxes you can type in (any hour 0-23, any minute
  0-59; out of range goes to the nearest end). The - and + buttons step the hour by 1 and the
  minutes between 00 and 30.
- Minimum level: a new group of 10 or more starts at 60, a smaller one empty. It follows the
  size until you type in the box or clear it; editing a group keeps what it had.
- Minimum item level (optional): players whose average item level is lower cannot ask to join.
  Lists and boards show "iLvl N+". Only clients with 1.2.3 or later apply it.
- "Add me" in your own group puts you straight into the first role you picked that still has
  room (tank, healer, DPS), instead of "unassigned". Admins who add themselves too.
- In WoW Forever characters have a first name and a surname ("Kandros Blackcliff"), and the
  game's API hands the surname over where other versions put the realm. 1.2.1 and 1.2.2 treated
  it as a realm (1.2.2 even told characters apart by first name only, so "Jindo Shadowblade" and
  "Jindo Shadowmark" were one). Every character is now its full name, inside the AddOn and on
  the wire.
- Requests (and every other whisper) to guildmates with another surname never arrived: the
  roster reads "First Surname" and 1.2.2 squashed that into "FirstSurname". Whispers now go to
  "First-Surname"; if the game answers "no player named", they go once more as "First Surname".
  GetRealmName and GetNormalizedRealmName give "" in game, and the test bench does the same.
- The requests line on a group's board is always shown ("Requests: 0").

1.2.2: in game the realm names did not agree between hidden messages, the guild roster and
the realm functions, so every message was dropped as "not in guild" (even our own). Characters
are now told apart by name only (a guild rarely has two with the same name); the realm is kept
to whisper (using the roster's spelling) and for display. The step log notes the realm names
at login.

1.2.1: a guild can mix characters from several realms. Names now travel with their realm
("Luxhell-Khan"), so groups, requests and data reach guildmates of another realm (1.2.0 dropped
them). Everyone must update to 1.2.1. The chat prefix no longer reads "Guild Guild Muster Forever Forever".

Renamed from "Muster" in 1.2.0 (the name was taken on CurseForge): folder `GuildMusterForever`,
saved data `GuildMusterDB` / `GuildMusterCharDB`, message prefix `GuildMuster`. `/muster` still
works, and so does `/guildmuster`. Groups saved by 1.1.x are not carried over.

Open with `/muster`, the minimap button (drag it around the edge) or the game's AddOns menu.
Guild Muster Forever's own icon (a guild banner with the tank, healer and DPS signs) is in `Media/Icon.tga`;
it shows in the AddOn list, on the minimap button and as the window's portrait.

The window is built from the game's own pieces, like the Looking For Group window: portrait,
metal frame and title bar ("Guild Muster Forever"), subtitle "Guild group manager" with the version in small
print, red panel buttons, check boxes, input boxes, insets, and the three views as icon tabs
on the right side (hover a tab for its name; a number on it counts requests, "!" means a
leader asked for your data). Roles use the group finder's art: the round role icons with a
check box when you pick your roles, small role icons on the board, columns, rows and cards.
If the game ever lacks one of these templates or icons, Guild Muster Forever draws its own plain version.

- **Open groups**: groups of the guild that take requests. "Ask to join" picks the roles you
  play and sends only your name.
- **My groups**: groups you asked for or are in: status, when the leader last got your data,
  View (member list and places, no gear), Update (send now), Leave. A leader's "Ask for
  update" shows here as an orange note; nothing pops up while playing.
- **I manage**: groups you lead or help to run, with pending requests. "Create group" opens the
  form (name, size 5/10/20/25/40, one box per role with - and + (or the mouse wheel), when (type it, or pick a day on the
  calendar button and a time on the clock button: they only write text), note, minimum level).
  A loose "x" at the end of a text box empties it.
- **Board** (one group): requests with Accept / Reject, four columns (Tanks, Healers, DPS,
  Unassigned) with a card per member (class colour, level, item level, roles, data age).
  Drag a card to another column, click it for the gear, right-click for: move, view gear,
  make / remove admin (leader only), remove. Tools: Edit, Ask for update, Close / Reopen,
  Archive / Restore, Delete (leader only), Add me (join your own group).
- **Member sheet**: 17 items with icons, names in quality colour and item level (hover for the
  game's tooltip, shift-click to link), professions, roles, place buttons. **Verify**: target
  the player (or be grouped with them, close by), Guild Muster Forever inspects them and marks each item
  as same / different.
- Footer: automatic sending when gear changes (on by default, never in combat), show the
  minimap button.

Admins: the leader names them from a member's card. Admins see all gear and can accept, place
and remove; only the leader names admins and deletes. Managers keep full copies and sync them
(newest change wins). A removed admin's copy is deleted.

Commands left for checks: `/muster help`, `status`, `me`, `ping`, `minimap`, `reset`, `log`,
`note text`, `clearlog`.

## Step log

Guild Muster Forever writes every click, view change, group action, hidden message (in, out, to oneself)
and Lua error to `GuildMusterDB.trace` (last 4000 lines). The game writes it to
`WTF\Account\<ACCOUNT>\SavedVariables\GuildMusterForever.lua` on logout, exit or `/reload`.
`/muster note text` adds a marker line; `/muster clearlog` empties it.

Messages to oneself (a leader joining their own group) never go over the network: they are
handled inside the AddOn (1.0.1).

## How data travels

Addon messages (`C_ChatInfo.SendAddonMessage`, prefix `GuildMuster`), never visible in chat.
Each piece is `1~K~ID~i~n~data` (protocol, kind, message id, piece, total), at most 255
characters. A queue respects the documented allowance (10 messages, then 1 per second) and
waits while the game blocks addon messages (boss encounter, Mythic+, PvP match). Messages from
characters outside the guild are ignored.

Only group summaries go to the guild channel (`G`). Requests, approvals, profiles and the
managers' sync go by whisper. Whispers for someone offline wait in the outbox (saved per
character) and go out when that person shows up online. Message kinds are listed at the top
of `Groups.lua`.

Profile text: `c=CLASS;r=RACE;l=level;i=avg ilvl;p=skillId.rank.max,...;g<slot>=item string`,
sent as `q=groupId;o=roles;` + profile. 17 slots: no shirt, no tabard, no talents.

Saved data: `GuildMusterDB` (account: window position, minimap button, log switch) and
`GuildMusterCharDB` (per character: groups managed with members' data, groups seen, groups joined,
outbox, auto switch).

## Install

Copy the `GuildMusterForever` folder into `World of Warcraft\_forever_\Interface\AddOns` and enable it in
the AddOns list at character select.

## Tests

`python3 -I tests/uisim.py . <pictures folder>` (needs `lupa` and Pillow): four pretend
players with the whole AddOn and its windows (one with the Spanish client), hidden messages
carried between them, clicks on the real buttons, drag and drop, inspection, admins, an
offline member, delete; checks for Lua errors and badly anchored text; saves pictures.
`tests/templates.lua` stands in for the game templates (same child keys and anchors, simple
art); `MUSTER_NO_TEMPLATES=1` runs everything again with the plain-frame fallback.

## License

MIT, see `LICENSE`.
