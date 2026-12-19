# Minecraft Java command coverage

Reference: **Minecraft Java Edition 1.21.11**, pinned for repeatable
comparisons. This list was extracted from `reports/commands.json` generated
by the official Mojang server data generator (`--reports`). The report
has **90 top-level names**, including aliases and commands not
available in a normal solo session. The verified server SHA-1 was
`64bb6d763bed0a9f1d632ec347938594144943ed`. No Mojang code, game assets or
binaries are included in Cuboterra.

**88 of 90 names have a Cuboterra implementation.** Supported means
an actual, tested solo or LAN subset, not identical syntax or semantics. See
[the current signatures](COMANDOS.md). Cuboterra-only `/pos`, `/village`,
`/lightning` and `/save` do not count toward the Java list. Aliases do
not add capabilities. Unsupported commands are not exposed in `/help`.

## Already playable

`/advancement`, `/attribute`, `/bossbar`, `/clear`, `/clone`, `/damage`, `/data`, `/datapack`, `/debug`, `/defaultgamemode`, `/difficulty`, `/dialog`, `/effect`, `/enchant`, `/execute`, `/experience`, `/fetchprofile`, `/fill`, `/fillbiome`, `/forceload`, `/function`, `/gamemode`, `/gamerule`, `/give`, `/help`, `/item`, `/jfr`, `/kill`, `/list`, `/locate`, `/loot`, `/me`, `/particle`, `/perf`, `/place`, `/playsound`, `/random`, `/recipe`, `/reload`, `/return`, `/ride`, `/rotate`, `/save-all`, `/save-off`, `/save-on`, `/say`, `/schedule`, `/scoreboard`, `/seed`, `/setblock`, `/setworldspawn`, `/spawnpoint`, `/spectate`, `/spreadplayers`, `/stopsound`, `/stopwatch`, `/summon`, `/tag`, `/team`, `/teleport`, `/tellraw`, `/test`, `/tick`, `/time`, `/title`, `/tp`, `/trigger`, `/version`, `/waypoint`, `/weather`, `/worldborder`, `/xp`

`/return` is available inside bundled functions only. `/defaultgamemode` sets the suggested mode for an independent new solo world from this seed, not an active player or LAN join.

### LAN host only

`/ban`, `/ban-ip`, `/banlist`, `/kick`, `/pardon`, `/pardon-ip`, `/setidletimeout`, `/stop` and `/whitelist` are local to the host. Ban and allowlist management are only available in persistent invitation-based worlds. The existing `/list` also reports ephemeral guest IDs in the LAN host chat.

### LAN private messages

`/msg`, `/tell` and `/w` work for the host and compatible TLS guests. These are three names for the same feature, not three separate mechanics.

### LAN team messages

`/teammsg` and `/tm` are aliases for one private team feature. The host
assigns participants for the current invitation-based TLS session only.

### Limited LAN operators

`/op` and `/deop` let the host grant or revoke a connection-scoped team
organizer role. It is not a Minecraft operator level: only assigning
ordinary compatible guests to an existing team is allowed.

`/fetchprofile` uses the same name and UUID lookup forms as
[Minecraft Java 1.21.9](https://www.minecraft.net/en-us/article/minecraft-java-edition-1-21-9).
It displays only a public name and UUID and does not provide Minecraft's
skin, head or mannequin actions.

`/jfr start|stop` records a real Godot frame timeline in solo. It is counted
as a native diagnostic counterpart only: it is not Java Flight Recorder and
does not produce a JVM `.jfr` archive.

## Still missing or not counted

Cuboterra's `/publish [port]` opens the secure LAN lobby setup. It is not
counted as the Java command: it cannot share the current solo world. LAN currently
recreates its own world and does not stream arbitrary solo terrain edits, inventory,
or progression.

IP commands require the host to explicitly type an already-known IPv4 literal.
They do not show or list addresses and affect only this running LAN room. A
shared endpoint can affect multiple guests; persistent moderation remains profile-based.

`/transfer` is not available: the current client has one active LAN transport.
Leaving before the destination accepts would risk losing the current session.
See [the consent and handoff design](COMANDO_TRANSFER_DESIGN.md). Experimental fixtures validate an authenticated
reservation on a second LAN transport and byte-exact static voxel collision
from a bounded offline snapshot. Neither changes the available commands.

| Implementation group | Java names without an implementation |
| --- | --- |
| Server and diagnostics | `/publish`, `/transfer` |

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
