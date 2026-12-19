# Minecraft Java command coverage

Reference: **Minecraft Java Edition 1.21.11**, pinned for repeatable
comparisons. This list was extracted from `reports/commands.json` generated
by the official Mojang server data generator (`--reports`). The report
has **90 top-level names**, including aliases and commands not
available in a normal solo session. The verified server SHA-1 was
`64bb6d763bed0a9f1d632ec347938594144943ed`. No Mojang code, game assets or
binaries are included in Cuboterra.

**52 of 90 names have a Cuboterra implementation.** Supported means
an actual, tested solo subset, not identical syntax or semantics. See
[the current signatures](COMANDOS.md). Cuboterra-only `/pos`, `/village`,
`/lightning` and `/save` do not count toward the Java list. Aliases do
not add capabilities. Unsupported commands are not exposed in `/help`.

## Already playable

`/advancement`, `/attribute`, `/bossbar`, `/clear`, `/clone`, `/damage`, `/data`, `/difficulty`, `/effect`, `/enchant`, `/execute`, `/experience`, `/fill`, `/gamemode`, `/gamerule`, `/give`, `/help`, `/item`, `/kill`, `/list`, `/locate`, `/loot`, `/me`, `/particle`, `/place`, `/playsound`, `/random`, `/recipe`, `/ride`, `/rotate`, `/save-all`, `/say`, `/scoreboard`, `/seed`, `/setblock`, `/setworldspawn`, `/spawnpoint`, `/spectate`, `/spreadplayers`, `/stopsound`, `/stopwatch`, `/summon`, `/tag`, `/teleport`, `/tellraw`, `/time`, `/title`, `/tp`, `/trigger`, `/weather`, `/worldborder`, `/xp`

## Still missing

| Implementation group | Java names without an implementation |
| --- | --- |
| World edits | `/fillbiome`, `/forceload` |
| Entities and gameplay | `/defaultgamemode`, `/tick`, `/waypoint` |
| Script and metadata | `/datapack`, `/function`, `/return`, `/schedule`, `/test` |
| Presentation and communication | `/dialog`, `/msg`, `/team`, `/teammsg`, `/tell`, `/tm`, `/w` |
| Server and diagnostics | `/ban`, `/ban-ip`, `/banlist`, `/debug`, `/deop`, `/fetchprofile`, `/jfr`, `/kick`, `/op`, `/pardon`, `/pardon-ip`, `/perf`, `/publish`, `/reload`, `/save-off`, `/save-on`, `/setidletimeout`, `/stop`, `/transfer`, `/version`, `/whitelist` |

## Order for further compatibility

1. Share coordinate, selector, permission and result handling before
   adding commands that target anyone other than the local player.
2. Add isolated tests around block and entity edits, save compatibility
   and bounds before enabling replacement, cloning, spawning or data edits.
3. Introduce new attributes, enchantment and effect mechanics with actual
   in-game behavior instead of silently accepting unsupported values.
4. Port execution, functions, scoreboards and UI commands over real
   Cuboterra systems. Keep server administration separate from solo
   commands and from an unprivileged LAN guest.

Official sources: [1.21.11 release notes](https://www.minecraft.net/en-us/article/minecraft-java-edition-1-21-11)
and [Mojang's version manifest](https://piston-meta.mojang.com/mc/game/version_manifest_v2.json).
