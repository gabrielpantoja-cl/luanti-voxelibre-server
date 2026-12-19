# Textures, skins and NPC models

> Moved out of `AGENTS.md` on 2026-11-29 to keep that file under the agent
> context limit. `AGENTS.md` keeps a one-line summary per item and links here.

1. **Never change `docker-compose.yml` volume mappings for mods.** Luanti assigns texture IDs at mod-load order; changing the mount layout reshuffles them and corrupts textures on existing chunks.
2. **Never install mods with heavy texture dependencies** (motorboat, biofuel, mobkit) without testing locally first. They routinely conflict with existing mods.
3. **Back up before mod changes.** Quick option: `cp -r server/worlds server/worlds_BACKUP_$(date +%Y%m%d)`. Automated backups run in the `backup-cron` sidecar every 12h.
4. **Never name mod textures with VoxeLibre base names** (e.g. `mobs_mc_villager_farmer.png`). Always prefix: `wetlands_npc_*.png`, `wetlands_music_*.png`.

## Villager textures use the Minecraft villager UV, not the player skin UV
The `mobs_mc_villager.b3d` model expects a 64×64 texture laid out in the Minecraft villager UV layout (robe, hat overlay, nose). This is **different** from the 64×64 Minecraft player skin UV and from the 64×32 Luanti player skin UV.

Never draw a villager texture from scratch — you will get the UV wrong. Instead, recolor the base at `server/games/mineclone2/textures/mobs_mc_villager.png` using `server/mods/wetlands_npcs/tools/generate_textures.py`. A reference copy is at `server/mods/wetlands_npcs/textures/raw_skins/ref_villager_base.png`.

Recovery protocol for corrupted textures is maintained outside this public repository.

## Skin / texture format matrix
| Format | Size | Model | Used by | UV layout |
|--------|------|-------|---------|-----------|
| Player skin | 64×32 | `mcl_armor_character.b3d` | `server/skins/`, Star Wars NPCs | Steve/Alex (head, torso, arms, legs) |
| Villager texture | 64×64 | `mobs_mc_villager.b3d` | Classic NPCs (farmer, etc.) | Minecraft villager (robe, hat overlay, nose) |
| Minecraft skin (downloaded) | 64×64 | N/A — must convert | Source: `./scripts/fetch-skin.sh` (ver `docs/00-SHARED/mods/SKIN_SOURCES.md`) | Player skin format with **two layers** (base + overlay); both must be preserved in the 64×32 output |

**Converting a downloaded Minecraft skin to a 64×32 player skin** — the
64×64 file has **two layers**: a base layer and an overlay layer painted on
top with alpha (armor plates, helmets, capes, jackets, sleeves, trousers).
A naive `img.crop((0, 0, 64, 32))` only takes the base and silently
discards every overlay pixel — armor becomes invisible, helmets disappear,
capes vanish. The fix is to **bake the overlay onto the base** before
cropping:

- **Default, for every skin**: `python scripts/convert-skin.py <64x64.png>
  <64x32.png>`. Bakes the three right-side overlay regions (jacket, sleeve,
  trouser) onto the base before cropping — the same thing godly's Copy
  buttons do at alpha 1.0 — headless, and it prints how many overlay regions
  it actually found so you know whether a plain crop would have broken that
  skin. Legacy 64×32 inputs pass through untouched.
- **Fallback, if that output looks wrong**: drive
  <https://godly.github.io/minetest-skin-converter/> via the `playwright`
  MCP server (Copy Cape / Jacket / Trouser / Sleeve, with per-region alpha).
  Step-by-step in the [`add-skin` skill](../../../.claude/skills/add-skin/reference.md).
- **Never** `img.crop((0, 0, 64, 32))` by hand. It is only correct when the
  bottom 32 rows are fully transparent, and the converter already tells you
  when that's the case.

**Downloading skins**: `./scripts/fetch-skin.sh <fuente> <salida_64x32.png>
<original_64x64.png>` does fetch + validate + convert in one step. Prefixes:
`msn:` (minecraftskins.net), `mcs:` (mc-skins.net), `player:`/`uuid:` (Mojang
mirrors). **`minecraftskins.com` (the Skindex), namemc, planetminecraft,
skinmc, novaskin and needcoolshoes all return 403 to automated access**
(Cloudflare bot wall — a Playwright browser doesn't get through either,
verified 2026-10-30); those need a manual browser download. Always keep the
64×64 original — the 64×32 has already lost data. Full matrix:
`docs/00-SHARED/mods/SKIN_SOURCES.md`.

A documented case of the lossy crop biting us: GAELSIN `mandalorian` lost
its helmet and `diamond_armor` lost its chestplate until re-processed with
godly on 2026-07-26. The godlier version of the doc with full recipes lives
at `docs/03-GAELSIN-30002/skins.md`.

## Single source of truth for Valdivia's humanoid skins

**`server/skins/skins.json`** is the one place that records where every
Valdivia NPC skin came from (site + slug), which 64×64 original it maps to,
and which mod texture it becomes. All originals live together in
`server/skins/raw/`; **no mod keeps a `raw_skins/` directory any more** — each
mod holds only its 64×32 `textures/*.png`, which is what Luanti needs there.

```bash
python scripts/rebuild-skins.py --check   # what's stale
python scripts/rebuild-skins.py           # regenerate the 64×32 that changed
```

Covers `valdivia_transeuntes` (60), `valdivia_discoteca` (11),
`valdivia_spawn_npc` (4 guides) and `valdivia_policia` (1, `fuente: null` —
never recorded). **`wetlands_npcs` is deliberately NOT in the manifest yet**:
dual model system (64×32 humanoid + 64×64 villager), 24 originals under older
conventions, and a `tools/generate_textures.py` that *generates* villager
textures rather than converting them. Migrating it is separate work.

Why it exists: there was one converter per mod and three used the lossy crop.
**The 11 discoteca dancers and the 4 guides had silently lost their overlay
layer** — measured 2026-10-30, all 15 had real overlay (20–300 px each). They
were regenerated from the originals. Adding a skin without adding its row to
`skins.json` is how that state was reached; don't.

Details: `docs/00-SHARED/mods/SKIN_SOURCES.md`.

## NPC dual model system (`wetlands_npcs`)
| NPC type | Model | Texture | Pose |
|----------|-------|---------|------|
| Star Wars (luke, anakin, yoda, mandalorian) | `mcl_armor_character.b3d` (aliased as `wetlands_npc_human.b3d`) | 64×32, 3 layers `{skin, blank, blank}` | Arms at sides |
| Classic (farmer, librarian, teacher, explorer) | `mobs_mc_villager.b3d` | 64×64, 1 layer | Arms crossed |

Adding a new Star Wars-style NPC: download 64×64 skin → crop to 64×32 → save as `textures/wetlands_npc_<name>.png` → register via `register_npc()`.

Adding a new classic NPC: recolor `mobs_mc_villager.png` via `tools/generate_textures.py` → save as `textures/wetlands_npc_<name>.png` → register via `register_classic_npc()`.

Never use `mobs_mc_zombie.b3d` for humanoid NPCs — its bind pose has arms stretched forward (zombie). Always use `mcl_armor_character.b3d`.
