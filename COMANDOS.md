# Cuboterra world commands

Open local chat with **T** or **/**. Use **/help** for available commands,
**/help <command>** for usage, **Tab** to complete a command name, and the
up/down arrows for history. The chat and its responses follow the selected
game language. Command keywords stay the same across languages.

| Command | Supported in Cuboterra |
| --- | --- |
| `/help [command]` | Command list or usage for one command. |
| `/gamemode <survival\|creative> [@s]` | Changes your own game mode. Choose Spectator when creating a world. |
| `/difficulty [peaceful\|easy\|normal\|hard\|challenging]` | Gets or sets the local difficulty. `challenging` is a Cuboterra tier. |
| `/time set <day\|noon\|night\|midnight\|ticks>` | Sets the clock. Tick values follow a 24,000-tick cycle starting at sunrise. |
| `/time add <ticks>`, `/time query daytime` | Advances the clock, or reports ticks and time of day. |
| `/weather <clear\|rain\|thunder\|drizzle\|snow>` | Forces the selected weather; no duration argument. |
| `/give [@s] <id\|item> [1–64]` | Adds to the local inventory. Use a Cuboterra numeric ID or a supported name such as `apple`, `minecraft:oak_planks`, `stone`, or `shield`. |
| `/clear [@s] [item] [maxCount]` | Removes matching items, including equipped slots. Specifying an item and count `0` counts matches without removing anything. |
| `/enchant [@s] protection [1–4]` | Applies real Protection to armor in the active hand. It cannot downgrade a piece. |
| `/effect give @s <effect> [seconds] [amplifier]` | Applies one of the effects below. Defaults: 30 seconds and amplifier 0 (level I). Bounds: 1–3600 seconds, amplifier 0–4. |
| `/effect clear @s [effect]` | Clears one matching command effect, or all command effects if no name is given. Does not clear potions from the brewing system. |
| `/tp [@s] <x> <y> <z>`, `/teleport` | Absolute or relative `~` coordinates, loaded and unobstructed destinations only. Example: `/tp @s ~ ~8 ~`. |
| `/setblock <x> <y> <z> <block> [keep]` | Places one simple block in loaded outdoor air, in solo Creative. |
| `/fill <x1> <y1> <z1> <x2> <y2> <z2> <block> [keep]` | Same rules as `/setblock`; validates the entire box before placing up to 128 cells. |
| `/locate structure village`, `/village` | Reports the starting village if the world has one. |
| `/pos`, `/seed`, `/list` | Reports your position, world seed, or the local player count. |
| `/lightning [x z]` | Strikes a loaded column. |
| `/save`, `/save-all` | Requests saving the local world. |
| `/say <message>`, `/me <message>` | Writes to the local chat and HUD. |

Building commands accept dirt, stone, cobblestone, oak logs, oak planks,
polished stone, bricks, glass, and concrete (or their numeric IDs).
They never replace an existing block or edit underground. They reject a
box reaching an unloaded column, encounter barrier, occupied space, painting,
rail, or machine. They do not implement Minecraft's replacement modes.

Available effect IDs: `speed`, `slowness`, `jump_boost`, `water_breathing`,
`resistance`, `regeneration`, `poison`, `instant_health`, and `instant_damage`.
The first seven affect actual movement, breathing, damage or health over
time. Instant effects change health immediately and have no lasting timer.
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
This is not a Java Edition compatibility layer. Selectors beyond local
`@s`, tagged item data, functions, command blocks, dimensions, teams,
scoreboards, server administration, and commands not listed by **/help**
are not implemented by this pass.

Automated checks: `tools/check_chat_commands.gd` on Godot Standard 4.8.
Use a new disposable `XDG_DATA_HOME` under `/tmp`; never use a real save.
