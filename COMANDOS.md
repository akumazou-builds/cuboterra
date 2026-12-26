# Cuboterra world commands

Open local chat with **T** or **/**. Use **/help** for available commands,
**/help <command>** for usage, **Tab** to complete a permitted command name (including the `minecraft:` prefix), and the
up/down arrows for history. After the list appears, use Tab and Shift+Tab to cycle through matches. Down restores your draft at the end of history. The chat and its responses follow the selected
game language. Command keywords stay the same across languages.

| Command | Supported in Cuboterra |
| --- | --- |
| `/help [command]` | Command list or usage for one command. |
| `/gamemode <survival\|creative\|spectator> [@s]` | Changes the local mode. In an existing regular solo world, Spectator is a reversible visit from a safe standing point, not a conversion of the save. Spectator-only worlds remain separate. |
| `/defaultgamemode <survival\|creative>` | Remembers the suggested mode for **Saved Worlds → Info → New world with this seed**. The ordinary creation form lets you override it or cancel. No progress is copied and the source world, current mode and LAN guests are unaffected. |
| `/difficulty [peaceful\|easy\|normal\|hard\|challenging]` | Gets or sets the local difficulty. `challenging` is a Cuboterra tier. |
| `/time set <day\|noon\|night\|midnight\|ticks>` | Sets the absolute calendar and sky clock. Each 24,000 ticks is a day, starting at sunrise; named times set day zero, as in Java. |
| `/time add <ticks>`, `/time query <daytime\|day\|gametime>` | Adds calendar ticks, or reports time of day, the saved day (counting from zero), or elapsed active play time (20 ticks per second, excluding menus and temporary Spectator). Old worlds with no day recorded begin at day zero; their saved local time is preserved. |
| `/weather <clear\|rain\|thunder\|drizzle\|snow>` | Forces the selected weather; no duration argument. |
| `/give [@s] <id\|item> [1–64]` | Adds to the local inventory. Use a Cuboterra numeric ID or a supported name such as `apple`, `minecraft:oak_planks`, `stone`, or `shield`. |
| `/clear [@s] [item] [maxCount]` | Removes matching items, including equipped slots. Specifying an item and count `0` counts matches without removing anything. |
| `/enchant [@s] <protection\|sharpness\|feather_falling> [level]` | Applies Protection I–IV to armor or Sharpness I–V to swords in the active hand. Feather Falling I–IV applies to boots and reduces actual fall damage by 12% per level when equipped (48% at IV), without changing combat, the safe-fall threshold or wear. Enchantments cannot be downgraded by this command. |
| `/effect give @s <effect> [seconds] [amplifier]` | Applies one of the effects below. Defaults: 30 seconds and amplifier 0 (level I). Bounds: 1–3600 seconds, amplifier 0–4. |
| `/effect clear @s [effect]` | Clears one matching command effect, or all command effects if no name is given. Does not clear potions from the brewing system. |
| `/random <value\|roll> <min..max>` | Draws a local integer from the inclusive range, limited to −1,000,000 through 1,000,000. A single integer is also accepted. No named sequences or reset command. |
| `/damage @s <amount> [generic]` | Applies up to 1,000 damage points through the local player's health system. Existing invulnerability, Ward, Resistance and Creative rules still apply. |
| `/kill [@s]` | Ends the local player's life through the normal death flow, including in Creative. Does not target other players or mobs. |
| `/tp [@s] <x> <y> <z>`, `/teleport` | Absolute or relative `~` coordinates, loaded and unobstructed destinations only. Example: `/tp @s ~ ~8 ~`. |
| `/setblock <x> <y> <z> <block> [keep]` | Places one simple block in loaded outdoor air, in solo Creative. |
| `/fill <x1> <y1> <z1> <x2> <y2> <z2> <block> [keep\|outline]` | Same rules as `/setblock`; checks a region of at most 128 cells. `outline` places only the shell. |
| `/clone <start xyz> <end xyz> <destination xyz> [masked\|filtered <block>\|replace] [normal]` | Copies simple blocks without changing the source. Default/explicit `masked` ignores air; `filtered` copies only the chosen block. Explicit `replace` also copies air over simple blocks; destination must be loaded, above natural terrain, and free of protected/special blocks. |
| `/rotate <@s\|@p\|@a> <yaw pitch\|facing x y z>` | Rotates the local player's view using Java angles or a target coordinate. Supports relative `~` values; does not move the player or rotate a vehicle. |
| `/particle <marker\|heart\|snowflake> [x y z [dx dy dz speed count [normal]]]` | Spawns a short-lived real visual effect nearby (at most 24 particles, four bursts). `marker` is Cuboterra's own construction marker. |
| `/locate structure village`, `/village` | Reports the starting village if the world has one. |
| `/fillbiome <x1 0 z1> <x2 127 z2> <biome> [replace <biome>]` | Recolors and reassigns native biome columns in a loaded Creative solo area. The full height is required; up to 64 columns per command or 512 overrides per world. Saves separately from terrain blocks. Changes foliage/grass tint and ordinary biome lookups, not procedural ground, regional weather, cave biomes, or quest biomes. Reapply the generated biome to remove an override. |
| `/locate biome <id>` | Samples native biomes on a 64-block grid up to 1,536 blocks away; reports the nearest matching sample by horizontal distance, not the exact boundary. Does not load chunks or move the player. Try `cuboterra:lavender_fields` or `minecraft:cherry_grove`. |
| `/pos`, `/seed`, `/list` | Reports your position, world seed, or the local player count. |
| `/lightning [x z]` | Strikes a loaded column. |
| `/save`, `/save-all [flush]` | Saves metadata, modified chunks and entities in the local world; `flush` reports completion after the same synchronous writes. No stronger operating-system power-loss guarantee. |
| `/save-off`, `/save-on` | Pauses or resumes periodic checkpoints for this ordinary solo session only. F3 shows when paused. A checkpoint already in progress must finish first; manual saves, exit saves and data-integrity writes still run. Resets on world reopen. |
| `/version` | Reports the loaded Cuboterra project version and the actual Godot runtime version. |
| `/tick query` | Displays Godot's configured physics frequency, physics and frame time monitors, FPS, and live chunk counters. No rate changes, freeze, step, or sprint. This is not a measured TPS trace. |
| `/debug start`, `/debug stop` | Profiles up to 15 seconds of the terrain main thread, with mean and peak for chunk integration, mesh upload/view work, terrain simulation and job dispatch. Only records while requested; stop displays the saved-in-session summary. No disk log, worker profiling, GPU timing, or arbitrary function traces. |
| `/perf start`, `/perf stop` | Records up to ten seconds of local gameplay loop intervals and sampled peak physics time. Paused intervals are skipped. Shows the mean, peak and number of intervals at least 50 ms. Replaces the numeric local report at `user://diagnostics/perf_latest.json`; no upload, coordinates, saves, per-subsystem profiling or GPU present timing. |
| `/waypoint list`, `/waypoint modify @n[type=horse] <style set cuboterra:locator\|style reset\|color ...>` | Shows a direction and distance badge for one loaded horse or pony within 48 blocks. Color uses a named color, `hex RRGGBB` or `reset`. Drops on unload, death or leaving the world. Does not change animals, survive reopening, or share waypoints over LAN. |
| `/dialog show @s <id>`, `/dialog clear @s` | Opens or closes a real solo panel. Built-in IDs are `cuboterra:field_guide` and `cuboterra:world_status` (mode, local time, coordinates). Close with the button, Escape or the command; the world is not paused. No custom content, actions, other players or saved dialogs. |
| `/say <message>`, `/me <message>` | Writes to the local chat and HUD. |

