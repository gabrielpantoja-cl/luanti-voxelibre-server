# VoxeLibre / Luanti pitfalls

> Moved out of `AGENTS.md` on 2026-11-29 to keep that file under the agent
> context limit. `AGENTS.md` keeps a one-line summary per item and links here.

## Item / namespace renames
Vanilla Minetest item names don't work in VoxeLibre. Common mappings:

| Vanilla (wrong) | VoxeLibre (correct) |
|-----------------|---------------------|
| `default:book` | `mcl_books:book` |
| `default:stick` | `mcl_core:stick` |
| `default:apple` | `mcl_core:apple` |
| `default:stone` | `mcl_core:stone` |
| `farming:wheat` | `mcl_farming:wheat_item` |

In `mod.conf`, use `optional_depends = mcl_core, mcl_farming`. Never depend on `mcl_sounds` — it doesn't exist in this VoxeLibre version.

## `mcl_mobs` quirks
- Put `hp_min` / `hp_max` inside `initial_properties = {}`, not at the root of the mob definition — root-level placement triggers deprecation warnings.
- Use `do_punch` (not `on_punch`) for custom punch handlers — `mcl_mobs` only copies `do_punch` onto the mob.
- To make an NPC immortal, `return true` from `on_punch` is **not enough**. Use:
  ```lua
  on_activate = function(self, staticdata, dtime_s)
      self.object:set_armor_groups({immortal = 1})
  end,
  ```

## Incomplete vectors crash the server since Luanti 5.18
A vector missing a coordinate passed to an engine API (e.g. `hud_add{size = {x = 1.5}}`) was only a `WARNING` on 5.16; on 5.18 it raises `Invalid vector coordinate y (value is nil)` and, inside a callback, `ServerError: AsyncErr` → full shutdown. Found 2026-11-15: `wetlands_contact` crashed Mineclonia on every player join right after the upgrade. Always give `x` and `y` (and `z` for 3D). See `docs/00-SHARED/operations/LUANTI_VERSION_UPGRADE.md`.

## `player:set_hp()` with a faked `punch` reason crashes the whole server
Applying damage from a mod with `player:set_hp(hp, {type = "punch", ...})` and no `object` field **takes the server down**. VoxeLibre's `mcl_damage.from_mt` routes `type == "punch"` into `from_punch(reason, mt_reason.object)`, which does `mcl_reason.direct = object` and immediately `mcl_reason.direct:get_luaentity()` — with `object` nil that's `attempt to index field 'direct' (a nil value)` at `mcl_damage/init.lua:101`, raised inside `on_player_hpchange`, surfacing as `ServerError: AsyncErr` and a full shutdown. Found 2026-10-30: it killed Valdivia the first time armor fully absorbed a `valdivia_policia` hit, because the mod's top-up path then fired.

Use `{type = "set_hp", from = "<mod>"}` instead — `from_mt` falls through to its `generic` branch and indexes nothing. Related: a plain `object:punch(...)` often delivers **far less** than the `damage_groups` you ask for (armor soaks it, and players in gamemode `creative` take none at all), so a mod that needs a guaranteed amount must punch first and then top up with a `set_hp` carrying a safe reason.

## Custom-movement mobs: `walk_chance = 0` turns `jump = true` into a trampoline
Any mob that drives its own movement from `do_custom` sets `walk_chance = 0` so
`mcl_mobs`' FSM stops fighting the `set_velocity`. Two side effects of that combo bite:

1. **Perpetual jumping.** `mcl_mobs` calls `do_jump()` on *every* step (`api.lua:385`,
   before `do_custom`), and its bail-out is
   `if self.walk_chance ~= 0 and not (ndef and ndef.walkable) ... then return false`
   (`movement.lua:283`). With `walk_chance = 0` that `and` never holds, so the mob jumps
   with a clear path ahead and even standing still next to a player — and `do_jump()` also
   fires `set_acceleration` forward three times per jump (`minetest.after` 0.1/0.2/0.3),
   overriding gravity. It reads as the mob bouncing on a trampoline. Fix: **`jump = false`**
   (that's the first line of `do_jump`, so it's a hard off switch) and implement the jump in
   `do_custom`, only when the mob is actually stuck. `stepheight = 1.1` already climbs
   one-node steps without any jump. Found 2026-10-31 on `valdivia_policia`;
   `valdivia_transeuntes` had `jump = false` from the start for the same reason.
