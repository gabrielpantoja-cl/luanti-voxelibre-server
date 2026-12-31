# AGENTS.md

**Canonical agent instructions for this repository — the single source of truth.**
Read directly by opencode, Codex, and other AGENTS.md-aware tools, and pulled into
Claude Code via the `@AGENTS.md` import in [`CLAUDE.md`](./CLAUDE.md). **Make all shared
edits here, not in `CLAUDE.md`.** Personal, machine-local overrides (not shared) live in
`CLAUDE.local.md`.

## Project Overview

Wetlands is a **Luanti (formerly Minetest) game server** — a creative, educational, kid-friendly environment. Custom mods promote animal care and non-violent exploration, while a dedicated PvP arena exists for opt-in combat. Public address: `<SERVER_HOST>:30000` (Wetlands) and `:30001` (Valdivia).

## Repository Scope

This repo (`luanti-voxelibre-server`) owns **all** Luanti code, config, mods, landing page, and Luanti deployment files. Host-level infrastructure (nginx, Docker host, and SSL) is managed separately. **Never** put host-only infrastructure in this repository.

## Key Technologies

- **Runtime**: Docker Compose v2 (`docker compose`) on the VPS. Docker Compose v1 (`docker-compose`) may still be available locally; they are interchangeable here.
- **Container image**: `linuxserver/luanti:5.18.0-ls52` (Luanti 5.18.0), **pinned by tag** in all 6 `luanti-*` services — never `:latest`. Upgrade/rollback procedure: `docs/00-SHARED/operations/LUANTI_VERSION_UPGRADE.md`. Inside the container, the server user is `abc`. The image's default UID is 911, but `docker-compose.yml` overrides it via `PUID=1000 PGID=1000`, so files written by the container land on the host as UID 1000. On the Oracle VPS, UID 1000 is the `opc` account; the human SSH user (`<VPS_USER>`) has a different UID, so files created by the container are **not readable** by it unless permissions allow group/other access — and the container often creates dirs as `0700`, blocking `git pull`.
- **Base game**: VoxeLibre (MineClone2) v0.90.1 at `server/games/mineclone2/`.
- **Mod language**: Lua. No build system, no package manager, no tests — changes are validated by running the server and playing.
- **VPS**: Oracle Cloud Free Tier, ARM aarch64. SSH as `<VPS_USER>@<VPS_IP>` (a working SSH config / default key is assumed).
- **Deployment**: manual `git pull` on the VPS. There are **no GitHub Actions workflows** in this repo.
- **Ports**: 30000/UDP (Wetlands), 30001/UDP (Valdivia), 30002/UDP (67), 30003/UDP (CTF), 30004/UDP (Plano), 30005/UDP (mundo6), 80/443 (landing page via nginx on the VPS).
- **UI language**: Spanish.

## File Structure

```
docker-compose.yml             # one service per world + backup-cron + Discord notifiers
server/config/luanti-*.conf    # per-world config (git)
server/config/world-mt/        # read-only mirror of each live world.mt
server/games/                  # mineclone2 (VoxeLibre), mineclonia
server/mods/                   # custom + third-party mods, shared by all worlds
server/worlds/                 # world data: live copies are on the VPS
server/skins/, server/landing-page/, server/backups/, scripts/, docs/
```

## Configuration Hierarchy (CRITICAL)

There are two files that both list `load_mod_*` entries. Confusing which wins is the single most common source of "why doesn't my mod load" bugs.

| File | Role | Lives in git? | Edit where |
|------|------|---------------|------------|
| `server/worlds/<world>/world.mt` | **The gate.** To load, a mod needs `load_mod_X = true` here. An explicit line here always wins over the `.conf` | No, the live file is gitignored. There is a read-only mirror in `server/config/world-mt/<world>.world.mt` | On the VPS via SSH (sudo) |
| `server/config/luanti-<world>.conf` | Documents intent. **Not enough to enable a mod on its own** | Yes | This repo |

Rules (verified in production, last 2026-11-10; these supersede older wording elsewhere in `docs/`):
- A mod loads only if `world.mt` says `load_mod_X = true`; the `.conf` alone does not enable it.
- An explicit `world.mt` line wins, so `.conf = false` is not a kill-switch. **Always edit both.**
- Worlds run with `debug_log_level = action` and `--logfile /config/logs/debug.txt`: the Discord notifiers read joins/leaves from that file, so lowering the level silences them. `log_level` stays at `warning`. Never mount `docker.sock` in a sidecar.