### Public Minecraft profile lookup

**Godot recording.** Use `/jfr start` in a regular solo world, reproduce the
slowdown, then use `/jfr stop` (or wait up to 20 seconds). It replaces
`user://diagnostics/jfr_latest.json` with a per-second frame timeline, excluding
pauses. The JSON records timing, hitch counts and samples of engine counters,
not player/world data or JVM events. It does not replace the existing `/perf`
report. A failed or cancelled recording leaves the previous report intact.

`/fetchprofile name <player>` or `/fetchprofile id <uuid>` sends the
entered public identifier to the official Mojang service and displays
the matching canonical public name and UUID in the current local chat.
The service sees the connection address like any HTTPS site. Internet
is required; the bounded query is made only by submitting the command in
a regular solo world. No requests on startup, from Tab or help, in LAN,
or through functions, schedules or `/execute`.
The lookup does not authenticate the player, import skins or heads,
summon an avatar or link an account to a world. No response is saved.

### LAN team chat

In a compatible invitation-based TLS lobby, the host can use
`/team add <id>`, `/team list`, `/team join <id> <guest-id|@s>`,
`/team leave <guest-id|@s>`, and `/team remove <id>`. Use `/list`
for current guest IDs. `@s` is the host in this LAN administration syntax.

`/teammsg <message>` and its alias `/tm <message>` deliver plain text
only to the sender and connected teammates. The host relays messages and
can read them at the transport level; this is not guest-to-guest
end-to-end encryption. The lobby does not have a public chat.
Only the host can grant or revoke **team organizer** using
`/op <guest-id>` and `/deop <guest-id>` on an admitted compatible guest.
The organizer can request only `/team join <id> <guest-id>` and
`/team leave <guest-id>` for a different, ordinary, compatible guest.
Organizers cannot target themselves, the host or another organizer, and
cannot create or delete teams, grant roles, change admission, moderate,
save, stop the lobby or run solo commands. Leaving or reconnecting clears
the grant; revoking the grant does not change team assignments already
made. The host checks permission when handling each request.