2. **Velocity zeroed once per second.** `do_states_stand()` does `set_velocity(0)` +
   `set_animation("stand")` + `turn_by(random)` on a 1 s timer (`api.lua:312`). `do_custom`
   runs *before* it, so every second there is one frozen tick with the animation restarted
   and the yaw kicked at random — visible as jerky walking. Fix: **`return false` from
   `do_custom`**, which cuts `on_step` right before `do_states` (`api.lua:398`). Everything
   still needed from `mcl_mobs` (gravity in `falling()`, `check_smooth_rotation`,
   head swivel, `set_animation_speed`) already ran by then.

Two freebies worth using instead of reinventing: `self:set_yaw(yaw, delay_en_ticks)` gives
eased turning via `check_smooth_rotation`, and `set_animation_speed()` already scales the
frame speed with real velocity for every mob (`frame_speed_multiplier = 1` default,
`init.lua:275`) — so only switch the frame *range*, never fight over the fps.

Two more traps in the same family, both found 2026-11-04 on `valdivia_transeuntes` (which
had `walk_chance = 0` and `jump = false` but *not* the `return false`, so it still walked
badly next to the already-fixed `valdivia_policia`):

3. **Re-sending the same frame range restarts the walk cycle.** `self.object:set_animation()`
   with an unchanged range makes the client's `setFrameLoop` jump back to the first frame, so
   calling it once per decision tick resets the stride several times a second — it reads as
   shuffling. `mcl_mobs`' own `mob_class:set_animation(name)` dedupes via `_current_animation`
   (`effects.lua:274`), but a raw `object:set_animation` bypasses that: memoize the range
   yourself and only send it on a real change. If another mod ever drives the same entity
   (e.g. `valdivia_halloween` taking over a pedestrian) it will send its own ranges, so clear
   your memo when you hand control over and when you get it back.
4. **`set_animation_speed()` normalizes by `run_velocity`, so a slow mob skates.** The formula
   is `(v / max(1, run_velocity)) * animation.walk_speed * frame_speed_multiplier`
   (`effects.lua:417`). A pedestrian at `run_velocity = 1.5` therefore gets the *full*
   `walk_speed` fps at 1.5 n/s, while the player uses the same `mcl_armor_character.b3d` at
   30 fps moving ~4.3 n/s (`mcl_player/init.lua:224`) — about 7 fps per node/second. Feet end
   up ~2.4× faster than the body. Fix with `frame_speed_multiplier = 7 * max(1, vel) /
   walk_speed`, and note it **cannot be set from the mob def**: `register_mob` hardcodes
   `frame_speed_multiplier = 1` (`init.lua:275`) instead of reading `def`, so assign it on the
   instance in `on_activate`.

Related, not an engine quirk: a mob that re-aims by picking a random one of 8 compass
directions looks drunk. Weight the "turn for no reason" roll heavily toward ±45° and keep its
probability low; reserve the big turns for when the probe says the path is actually blocked.

## `minetest.get_content_id()` on an unregistered node takes the server down
`get_content_id("mcl_core:ironbars")` doesn't return nil for an unknown name — it **raises**,
and from inside a chatcommand that surfaces as `ServerError: AsyncErr: Lua: Runtime error from
mod '' in callback on_chat_message(): "Unknown node: <name>"` and a **full shutdown**. Found
2026-11-04: `valdivia_juegos_muerte` crashed Valdivia twice in a row because the mod had
invented four node/entity names, and fixing them one crash at a time just moved the crash to
the next `get_content_id` line. The names it guessed wrong, as a reminder that VoxeLibre
spellings are not guessable:

| Guessed (wrong) | Real in VoxeLibre 0.90.1 |
|---|---|
| `mcl_core:stone_bricks` | `mcl_core:stonebrick` (no underscore, singular) |
| `mcl_core:ironbars` | `xpanes:bar_flat` (a different mod entirely) |
| `mcl_signs:sign_wall_oak` | `mcl_signs:wall_sign_oak` |
| `mcl_mobs:zombie` | `mobs_mc:zombie` (`mcl_mobs` is the API, `mobs_mc` has the mobs) |