Enabling or disabling a mod in production: skill `/activar-mod` (`.conf` + `world.mt` on the VPS with sudo keeping `1000:1000` + restart + confirm + mirror sync).

### Private override and generated config
Containers mount `server/config/generated/luanti-<world>.conf`, built by `scripts/build-conf.sh` from the tracked `.conf` plus a private override `server/config/private/<world>.conf` (both dirs gitignored; template in `server/config/private.example/`). The override sets `server_address`, `server_url` and `wetlands_admins` (CSV of full-privilege admins, read by `wetlands_newplayer`/`valdivia_newplayer`). **Run `build-conf.sh` before every `docker compose up`/`restart`** (a missing file makes Docker create a directory there; the container chowns the mounted file to UID 1000 on start, so the script writes it with `sudo tee` when needed). Never commit the public host or admin names from the override: docs use `<SERVER_HOST>`.

### No inline comments in `.conf` / `world.mt`
Luanti only treats a line as a comment when it **starts** with `#` (`Settings::parseConfigObject`). In `key = 15   # note` the value is the whole string `15   # note`, so a mod's `tonumber(minetest.settings:get(...))` returns nil and **silently falls back to its default**. Found 2026-11-10: `valdivia_transeuntes_max = 15  # ...` was really running at the mod default of 40 (and `por_jugador` at 12 instead of 5). Always put the comment on its own line above the setting.

### `world.mt` mirror

`server/config/world-mt/<world>.world.mt` is a read-only snapshot (`./scripts/sync-world-mt.sh`, after `source .env`). It never flows back to the VPS; if it disagrees with the `.conf`, the mirror is what the server does. The live `server/worlds/<world>/world.mt` stays untracked (a pull would overwrite it).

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

Flow: local → GitHub → VPS, with `/deploy` (and `/check-server` to diagnose).

Container-written dirs break host-side `git pull` (container = UID 1000 `opc`, SSH user has a different UID):
- **Never `chown -R` the whole repo**, never chown `server/worlds` or `server/config` away from `1000:1000` (symptom: `Couldn't save env meta`).
- **Before every pull that touches `server/mods/`**, pre-chown that tree to the SSH user.
- Never `git reset --hard` or `git clean -fd`; recover a half-applied pull by verifying each file first.
- **Before offline `map.sqlite` surgery**, `docker compose stop luanti-<world>`.

Details: [`docs/00-SHARED/operations/VPS_GIT_PULL.md`](docs/00-SHARED/operations/VPS_GIT_PULL.md).

## Development Workflow

New mod: skill `new-mod`, then `validar-mod`, then `/deploy` and `/activar-mod`. Server config is edited in this repo, never on the VPS.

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

## VoxeLibre and asset rules

Loaded on demand from `.claude/rules/` (by path). Read [`VOXELIBRE_PITFALLS.md`](docs/00-SHARED/mods/VOXELIBRE_PITFALLS.md) before writing mob, VoxelManip, damage or formspec code, and [`TEXTURES_AND_SKINS.md`](docs/00-SHARED/mods/TEXTURES_AND_SKINS.md) before touching textures. Always: grep the base game before writing an item name; `optional_depends`, never `depends`; never change mod volume mappings in `docker-compose.yml`; prefix texture names.

## Multi-world architecture

