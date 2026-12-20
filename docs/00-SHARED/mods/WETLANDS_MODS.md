# Wetlands (30000) mods

> Moved out of `AGENTS.md` on 2026-12-18. Authoritative list: `server/config/world-mt/original.world.mt`.

### Custom Wetlands mods
| Mod | Purpose |
|-----|---------|
| `wetlands_npcs` | Interactive NPCs (Star Wars + classic) with AI, voices, dialogs, dual model system |
| `wetlands_newplayer` | Grants the default privilege set on first join (replaces `default_privs`) |
| `wetlands_music` | Background music system |
| `wetlands_christmas` | Seasonal Christmas content |
| `wetlands_no_creeper` | Disables Creeper spawning (keeps other hostile mobs) |
| `wetlands_lastpos` | On rejoin, teleports returning players to their last logged-out position |
| `wetlands_contact` | `/gabo <message>` → direct HTTPS to the admin's Telegram bot or Discord webhook (no bridge). Rate-limited, child-safety filters, blinking HUD hint on join; player strings in **English** with `locale/*.es.tr` (international audience — exception to the Spanish-UI rule). Needs `secure.http_mods` + an out-of-git `worlds/original/wetlands_contact.conf`. See its `README.md` |
| `mcl_back_to_spawn` | `/back_to_spawn` teleport |
| `server_rules` | `/reglas` command, broadcast announcements |
| `mcl_custom_world_skins` | Custom player skin selector |
| `protector` | Protector Redo (TenPlus1, upstream 2026-07-19): place a block to protect a cube (radius 20, area grid shown 20 s), right-click shows the area and adds members; spawn protected within 20 nodes. Replaced the command-based `voxelibre_protection` (disabled) on 2026-09-16 |
| `voxelibre_tv` | In-game TV screens |

### Third-party mods
| Mod | Purpose |
|-----|---------|
| `worldedit` + commands + shortcuts | Building tools |
| `chess` | In-game chess (now the `ajedrez` module of `valdivia_gamer`, Valdivia only) |
| `celevator` | Elevator system |
| `automobiles_*` (lib, vespa, beetle, motorcycle, buggy) | Vehicles |
| `3dforniture` | 3D furniture |
| `mcl_decor` | Decoration blocks |
| `auto_road_builder` | Road building tool |
| `halloween_ghost`, `halloween_zombies` | Seasonal (activate in October) |
