# AGENTS.md

**Canonical agent instructions for this repository — the single source of truth.**
Read directly by opencode, Codex, and other AGENTS.md-aware tools, and pulled into
Claude Code via the `@AGENTS.md` import in [`CLAUDE.md`](./CLAUDE.md). **Make all shared
edits here, not in `CLAUDE.md`.** Personal, machine-local overrides (not shared) live in
`CLAUDE.local.md`.

## Project Overview

Wetlands is a **Luanti (formerly Minetest) game server** — a creative, educational, kid-friendly environment. Custom mods promote animal care and non-violent exploration, while a dedicated PvP arena exists for opt-in combat. Public address: `luanti.gabrielpantoja.cl:30000` (Wetlands) and `:30001` (Valdivia).

## Repository Scope

This repo (`luanti-voxelibre-server`) owns **all** Luanti code, config, mods, landing page, and Luanti deployment files. Host-level infrastructure (nginx, Docker host, and SSL) is managed separately. **Never** put host-only infrastructure in this repository.

## Key Technologies

- **Runtime**: Docker Compose v2 (`docker compose`) on the VPS. Docker Compose v1 (`docker-compose`) may still be available locally; they are interchangeable here.
- **Container image**: `linuxserver/luanti:5.18.0-ls52` (Luanti 5.18.0), **pinned by tag** in all 5 `luanti-*` services — never `:latest`. Upgrade/rollback procedure: `docs/00-SHARED/operations/LUANTI_VERSION_UPGRADE.md`. Inside the container, the server user is `abc`. The image's default UID is 911, but `docker-compose.yml` overrides it via `PUID=1000 PGID=1000`, so files written by the container land on the host as UID 1000. On the Oracle VPS, UID 1000 is the `opc` account; the human SSH user (`<VPS_USER>`) has a different UID, so files created by the container are **not readable** by it unless permissions allow group/other access — and the container often creates dirs as `0700`, blocking `git pull`.
- **Base game**: VoxeLibre (MineClone2) v0.90.1 at `server/games/mineclone2/`.
- **Mod language**: Lua. No build system, no package manager, no tests — changes are validated by running the server and playing.
- **VPS**: Oracle Cloud Free Tier, ARM aarch64. SSH as `<VPS_USER>@<VPS_IP>` (a working SSH config / default key is assumed).
- **Deployment**: manual `git pull` on the VPS. There are **no GitHub Actions workflows** in this repo.
- **Ports**: 30000/UDP (Wetlands), 30001/UDP (Valdivia), 30002/UDP (67), 30003/UDP (CTF), 30004/UDP (Plano), 80/443 (landing page via nginx on the VPS).
- **UI language**: Spanish.

## File Structure

```
docker-compose.yml                   # Dual-service: luanti-server + luanti-valdivia
                                     # Plus backup-cron and Discord notifier sidecars
server/config/luanti-original.conf            # Wetlands authoritative config (see hierarchy below)
server/config/luanti-valdivia.conf   # Valdivia config (singlenode mapgen, no mobs)
server/games/mineclone2/             # VoxeLibre game files, shared by both worlds
server/mods/                         # Custom + third-party mods
server/worlds/original/              # LOCAL REFERENCE ONLY (gitignored, real copy is on VPS)
server/config/world-mt/              # Read-only mirror of each world's live world.mt (scripts/sync-world-mt.sh)
server/worlds/valdivia/              # Valdivia world (map.sqlite is ~480 MB, not in git)
server/skins/                        # Player skins (64x32 PNG)
server/landing-page/                 # HTML/CSS/JS for luanti.gabrielpantoja.cl
server/backups/                      # Tarball storage written by backup-cron (gitignored)
scripts/                             # Ops scripts (start, backup, sync, Arnis, etc.)
docs/                                # Public documentation (organized by world/port)
.env.local                           # Local secrets (gitignored)
```

## Configuration Hierarchy (CRITICAL)

There are two files that both list `load_mod_*` entries. Confusing which wins is the single most common source of "why doesn't my mod load" bugs.