Two rules: **verify every name against `server/games/mineclone2/` before writing it**
(`grep -rhoE 'register_node\("[a-z_]+:<thing>[a-z_]*"' mods/`), and **never call
`get_content_id` on an unvalidated name** — resolve names once in
`minetest.register_on_mods_loaded` against `minetest.registered_nodes`, keep a per-node
fallback, and disable the feature with a chat message if something is missing. Wrap the build
in a `pcall` on top. Note `minetest.add_entity` with an unknown entity is the opposite failure:
it logs a warning and returns nil, so a wrong mob name fails **silently**.

## VoxelManip skips `on_construct` — chests, signs and anything stateful break
`mcl_chests:chest` is a dummy node that swaps itself to `mcl_chests:chest_small` in
`on_construct` (that's where the 9×3 inventory and the model entity are created). Written via
`vm:set_data()` the callback never runs, so the chest stays a dead placeholder. Place such
nodes with `minetest.set_node` **after** `vm:write_to_map()`, and don't impose your own
formspec on a `mcl_chests` node — read the real inventory with `meta:get_inventory()` and
`inv:add_item()`. Same trap for `mcl_signs` (text lives on an entity spawned in `on_construct`).

## Restoring a VoxelManip region: snapshot node *names*, never content IDs
A mod that bulldozes an area must back it up first, and `limpiar`-style cleanup must restore
that backup rather than fill with air — in Valdivia (an OSM recreation of a real city) an
air-fill leaves a permanent crater where buildings were. Two gotchas: **content IDs are not
stable across restarts** (they depend on mod load order), so a backup persisted to disk has to
store node names + `param2`, not cids; and the backup has to live in the world dir
(`worldpath/<mod>_state.json`), because the built nodes survive a restart while in-RAM state
doesn't — otherwise a restart orphans the structure with no way to remove it. RLE over
(name, param2) keeps it small: a 65×9×65 region of city terrain compressed to ~1500 runs.
See `server/mods/valdivia_gamer/juegos_muerte.lua` (formerly the `valdivia_juegos_muerte` mod).

## `diggable = false` is silently ignored in VoxeLibre
VoxeLibre's `_mcl_autogroup` rewrites **every** node on load and sets `diggable = true` unless the node is in group `unbreakable` or `indestructible` (or is a liquid). A node with only `diggable = false` **can be dug by any player** — found 2026-10-07 when players broke `valdivia_cabina` cabins. For a truly indestructible node use:
```lua
groups = {unbreakable = 1, indestructible = 1, unmovable_by_piston = 1},
diggable = false,
can_dig = function() return false end,   -- second barrier
on_blast = function() end,
```
Remove such nodes with a command/`minetest.remove_node`, not by digging.

## Entity migration when renaming / removing a mod
When a mod that registered entities is renamed or deleted, already-spawned entities still reference the old namespace. The server then logs `LuaEntity name "old_mod:entity" not defined` and the entities sit as broken objects.

Fix: register a thin legacy entity that self-replaces on activation. The `:` prefix lets you register under a different namespace from the current mod:

```lua
for _, vtype in ipairs({"farmer", "librarian", "teacher", "explorer"}) do
    minetest.register_entity(":old_mod:" .. vtype, {
        on_activate = function(self, staticdata, dtime_s)
            local pos = self.object:get_pos()
            self.object:remove()
            if pos then
                minetest.add_entity(pos, "new_mod:" .. vtype)
            end
        end,
    })
end
```

## Formspec limits: links & copyable text (Luanti-wide)
A server mod **cannot** open a URL in a player's browser: `core.open_url()` is client-only (main menu / CSM), never callable server-side by design, and `hypertext[]` only fires internal form actions — it does not open URLs. There is also **no read-only-but-copyable widget**: the only element whose text a player can select and copy is an *editable* `field[]`/`textarea[]` (so it is also deletable — labels/hypertext are not copyable in the client). For sharing a Discord/URL, the working pattern is: a **QR code** shown via `image[]` (scan with phone = one-tap open) **plus** a copyable `field[]` as fallback (used by `valdivia_spawn_npc` until 2026-09-10; see git history of `tools/generate_discord_qr.py`). Don't promise a "clickable, non-deletable" link — it's not achievable in vanilla Luanti.

## Nuclear config
An out-of-band override is applied to disable certain game rules not exposed via `luanti-original.conf`. Apply with `./scripts/apply-nuclear-config.sh`. See `docs/00-SHARED/config/02-NUCLEAR_CONFIG.md`.