Team assignments last only for the current connection/session: reconnecting
requires the host to assign the visitor again, and reopening the lobby
starts with no teams. Older clients still use compatible private messages
but cannot join team chat. This does not change solo teams, combat,
nameplates, selectors or the world save.

### Opening LAN setup from solo

**LAN address moderation.** In a secure invitation room, the host can submit
`/ban-ip <IPv4>` or `/pardon-ip <IPv4>` using an address they already know.
Banning removes matching connected guests after their checkpoints and denies
new connections from that address. Everyone sharing the address is affected.
These blocks are cleared when the room closes. The command arguments do not
enter chat output or history, and no addresses are shown in `/list` or
`/banlist`. Use `/ban` for persistent, profile-based moderation.

**LAN transfer.** As a guest in a secure compatible LAN room, enter only
`/transfer` and fill in the private confirmation window. You must have used
that same individual invite during a normal join to the destination first.
The destination receives your existing LAN profile. Your original room stays
active until the destination has authenticated and admitted you; no inventory,
position or world data is sent from your original room. Hosts cannot redirect
guests. See [the transfer guide](COMANDO_TRANSFER_DESIGN.md).

`/publish [port]` opens the host-only panel in a regular solo world. Select **Share Terrain** to checkpoint the solo save and host a separate invitation-only copy of its terrain, including saved builds and excavations. No listener starts before confirmation; unsupported terrain or a failed save stops the process. The LAN copy has its own save and can be reopened from the normal LAN menu. Inventories, creatures and progression do not carry over. No guest, spectator or function execution can use this command.

### LAN host controls