| File | Role | Lives in git? | Edit where |
|------|------|---------------|------------|
| `server/worlds/<world>/world.mt` | **The gate.** To load, a mod needs `load_mod_X = true` here. An explicit line here always wins over the `.conf` | No, the live file is gitignored. There is a read-only mirror in `server/config/world-mt/<world>.world.mt` | On the VPS via SSH (sudo) |
| `server/config/luanti-<world>.conf` | Documents intent. **Not enough to enable a mod on its own** | Yes | This repo |

Rules (verified empirically, latest correction 2026-11-10):
- **To enable a mod, `world.mt` must contain `load_mod_X = true`.** The `.conf` alone does **not** turn a mod on, even when `world.mt` has no line for that mod.
  - Verified 2026-11-10 on Plano (30003): `load_mod_wetlands_mineclonia_fixes = true` existed only in `luanti-plano.conf`, Plano's `world.mt` had no `load_mod_*` lines at all, and the mod **did not load** (the TNT + campfire crash it patches happened again). It loaded only after the line was added to `worlds/plano/world.mt`. This disproves the old "the `.conf` is the default when `world.mt` is silent" rule, at least for enabling.
- **An explicit `load_mod_X` line in `world.mt` wins**, so `.conf = false` is **not** a kill-switch either.
  - Verified 2026-06-27: GAELSIN's `world.mt` had `load_mod_mcl_potions_hotfix = true` and the mod loaded despite `.conf = false`; the line in `world.mt` had to be flipped. (In Wetlands, whose `world.mt` had no line for it, `.conf = false` appeared to be enough. Don't rely on that.)
- **Rule of thumb: always edit both.** Use the `.conf` (git) so the intent is reviewable, and `world.mt` on the VPS (sudo; keep owner `1000:1000`, never chown `server/worlds` to the SSH user) because that is what actually takes effect. Then restart the container and **confirm the load in the logs**.
- **Confirming a load:** worlds run with `debug_log_level = warning`, so a mod's `minetest.log("action", ...)` **does not show up** in `docker logs`. To see "Loaded successfully", log it at `"warning"` level (as `wetlands_mineclonia_fixes` does), or test the feature in-game.

To enable a NEW mod (both files):
1. Add `load_mod_<name> = true` to `server/config/luanti-<world>.conf` and push via git.
2. Pull on the VPS.
3. Add `load_mod_<name> = true` to the world's `world.mt` on the VPS. Since `docker-compose.yml` bind-mounts `./server/worlds` into the container, the host file at `/home/<VPS_USER>/luanti-voxelibre-server/server/worlds/<world>/world.mt` **is** the container's file. One edit is enough:
   ```bash
   ssh <VPS_USER>@<VPS_IP> "echo 'load_mod_<name> = true' | sudo tee -a /home/<VPS_USER>/luanti-voxelibre-server/server/worlds/<world>/world.mt"
   ```
4. Restart the container and verify the load in the logs.
5. Refresh the mirror: `./scripts/sync-world-mt.sh <world>` and commit `server/config/world-mt/`.

To disable a mod: `load_mod_<name> = false` in the `.conf` (git) **and** in the world's `world.mt` on the VPS, restart, then refresh the mirror.

### No inline comments in `.conf` / `world.mt`
Luanti only treats a line as a comment when it **starts** with `#` (`Settings::parseConfigObject`). In `key = 15   # note` the value is the whole string `15   # note`, so a mod's `tonumber(minetest.settings:get(...))` returns nil and **silently falls back to its default**. Found 2026-11-10: `valdivia_transeuntes_max = 15  # ...` was really running at the mod default of 40 (and `por_jugador` at 12 instead of 5). Always put the comment on its own line above the setting.

### `world.mt` mirror in the repo (`server/config/world-mt/`)

- `server/config/world-mt/<world>.world.mt` is a **read-only snapshot** of each live `world.mt` (original, valdivia, 67, ctf, plano), refreshed with `./scripts/sync-world-mt.sh [world ...]` (requires `source .env`). Use it to see from the repo which mods each world actually loads and to diff against the `.conf`.
- **It never flows back to the VPS.** Edit the real `world.mt` over SSH, then sync the mirror. If the mirror and the `.conf` disagree, the mirror (= `world.mt`) is what the server does.
- **Why not version `server/worlds/<world>/world.mt` directly:** that path is the live, bind-mounted file. If it were tracked, every `git pull` on the VPS would overwrite it, or would get blocked because the VPS copy differs. Until 2026-11-10, `.gitignore` tracked `original/` and `valdivia/` that way, and both were stale relative to the VPS. They were untracked (`git rm --cached`, no files deleted) and the line `!server/worlds/*/world.mt` was removed from `.gitignore`.
- `server/config/world.mt` (old, from the 2025 config backup) is **not** the mirror and is not read by any server.