| World | Container | Port | Config | Purpose |
|-------|-----------|------|--------|---------|
| Wetlands | `luanti-voxelibre-server` | 30000/UDP | `luanti-original.conf` | Main world — hard survival, no PvP, compassionate / plant-based identity |
| Valdivia | `luanti-valdivia-server` | 30001/UDP | `luanti-valdivia.conf` | Real-world recreation of Valdivia, Chile from OpenStreetMap (Arnis PR #808) |
| 67 | `luanti-67-server` | 30002/UDP | `luanti-67.conf` | Mineclonia (no es VoxeLibre) **supervivencia** desde 2026-12-17: semilla `apple`, `singlenode` → `mcl_levelgen` (terreno Minecraft-fiel), daño, mobs hostiles de noche, PvP, fuego y TNT activos. Reemplazó a GAELSIN (VoxeLibre, archivado en el VPS como `server/worlds/gaelsin_OLD-20261217`). Mods: `wetlands_mundos`, `wetlands_mineclonia_fixes`, `wetlands_contact`, `valdivia_aviso_entrada`. Setup: `scripts/setup-mineclonia-world.sh 67`. Ver `docs/03-67-30002/README.md`. |
| CTF | `luanti-ctf-server` | 30003/UDP | `luanti-ctf.conf` | Capture The Flag de rubenwardy (`MT-CTF/capturetheflag`, **no es VoxeLibre**): dos equipos, rondas automáticas, mapas rotativos; `singlenode` + `backend = dummy`. El juego se clona **solo en el VPS** (`server/games/capturetheflag`, gitignored). Volvió el 2026-11-15 reemplazando a "Plano". Ver `docs/04-CTF-30003/index.md`. |
| Plano | `luanti-plano-server` | 30004/UDP | `luanti-plano.conf` | Mineclonia **totalmente plano, creativo sin daño**, para construir, desde 2026-12-17 (mundo nuevo). Misma receta flat del Plano retirado del 30003, más `mcl_villages_village_chance = 0` (sin aldeas: el generador clásico de `mcl_villages` ignora `nodecorations`). Reemplazó a Mineclonia supervivencia (`world16`, archivado en el VPS como `server/worlds/mineclonia_OLD-20261217`). Mismos 4 mods que 67. Setup: `scripts/setup-mineclonia-world.sh plano`. Ver `docs/05-PLANO-30004/README.md`. |
| mundo6 | `luanti-mundo6-server` | 30005/UDP | `luanti-mundo6.conf` | Mineclonia **creativo con daño y PvP**, importado desde una tablet (no se genera en el servidor). Desplegado el 2026-12-22. Ver `docs/06-MUNDO6-30005/README.md`. |

All containers share `server/games/` and `server/mods/`. Valdivia uses `singlenode` with a pre-generated `map.sqlite` (~420 MB, not in git); 67 and Plano share the Mineclonia game in `server/games/mineclonia/` (committed); their worlds need a `world.mt` before the first start (`scripts/setup-mineclonia-world.sh`). CTF's game is **not in git**: it is cloned with submodules on the VPS into `server/games/capturetheflag` (UID 1000 there: clone in `/tmp`, `sudo mv`). `wetlands_flatworld`, `wetlands_ctf` and `ctf_guns` are vestigial and **not loaded**.

Mods per world: [`WORLD_SPECIFIC_MODS.md`](docs/00-SHARED/mods/WORLD_SPECIFIC_MODS.md) (Valdivia, CTF, Mineclonia, flat-world mapgen recipe) and [`WETLANDS_MODS.md`](docs/00-SHARED/mods/WETLANDS_MODS.md).

## AI tooling

Claude Code is the main engine, opencode the fallback. `.claude/` is canonical (rules, skills, agents, hooks, permissions); `.opencode/agents/` is a generated, gitignored copy (`python scripts/opencode_agents.py`). Map and how to extend: [`AI_TOOLING.md`](docs/00-SHARED/operations/AI_TOOLING.md). Data tier: public code; secrets only in gitignored `.env`.

## Documentation index

- `docs/<NN-WORLD-PORT>/` per world (`01-ORIGINAL-30000`, `02-VALDIVIA-30001`, `03-67-30002`, `04-CTF-30003`, `05-PLANO-30004`, `06-MUNDO6-30005`), each with its `ROADMAP.md`; cross-world priorities in the root `ROADMAP.md`. Retired: `03-GAELSIN-30002`, `04-PLANO-30003`, `05-MINECLONIA-30004`.
- `docs/00-SHARED/config/` configuration, `admin/` commands and skins, `operations/` (VPS pull, backups, version upgrade, rollback), `mods/` modding guides, `web/` landing page.
- **Never** leave manual `.sqlite` copies inside `server/worlds/` (they inflate every backup).
- `docs/02-VALDIVIA-30001/operations/SERVER_LIST_DUPLICATE_BUG.md`: the image hardcodes `--port 30000`; affects any world on another port.

### Public repository boundary
Host-specific runbooks (deploy, backup, sync, security, incidents, privileges, locations) are maintained outside this repository. Never add credentials, private paths, player records or production-world data here.