The local LAN command box opens with **T** or **/**. The host can use
`/list` (temporary connection IDs only) and `/kick <guest-id>`. Kicking
disconnects the selected guest after saving the last known position when
applicable. `/stop` checkpoints once and closes the entire room; a failed
checkpoint leaves the room open. An invitation-based persistent world also
supports `/ban <guest-id>`, `/banlist` and `/pardon <ban-id>`, using opaque
receipts for authenticated profiles. No IPs or stable profile keys are shown.

Persistent invite-based LAN hosts also have `/whitelist on|off|list`,
`/whitelist add <guest-id>` (choose a currently connected visitor from
`/list`), and `/whitelist remove <allow-id>`. A valid invite is still
required; ban rules still take precedence. Enable only after adding the
intended visitors. Changes affect future connections, not connected
visitors (use `/kick` separately). `list` shows only opaque
`allow-000001`-style receipts. Allowlist and bans persist on the host.
An older host build that does not recognize persisted allowlist rules
refuses to open that LAN world rather than ignoring its rules.

`/setidletimeout <0–120>` is host-only and applies only to this session.
Zero disables it (the default). Meaningful accepted movement, horizontal
turning and confirmed construction reset the timer; heartbeat packets and chat
do not. Guests stay connected if the automatic checkpoint fails; retries for
that guest wait for movement, construction or a timeout reconfiguration.

Compatible TLS hosts and guests can use `/msg <host|guest-id> <message>`
(`/tell` and `/w` are aliases). Only the target sees the literal message in
the game. TLS protects transit to and from the host, but the host relays
plaintext and can read it; this is not encrypted end-to-end between guests.
Older compatible peers can still join; they cannot send or receive these
messages. Guest chat grants no access to host moderation or other world
commands.

### Experience

- `/experience add @s 7 points` (or `/xp add @s 7`) adds points.
- `/xp add @s 3 levels` adds levels; negative values subtract.
- `/xp set @s 12 levels` sets the level. `/xp set @s 5 points` sets
  progress within the current level and must fit that level's bar.
- `/xp query @s points` and `/xp query @s levels` report progress and level.
  `@p` and `@a` select the same local player in solo.

In Survival, proper extraction of coal (1 XP), diamond/deborita (5 XP),
player kills of regular hostiles (5 XP) and recorded boss victories (25 XP)
grant XP. Points, levels and the HUD are saved for the regular solo world;
there are no XP orbs, XP is retained on death, and the book quests and
enchanting recipes are unchanged. Creative awards no gameplay XP.
The level ceiling is 10,000; the absolute command amount is capped at 1 billion.

### Visit a regular solo world as Spectator

Stand on clear, dry ground outside a boss encounter and use
`/gamemode spectator` to fly through blocks without interacting or picking up
items. Health, effects and the recorded play clock stay frozen during the visit; ordinary world
simulation continues. Use `/gamemode survival` or `/gamemode creative`
to return to the entry point if it is still available. If it is unloaded or
blocked, the command keeps you in Spectator rather than placing you in a block.
Saving during the visit records the original mode and entry point, not the
camera. Reopening normally resumes there; an invalid entry falls back to spawn.
In this temporary mode, `/spectate` can follow one nearby creature. It does not
change dedicated Spectator, LAN or Hunger Games worlds.

### World border

`/worldborder center ~ ~` centers the square on your current position.
`/worldborder set 64` gives it a 64-block diameter; `/worldborder add -8`
reduces it to 56, and `/worldborder get` reports the current diameter.
A new or older world has no active border until you configure one; before
that, `get` reports its default diameter of 60,000,000.

The border constrains ordinary unmounted movement on the horizontal plane,
including walking, swimming, jumping and Creative flight. Moving the
border does not forcibly move the player; a player outside can move back
toward it. Teleports, mounts, mobs and block edits are unaffected.
No animated resize, damage, visual wall or warning settings are supported.

### Additional solo world commands

| Command | Implemented behavior |
| --- | --- |
| `/attribute <@s\|@p\|@a> movement_speed <get [scale]\|base get [scale]\|base set <value>>` | Reads or changes the persistent solo land-movement attribute (default 0.100, allowed 0.025–0.200). `get` includes Speed/Slowness; `base get` excludes them. Walking, sneaking and sprinting use it. Flight, swimming and mounts do not. |
| `/ride @s mount @e[type=horse,limit=1,sort=nearest]`, `/ride @s dismount` | Selects the nearest visible horse, boat or minecart of the specified type within five blocks. Native seat, saddle and rail rules still apply. Dismount requires a dry, clear site nearby. Does not move another rider. |
| `/tellraw <@s\|@p\|@a> {"text":"Hello"}` | Displays literal text in the local chat and HUD. Supports a quoted string or a single structured text component; no rich styling, links, actions or remote recipients. |
| `/spreadplayers <x> <z> <spreadDistance> <maxRange> false @s` | Teleports the local player to a random dry, clear loaded surface within the square and the active world border. Supports relative X/Z and ranges 1–32. Separation is validated but has no effect with one player. No teams, `under` or force-loading. |
| `/stopwatch <create\|restart\|query\|remove> <id> [scale]` | Named persistent local timers, up to 16 per world. Count world play time, not time in menus or outside the world. Only `query` accepts a decimal multiplier; without one, results are seconds. |
| `/loot give @s loot cuboterra:village_chest` | Rolls the ordinary village household chest table (apples, thread and torches). Gives all results or none if the inventory lacks space. Does not change physical chests, grant quest items, or accept other tables. |
| `/data get entity @s [path [scale]]` | Reads public in-game player fields `Health`, `foodLevel`, `XpLevel`, `Pos` and `Rotation`. Numeric list indexes and decimal scaling are supported. No arbitrary paths, storage, blocks or changes. |
| `/place feature cuboterra:giant_mushroom [x y z]` | Places the original procedural giant mushroom on exposed grass, dirt or mycelium, in loaded outdoor air with clearance, only in solo Creative. No overwrite, templates, or other features. |
| `/advancement <grant\|revoke> @s <only <id>\|everything>` | Updates the three persistent solo milestones `cuboterra:first_pickup`, `cuboterra:first_craft`, and `cuboterra:first_build`. They are also earned by ordinary Survival play and appear in Statistics. No boss, item, XP or quest rewards. |
| `/recipe <give\|take> @s <output-item\|*>` | Adds/removes permanent bookmarks in the real recipe guide, showing regular crafting recipes even without ingredients. This does not change what can be crafted, unlock quests, or grant items. |
| `/spectate [@e[type=<type>,limit=1,sort=nearest]]` | During a temporary solo spectator visit, follows a visible horse, rabbit, deer, zombie or skeleton within 8 blocks with an over-the-shoulder camera. Detaches with no argument or on losing the target; no control of the creature, multiplayer, or saved camera target. |
| `/forceload <add\|remove> <x> <z> [<toX> <toZ>]`, `/forceload query [<x> <z>]`, `/forceload remove all` | Retains up to four already-streamed chunks in RAM for this session. Out-of-range chunks retain data only: no mesh, simulation, distant render, forced generation or teleport. Removing a pin does not remove terrain and reopening clears all pins. |
| `/test run <cuboterra:id> [1–4]` | Runs bounded native checks in disposable in-memory fixtures: `craft_sticks`, `craft_full_cursor` and `chunk_column` under the `cuboterra:` namespace. Reports measured elapsed time and assertions. `diagnostic_failure` intentionally fails to show expected/actual output. No real-world changes, imports or arbitrary assertions. |
| `/datapack list [enabled\|available]`, `/datapack <enable\|disable> cuboterra:routines` | Controls the one built-in routine pack per world, enabled by default. Clear pending schedules before disabling. While disabled its functions and new schedules are blocked. No imports, creation, arbitrary code, or load-order flags. |
| `/reload` | Rebuilds the runtime catalog from the six bundled solo routines. Uses no file paths or external packs, does not execute any routine, and preserves pack state and pending schedules. |
| `/function <id>` | Runs a bounded built-in solo routine. IDs: `cuboterra:camp_dawn` (set dawn without resetting the calendar and clear weather), `cuboterra:survey` (position, village, seed), `cuboterra:gear_check` (state and XP), `cuboterra:surface_delta` (signed blocks above the natural surface in a loaded column), `cuboterra:clock_ticks` (current daylight ticks), and `cuboterra:camp_clock` (prepare camp, then return its native daylight ticks). No external scripts, user-authored functions or function tags. |
| `return <integer>`, `return fail`, `return run <query-or-function>` | Stops the active built-in routine. Signed 32-bit integers (including zero) count as success. Explicit failure, a rejected query, or a child routine with no result returns failure and zero. The typed query forms are score, time and XP reads or an approved child function. A plain child call does not exit its parent. Chat cannot execute `/return` directly or via `/execute run`; built-in nesting is capped at four function frames and shares a 64-step budget per invocation. |
| `/schedule function <id> <time>[t\|s\|d] [append\|replace]`, `/schedule clear <id>` | Schedules one bundled routine using the saved world play clock. Default is replace; append holds more runs and clear removes all runs for that routine. Maximum 16 queued runs. A tick is 1/20 second; `d` is always 24,000 ticks, independent of the world’s daylight speed. Does not advance when paused, closed or temporarily spectating. |
| `/summon <entity> [x y z]` | Spawns an actual creature nearby or at finite absolute/relative coordinates in a free, loaded area (48-block limit). Sheep, cows, oxen, horses, ponies, rabbits, deer, bees, squirrels, snow guardians, zombies and skeletons. Passive animals use existing persistence; hostiles follow normal despawn. No arbitrary entity data. |
| `/setworldspawn [x y z]`, `/spawnpoint [@s] [x y z]` | Set the world or personal respawn anchor on a loaded dry floor. Death tries personal, then world, then the original location if blocked; opening a world alive does not move the player. |
| `/gamerule [rule] [true\|false]` | Persistent rules: `advance_time`, `advance_weather`, `natural_health_regeneration`, `spawn_mobs`, `spawn_monsters`, `fall_damage` and `immediate_respawn`, with their `minecraft:` or legacy names. Disabling natural healing does not suppress effects. Spawn rules affect new natural wildlife/hostiles, or only natural hostiles, respectively. Living creatures, summons, breeding and restored animals are not removed or blocked. Human residents and bosses are separate. Turning `fall_damage` off preserves landing feedback and combat damage. `immediate_respawn` is off by default; when on, ordinary solo death starts the native respawn flow without requiring the respawn button. If there is no safe point, the death screen remains available. Keep-inventory/drop rules are unchanged. |
| `/worldborder <get\|set <diameter>\|add <delta>\|center <x> <z>>` | Gets or changes the persistent horizontal world border in regular solo worlds. Diameter 1 to 60,000,000 blocks; each center axis ±29,999,984. Center accepts `~` offsets. |
| `/item replace entity @s <slot> with <item> [count]` | Replaces one actual inventory/equipment slot; `air` clears it. Or use `from entity @s <slot>` to copy an existing stack, including its durability, enchantments and artwork. No block targets or item components. |
| `/team <add\|list\|remove\|join\|leave\|modify> …` | Up to 12 persistent solo display groups, with `@s` as the only member. Named color and literal display name/prefix/suffix show in the HUD and chat. No PvP, collision, remote recipients or cross-world membership. |
| `/tag <@s\|@p\|@a> <list\|add <tag>\|remove <tag>>` | Persistent local player tags (max 64). Selectors can filter the player with `tag=` or `tag=!`. |
| `/scoreboard objectives add <id> <dummy\|trigger> [label]` | Persistent objectives. Also `list`, `remove`, `modify <id> displayname <label>` and `setdisplay sidebar [id]`. |
| `/scoreboard players <set\|add\|remove\|get\|reset\|list\|operation\|enable> …` | Real signed 32-bit scores for the local player and named counters. Arithmetic and swap supported. At most 32 objectives and 64 holders each. |
| `/trigger <objective> [add\|set <value>]` | A trigger objective must be enabled using `/scoreboard players enable @s <objective>` for each invocation. |
| `/execute <if\|unless> score <holder> <objective> matches <range> [run <command>]` | Check a score or compare two score holders with `=`, `<`, `<=`, `>`, `>=`. Also supports `if/unless entity @s[tag=<name>]`. Runs a supported command only when its condition passes; nesting limited to four. No selector or position execution contexts. |
| `/execute <if\|unless> <loaded\|block\|biome> <x y z> [id] [run <command>]` | Tests the active simulation area or the actual loaded block or biome. An unloaded block or biome is an error, even with `unless`; the check never generates chunks. No tag or block-state predicates. |
| `/execute <if\|unless> stopwatch <id> <seconds-range> [run <command>]` | Compares the saved stopwatch's active play seconds to an inclusive exact, open-ended, or closed decimal range. |
| `/execute <if\|unless> function <id> [run <command>]` | Runs a curated routine once. Only a successful, nonzero result matches `if`; a valid zero, no return, or explicit failed return passes `unless`. Malformed continuations and disabled packs never invoke the routine. |
| `/execute store <result\|success> score <holder> <objective> run <query>` | Stores a typed value in the real scoreboard. Supports `scoreboard players get`, `time query <daytime\|day\|gametime>` and `experience query ...` (or `xp`). Also accepts a bundled `function <id>` after checking the destination. `surface_delta`, `clock_ticks`, and `camp_clock` return typed values: a valid zero is success and failure stores zero; routines without a typed return leave the score unchanged. Unsupported arbitrary query actions never run. |
| `/title <@s\|@p\|@a> <title\|subtitle\|actionbar> <text>` | Shows text in the real HUD. Also supports `times <fadeIn> <stay> <fadeOut>`, `clear` and `reset`. Plain text and literal JSON/SNBT text, not rich components. |
| `/bossbar <add\|remove\|list\|get\|set> …` | Persistent custom HUD bars: name, max, value, visibility, color, style and solo viewer. Add a viewer with `/bossbar set <id> players @s`. |
| `/playsound <sound> <source> @s [x y z [volume [pitch]]]`, `/stopsound @s [source\|* [sound]]` | Plays Cuboterra sounds such as `cuboterra:craft` by name on the actual SFX bus. Supports local/spatial playback and stops matching command voices without interrupting normal sounds. No Minecraft sound assets. |

Examples:

```text
/scoreboard objectives add caves dummy Cave runs
/scoreboard objectives setdisplay sidebar caves
/scoreboard players add @s caves 1
/execute if score @s caves matches 1.. run title @s title Expedition started
/scoreboard objectives add clock dummy Day clock
/execute store result score @s clock run time query daytime
/dialog show @s cuboterra:world_status
/item replace entity @s weapon.mainhand with iron_sword
/enchant @s sharpness 5
/effect give @s slow_falling 60
/summon minecraft:horse ~2 ~ ~
```

Sharpness and Feather Falling are saved in optional stack fields. Earlier builds can open the
world but may discard the new enchantment data if they write the inventory back; use a copy
when testing older builds. The Creative catalogue and gameplay quests do not
require command-granted equipment.

Building commands accept dirt, stone, cobblestone, oak logs, oak planks,
polished stone, bricks, glass, and concrete (or their numeric IDs).
They never replace an existing block or edit underground. They reject a
box reaching an unloaded column, encounter barrier, occupied space, painting,
rail, or machine. They do not implement Minecraft's destructive replacement modes.

The clone source and destination must not overlap. Both regions must be
loaded, above natural terrain and at most 128 cells; the destination must be
empty and open to the sky. There is no `move`, `force`, cross-dimension cloning
or block-entity data copying. Filtered copies may skip unsupported source
blocks, but cannot duplicate their data. A protected or occupied destination,
including the air in front of multi-block paintings, is rejected. For example:

```text
/clone ~2 ~ ~2 ~4 ~2 ~4 ~8 ~ ~2 masked
/fill ~2 ~4 ~2 ~4 ~6 ~4 bricks outline
```

Available effect IDs: `speed`, `slowness`, `jump_boost`, `water_breathing`,
`resistance`, `regeneration`, `poison`, `slow_falling`, `instant_health`,
`instant_damage`, and `saturation`. Timed effects affect actual movement,
breathing, damage or health over time. Instant effects change health or
hunger immediately and have no lasting timer.
You can give an effect with a `minecraft:` prefix; this still uses
Cuboterra's game rules and duration limits. Timed command effects are
stored with the solo player and continue after reopening the world. The
Hunger Games and Spectator modes do not carry these command effects.

Portuguese aliases remain available, including `/ajuda`, `/vila`, `/hora`,
`/clima`, `/modo`, `/dificuldade`, `/dar`, `/raio`, and `/salvar`.
Existing `/hora dia|noite|0–23` and direct `/time 0–23` forms are unchanged.
Solo Spectator has a restricted command list; LAN cannot run world commands.
Living Hunger Games players still cannot run world commands.

See the [Java command coverage matrix](COMPATIBILIDADE_COMANDOS.md) for the pinned reference and missing systems.

These are Cuboterra commands inspired by
[Minecraft's documented game commands](https://www.minecraft.net/en-us/article/minecraft-commands).
See Mojang's [random syntax](https://feedback.minecraft.net/hc/en-us/articles/19703470383757-Minecraft-Java-Edition-1-20-2)
and [damage syntax](https://feedback.minecraft.net/hc/en-us/articles/13987663727757-Minecraft-Java-Edition-1-19-4)
for the original command behaviors.
This is not a Java Edition compatibility layer. Arbitrary components and
NBT, functions, command blocks, dimensions, teams, server administration,
and commands not listed by **/help** are outside this release.

Automated checks: `tools/check_chat_commands.gd` on Godot Standard 4.8.
Use a new disposable `XDG_DATA_HOME` under `/tmp`; never use a real save.