## Essential Commands

### Local

```bash
./scripts/start.sh                   # docker compose up -d
docker compose logs -f luanti-server
docker compose restart luanti-server
docker compose down
```

`./scripts/start.sh` currently calls `docker-compose` (v1). If you only have v2 installed, invoke services directly: `docker compose up -d luanti-server`.

### VPS deployment

```bash
# Standard flow: local → GitHub → VPS
git push origin main
ssh <VPS_USER>@<VPS_IP> "cd /home/<VPS_USER>/luanti-voxelibre-server && git pull origin main"
ssh <VPS_USER>@<VPS_IP> "cd /home/<VPS_USER>/luanti-voxelibre-server && docker compose restart luanti-server"

# Verify post-restart — ALWAYS use --since to avoid log noise
ssh <VPS_USER>@<VPS_IP> "docker logs --since='2m' luanti-voxelibre-server 2>&1 | grep -iE 'error|warning|my_mod'"
```

Container-written dirs break host-side `git pull` (container = UID 1000 `opc`, SSH user has a different UID). Short version:
- **Never `chown -R` the whole repo**, and never chown `server/worlds` or `server/config` away from `1000:1000` (symptom if you did: `Couldn't save env meta`; fix with `sudo chown -R 1000:1000 server/worlds server/config`).
- **Before every pull that touches `server/mods/`**, pre-chown the whole `server/mods` tree to the SSH user (safe: the container only reads mods). Even one container restart puts it back to `opc`, and an aborted checkout leaves a half-applied pull that blocks every later pull.
- **Recover a half-applied pull** only after `diff -q <(git show origin/main:"$f") "$f"` proves each flagged file equals the target; then `git restore` / `rm` and re-pull. Never `git reset --hard` or `git clean -fd`.

Full commands and recovery patterns: [`docs/00-SHARED/operations/VPS_GIT_PULL.md`](docs/00-SHARED/operations/VPS_GIT_PULL.md). The `/deploy` command follows it.

For Valdivia-specific ops (map.sqlite upload, generation, remap), see `docs/02-VALDIVIA-30001/`. **Before any offline `map.sqlite` surgery** (node remap, scan, `sqlite3` edits) `docker compose stop luanti-<world>` first, run the edit with `sudo` (world files are `1000:1000`; keep that owner), then restart — never mutate the SQLite while the container is live. Node-name remaps use the in-place, length-prefixed byte-replacement pattern in `scripts/remap-*.py` / `scripts/fix-*.py` (scan first with a read-only pass to confirm the exact stale node name before rewriting).

## Development Workflow

### Adding a new mod
1. Create `server/mods/<mod_name>/mod.conf` + `init.lua`. In `mod.conf` use `optional_depends`, not `depends` (see pitfalls below).
2. Add `load_mod_<mod_name> = true` to `server/config/luanti-<world>.conf`.
3. Test locally with `./scripts/start.sh` and monitor logs.
4. Commit + push.
5. On VPS: `git pull`, then `echo 'load_mod_<mod_name> = true' | sudo tee -a server/worlds/<world>/world.mt`, then restart and confirm the load in the logs. **Skipping the world.mt step is the #1 cause of "mod files exist but items are unknown"**: `luanti-<world>.conf = true` alone does not load a mod, even if `world.mt` has no line for it (verified on Plano 2026-11-10).
6. `./scripts/sync-world-mt.sh <world>` and commit the updated mirror.

### Modifying server config
Edit `server/config/luanti-original.conf` in this repo. Push, pull on VPS, restart. Do **not** edit the `.conf` directly on the VPS — it will be overwritten on the next pull.

## Current server settings (from `server/config/luanti-original.conf`)

Wetlands is **hard survival** since 2026-07-31 (admin `gabo` keeps privileges via whitelist):

- `creative_mode = false` (and `mcl_enable_creative_mode = false`)
- `enable_damage = true`
- `enable_pvp = false` — no PvP anywhere; the `pvp_arena` opt-in arena was retired.
- `only_peaceful_mobs = false` — hostile mobs spawn at night. Creepers are blocked separately by the `wetlands_no_creeper` mod.
- `static_spawnpoint = 655.1,18.5,243.9`
- `max_users = 20`

## New player privileges

VoxeLibre **ignores** `default_privs` in `minetest.conf`. Privileges for new players are granted by the `wetlands_newplayer` mod in `server/mods/wetlands_newplayer/init.lua` — the `PRIVS` table there is the source of truth. Edit that table to change the default privilege set; do **not** add `default_privs` anywhere.

## VoxeLibre critical pitfalls

Every one of these was hit for real. Full explanation, code and line references: [`docs/00-SHARED/mods/VOXELIBRE_PITFALLS.md`](docs/00-SHARED/mods/VOXELIBRE_PITFALLS.md). **Read it before writing mob, VoxelManip, damage or formspec code.**

- **Item names**: vanilla names don't exist (`default:stick` → `mcl_core:stick`, `default:book` → `mcl_books:book`, `farming:wheat` → `mcl_farming:wheat_item`). VoxeLibre spellings are not guessable (`mcl_core:stonebrick`, `xpanes:bar_flat`, `mcl_signs:wall_sign_oak`, `mobs_mc:zombie`): **grep `server/games/mineclone2/` before writing any name**. `mod.conf`: `optional_depends`, never `depends`; never `mcl_sounds`.
- **`mcl_mobs`**: `hp_min`/`hp_max` inside `initial_properties`; `do_punch`, not `on_punch`; immortality = `set_armor_groups({immortal = 1})` in `on_activate`.
- **Crashes the whole server** (`ServerError: AsyncErr`): incomplete vectors on Luanti 5.18 (always give `x`,`y`[,`z`]); `player:set_hp(hp, {type = "punch"})` without `object` (use `{type = "set_hp", from = "<mod>"}`); `minetest.get_content_id()` on an unknown node (resolve names in `register_on_mods_loaded`, keep fallbacks, `pcall`).
- **Custom-movement mobs** (`walk_chance = 0` + `do_custom`): set `jump = false` (else trampoline), `return false` from `do_custom` (else velocity zeroed every second), memoize `set_animation` ranges, and set `frame_speed_multiplier` on the instance in `on_activate` for slow mobs.
- **VoxelManip** skips `on_construct`: place chests/signs with `minetest.set_node` after `write_to_map`. Backups of a bulldozed region store node **names** + `param2` (never content IDs) in the world dir, and cleanup restores them instead of filling with air.
- **`diggable = false` is ignored**: indestructible needs `groups = {unbreakable = 1, indestructible = 1, unmovable_by_piston = 1}` + `can_dig = false` + empty `on_blast`.
- **Renamed/removed mods** leave orphan entities: register `":old_mod:entity"` stubs that replace themselves on activation.
- **Formspecs** can't open URLs server-side and have no read-only copyable text: use a QR `image[]` + an editable `field[]` fallback.
- **Nuclear config** (out-of-band game-rule override): `./scripts/apply-nuclear-config.sh`, see `docs/00-SHARED/config/02-NUCLEAR_CONFIG.md`.

## Texture & asset rules

1. **Never change `docker-compose.yml` volume mappings for mods** (reshuffles texture IDs, corrupts textures on existing chunks).
2. **Never install heavy-texture mods** (motorboat, biofuel, mobkit) without testing locally first.
3. **Back up before mod changes** (`cp -r server/worlds server/worlds_BACKUP_$(date +%Y%m%d)`; `backup-cron` also runs every 12h).
4. **Never name textures with VoxeLibre base names**; always prefix (`wetlands_npc_*.png`).
5. **Formats are not interchangeable**: player skin 64×32 (`mcl_armor_character.b3d`), villager 64×64 in Minecraft villager UV (`mobs_mc_villager.b3d`, recolor via `server/mods/wetlands_npcs/tools/generate_textures.py`, never draw from scratch). Never use `mobs_mc_zombie.b3d` for humanoids.
6. **Downloaded 64×64 skins have two layers**: convert with `python scripts/convert-skin.py` (or `./scripts/fetch-skin.sh`), **never** `img.crop((0, 0, 64, 32))`. Keep the 64×64 original.
7. **Valdivia NPC skins**: `server/skins/skins.json` is the single source of truth (`python scripts/rebuild-skins.py [--check]`); every new skin gets a row there. `wetlands_npcs` is not in the manifest yet.

Details (dual NPC model system, converter fallback, skin sites that 403, history): [`docs/00-SHARED/mods/TEXTURES_AND_SKINS.md`](docs/00-SHARED/mods/TEXTURES_AND_SKINS.md) and `docs/00-SHARED/mods/SKIN_SOURCES.md`.

## Multi-world architecture

| World | Container | Port | Config | Purpose |
|-------|-----------|------|--------|---------|
| Wetlands | `luanti-voxelibre-server` | 30000/UDP | `luanti-original.conf` | Main world — hard survival, no PvP, compassionate / plant-based identity |
| Valdivia | `luanti-valdivia-server` | 30001/UDP | `luanti-valdivia.conf` | Real-world recreation of Valdivia, Chile from OpenStreetMap (Arnis PR #808) |
| 67 | `luanti-67-server` | 30002/UDP | `luanti-67.conf` | Mineclonia (no es VoxeLibre) **supervivencia** desde 2026-12-17: semilla `apple`, `singlenode` → `mcl_levelgen` (terreno Minecraft-fiel), daño, mobs hostiles de noche, PvP, fuego y TNT activos. Reemplazó a GAELSIN (VoxeLibre, archivado en el VPS como `server/worlds/gaelsin_OLD-20261217`). Mods: `wetlands_mundos`, `wetlands_mineclonia_fixes`, `wetlands_contact`, `valdivia_aviso_entrada`. Setup: `scripts/setup-mineclonia-world.sh 67`. Ver `docs/03-67-30002/README.md`. |
| CTF | `luanti-ctf-server` | 30003/UDP | `luanti-ctf.conf` | Capture The Flag de rubenwardy (`MT-CTF/capturetheflag`, **no es VoxeLibre**): dos equipos, rondas automáticas, mapas rotativos; `singlenode` + `backend = dummy`. El juego se clona **solo en el VPS** (`server/games/capturetheflag`, gitignored). Volvió el 2026-11-15 reemplazando a "Plano". Ver `docs/04-CTF-30003/index.md`. |
| Plano | `luanti-plano-server` | 30004/UDP | `luanti-plano.conf` | Mineclonia **totalmente plano, creativo sin daño**, para construir, desde 2026-12-17 (mundo nuevo). Misma receta flat del Plano retirado del 30003, más `mcl_villages_village_chance = 0` (sin aldeas: el generador clásico de `mcl_villages` ignora `nodecorations`). Reemplazó a Mineclonia supervivencia (`world16`, archivado en el VPS como `server/worlds/mineclonia_OLD-20261217`). Mismos 4 mods que 67. Setup: `scripts/setup-mineclonia-world.sh plano`. Ver `docs/05-PLANO-30004/README.md`. |

All containers share `server/games/` and `server/mods/`. Valdivia uses `singlenode` with a pre-generated `map.sqlite` (~420 MB, not in git); 67 and Plano share the Mineclonia game in `server/games/mineclonia/` (committed); their worlds need a `world.mt` before the first start (`scripts/setup-mineclonia-world.sh`). CTF's game is **not in git**: it is cloned with submodules on the VPS into `server/games/capturetheflag` (UID 1000 there: clone in `/tmp`, `sudo mv`). `wetlands_flatworld`, `wetlands_ctf` and `ctf_guns` are vestigial and **not loaded**.

World-specific custom mods (one line each; full notes in [`docs/00-SHARED/mods/WORLD_SPECIFIC_MODS.md`](docs/00-SHARED/mods/WORLD_SPECIFIC_MODS.md) and each mod's README/doc):

| Mod | World | What it does |
|-----|-------|--------------|
| `valdivia_spawn_npc` | Valdivia | Talk-only immortal guide at spawn (`/spawn_guia`); no Discord for players, they use `/gabo` |
| `valdivia_cabina` | Valdivia | Red "Cabina TP"; cabins are the only teleport destinations; global travel API reused by `valdivia_home` |
| `valdivia_policia` | Valdivia | Anti-grief cop on `register_on_protection_violation`; one heart per chase, non-lethal by default |
| `valdivia_transeuntes` | Valdivia | Auto-seeded ephemeral pedestrians, probe-based navigation (sky-light test keeps them outdoors) |
| `valdivia_hotel_cartel` | Valdivia | 6×4 Hotel Dreams directory mural (`/cartel`, `/pisos`), data in `pisos.json` |
| `valdivia_hotel_pisos` | Valdivia | One hotel floor per player via `is_protected` wrapper; elevator zone admin-only; geometry in `huella.json` |
| `wetlands_ctf_bots`, `wetlands_mundos` | CTF | Entity bots (rivals/allies, `/bots`) so kids can play alone |
| `wetlands_mineclonia_trampas` | (none since 2026-12-17; was Mineclonia 30004) | Stone-looking node that shows a friendly chat message + hearts when stepped on |

Flat-world mapgen recipe (from the retired Plano world, with its three traps): see `WORLD_SPECIFIC_MODS.md` and `docs/04-PLANO-30003/index.md`. Every `mg_*` setting is frozen into `map_meta.txt` at world creation.

## Enabled mods (authoritative list: `server/config/luanti-original.conf`)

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
| `pvp_arena` | PvP arena system — the only place PvP is allowed |
| `mcl_custom_world_skins` | Custom player skin selector |
| `protector` | Protector Redo (TenPlus1, upstream 2026-07-19): place a block to protect a cube (radius 20, area grid shown 20 s), right-click shows the area and adds members; spawn protected within 20 nodes. Replaced the command-based `voxelibre_protection` (disabled) on 2026-09-16 |
| `voxelibre_tv` | In-game TV screens |

### Third-party mods
| Mod | Purpose |
|-----|---------|
| `worldedit` + commands + shortcuts | Building tools |
| `chess` | In-game chess |
| `celevator` | Elevator system |
| `automobiles_*` (lib, vespa, beetle, motorcycle, buggy) | Vehicles |
| `3dforniture` | 3D furniture |
| `mcl_decor` | Decoration blocks |
| `broom_racing` | Broom racing minigame |
| `auto_road_builder` | Road building tool |
| `halloween_ghost`, `halloween_zombies` | Seasonal (activate in October) |

## AI tooling
Canonical files live in `.opencode/` (`.claude/` is back-compat; `./scripts/setup-ai-shims.sh` turns it into links). This file is the single instruction source (OpenCode via `opencode.json`, Claude Code via `@AGENTS.md`).

- **Skills**: `lua-style`, `mod-structure`, `voxelibre-compat`, `add-music`, `add-skin`.
- **Agents** (`.opencode/agents/`): `orchestrator` (primary), `lua-mod-expert`, `wetlands-npc-expert`, `wetlands-mod-deployment`, `wetlands-mod-testing`, `wetlands-landing-page-developer`.
- **Commands**: `/check-server`, `/deploy`, `/new-mod`.
- **MCP** (`.mcp.json`): `context7`, `playwright`. Credentialed servers stay local, never commit secrets.
- **Data tier**: D (public code). Secrets only in gitignored `.env.local`, `.claude/settings.local.json`, `AGENTS.local.md`.

When you change AI tooling: prefer `.opencode/`, drop Claude-Code-only frontmatter, update this list. Full inventory, models and shim details: [`docs/00-SHARED/operations/AI_TOOLING.md`](docs/00-SHARED/operations/AI_TOOLING.md).

## Documentation index

Detailed docs live under `docs/`, organized by world/port. Read these when you need specifics.

### Worlds (by port)
Each world folder has a `ROADMAP.md` (single list of pending work, same checklist format); cross-world priorities live in the root `ROADMAP.md`.
- `docs/01-ORIGINAL-30000/` — Wetlands main world, hard survival without PvP (port 30000)
- `docs/02-VALDIVIA-30001/current.md` — Valdivia OSM recreation (port 30001); pending work lives in `docs/02-VALDIVIA-30001/ROADMAP.md`, area protection (two coexisting mods) in `proteccion.md`
- `docs/03-67-30002/` — 67, Mineclonia survival, seed `apple` (port 30002) since 2026-12-17
- `docs/03-GAELSIN-30002/` — GAELSIN (retired 2026-12-17), kept for history
- `docs/04-CTF-30003/` — CTF, Capture The Flag de rubenwardy (port 30003), de vuelta desde 2026-11-15
- `docs/04-PLANO-30003/` — Plano (retirado 2026-11-15), se conserva por la receta de mapgen flat
- `docs/05-PLANO-30004/` — Plano, Mineclonia flat creative (port 30004) since 2026-12-17
- `docs/05-MINECLONIA-30004/` — Mineclonia supervivencia (retired 2026-12-17), kept for history

### Shared Configuration
- `docs/00-SHARED/config/01-CONFIGURATION_HIERARCHY.md` — luanti-original.conf vs world.mt
- `docs/00-SHARED/config/02-NUCLEAR_CONFIG.md` — nuclear config (disables monsters)
- `docs/00-SHARED/config/04-VOXELIBRE_SYSTEM.md` — VoxeLibre installation
- `docs/00-SHARED/config/07-CUSTOM_SKINS.md` — custom skin system
- `docs/00-SHARED/config/08-CREATIVE_NATIVE_MODE.md` — creative mode

### Admin
- `docs/00-SHARED/admin/comandos-admin.md` — admin commands reference
- `docs/00-SHARED/admin/QUICK_ADD_SKINS.md` — adding player skins

### Operations
- `docs/00-SHARED/operations/BACKUP_STATUS.md` — public backup architecture and safety notes. Host-specific credentials, paths, remotes, retention details, and recovery commands are maintained outside this repository. **Golden rule:** never leave manual `.sqlite` copies inside `server/worlds/` — `backup.sh`'s `rsync` sweeps them into every tarball and inflates each upload. Put one-off snapshots in `server/backups/` or outside the repo.
- `docs/00-SHARED/operations/VPS_GIT_PULL.md` — VPS permissions, pre-pull chown, half-applied pull recovery
- `docs/00-SHARED/operations/AI_TOOLING.md` — full AI tooling inventory (skills, agents, shims, models, MCP)
- `docs/00-SHARED/operations/LUANTI_VERSION_UPGRADE.md` — Luanti version pinned in compose, upgrade log (5.16.1 → 5.18.0 on 2026-11-15), what broke, rollback
- `docs/00-SHARED/operations/clonar-mundo-produccion-local.md` — pull a prod backup and run it locally
- `docs/02-VALDIVIA-30001/operations/SERVER_LIST_DUPLICATE_BUG.md` — bug del image `linuxserver/luanti` que hardcodea `--port 30000` y duplica servidores en `servers.luanti.org` cuando se usa otro puerto; fix via bind mount del script override en `server/container-overrides/svc-luanti/run`. El bug afecta directamente al mundo Valdivia (puerto 30001) por eso vive en su carpeta de operaciones. Cualquier servidor futuro con puerto ≠ 30000 también se verá afectado.

### Mods
- `docs/00-SHARED/mods/MODDING_GUIDE.md` — general modding guide
- `docs/00-SHARED/mods/VOXELIBRE_PITFALLS.md` — every VoxeLibre/Luanti trap hit in production, with fixes
- `docs/00-SHARED/mods/TEXTURES_AND_SKINS.md` — texture rules, skin conversion, NPC dual model system
- `docs/00-SHARED/mods/WORLD_SPECIFIC_MODS.md` — Valdivia/CTF/Mineclonia custom mods, flat-world mapgen recipe
- `docs/00-SHARED/mods/SKIN_SOURCES.md` — qué sitios de skins se pueden automatizar y cuáles bloquean (403), `fetch-skin.sh`, conversión 64×64 → 64×32
- `docs/00-SHARED/mods/WORLDEDIT_GUIDE.md` — WorldEdit usage
- `docs/00-SHARED/mods/CHESS_MOD.md` — chess
- `docs/01-ORIGINAL-30000/pvp/PVP_ARENA_WORLDEDIT_GUIDE.md` — PvP arena + WorldEdit

### Web
- `docs/00-SHARED/web/landing-page.md` — landing page architecture and deployment

### Operational documentation boundary
- Host-specific deploy, backup, VPS sync, texture recovery, security, incident, privilege, and internal-location runbooks are intentionally maintained outside this public repository.
- This repository contains only reproducible development guidance and sanitized public architecture notes. Never add credentials, private paths, player records, or production-world data here.
