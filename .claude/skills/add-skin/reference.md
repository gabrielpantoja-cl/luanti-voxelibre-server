# add-skin: detalle

#### Method 1b (fallback if the script output looks wrong): godly via Playwright

**godly Minetest Skin Converter** (<https://godly.github.io/minetest-skin-converter/>,
GPLv3, 18★ on GitHub, runs 100% in the browser) does the right thing: it
copies the overlay regions (cape, jacket, sleeves, trousers) onto the base
with controllable alpha per region. This is the only method that recovers
the full Minecraft skin.

The MCP server `playwright` is configured at `.mcp.json` (project root) for
this. Drive godly programmatically with these steps:

1. **Navigate** to the converter:
   ```
   browser_navigate https://godly.github.io/minetest-skin-converter/
   ```

2. **Click the file input** to open the chooser, then upload the 64x64 PNG:
   ```
   browser_evaluate(() => document.querySelector('input[type=file]').click())
   browser_file_upload(paths=["/abs/path/to/source_64x64.png"])
   ```
   The source canvas updates automatically once the file loads.

3. **Set ALL alpha inputs to `1.0`** (the page defaults to `0.5` which makes
   overlays semi-transparent — wrong for faithful conversion):
   ```js
   ['alphaJacket','alphaTrouserLeft','alphaTrouserRight','alphaSleeveLeft','alphaSleeveRight']
     .forEach(id => { const el = document.getElementById(id); if (el) el.value = '1.0'; });
   ```
   Apply via `browser_evaluate`.

4. **Click every Copy button in order** (each composes one overlay region
   onto the 64x32 output canvas):
   - Copy Cape
   - Copy Jacket
   - Copy Left Trouser
   - Copy Right Trouser
   - Copy Left Sleeve
   - Copy Right Sleeve

   Use `browser_click` with the button text. The 3D preview is irrelevant
   (it shows the base layer only); the real output is the top-left 64x32 image.

5. **Extract the resulting 64x32 PNG** as a data URL from the new-skin
   `<img>`, then decode and save:
   ```js
   const url = document.querySelector('img[alt^="Placeholder for new skin"]').src;
   // url is "data:image/png;base64,..." — strip prefix, base64-decode, write to disk
   ```
   The output is always 64x32 RGBA with overlays baked in.

6. **Re-load for the next skin**: `browser_navigate` the URL again to get a
   clean state, then repeat from step 2. (Loading a new file does NOT clear
   the destination canvas — the overlays accumulate on top of the previous
   skin's result. Always refresh between files.)

The Playwright session stores screenshots and console logs in
`.playwright-mcp/` (gitignored). Comparison images (lossy-crop vs godly
side-by-side) help the user see the improvement before deploying.

### Adding a New NPC Type

This requires code changes in `server/mods/wetlands_npcs/init.lua`:

1. **Add texture** to `server/mods/wetlands_npcs/textures/wetlands_npc_[newtype].png`

2. **Add dialogues** in the `wetlands_npcs.dialogues` table:
```lua
[newtype] = {
    greetings = { "...", "...", },
    about_work = { "...", "...", },
    education = { "...", "...", },
},
```

3. **Add trades** in the `wetlands_npcs.trades` table:
```lua
[newtype] = {
    {give = "item_name count", wants = "mcl_core:emerald N"},
},
```

4. **Register the villager**:
```lua
register_custom_villager("[newtype]", {
    description = S("[Description] de Wetlands"),
    textures = {
        {"wetlands_npc_[newtype].png"}
    },
})
```

5. **Add to valid_types** in the `spawn_villager` command.

6. **Add sounds** (optional): 3 OGG files named `wetlands_npc_talk_[newtype]1.ogg` through `3.ogg`

### UV Map Reference (64x64 villager model)

```
Head:  front(8,8)-(16,16)  back(24,8)-(32,16)  top(8,0)-(16,8)
Body:  front(20,20)-(28,32) back(32,20)-(40,32) top(20,16)-(28,20)
Arms:  front(44,20)-(48,32) back(52,20)-(56,32) top(44,16)-(48,20)
Legs:  front(4,20)-(8,32)   back(12,20)-(16,32) top(4,16)-(8,20)
```

## Commit Messages

**Player skin**:
```
feat(skins): Add [clean_name] player skin

- Format: 64x32 PNG
- Gender: [male/female]
- Source: [MinecraftSkins.com / custom / etc.]
```

**NPC texture (replace)**:
```
feat(npcs): Update [type] NPC texture

- New texture from [source]
- Format: 64x64 PNG, villager UV map compatible
```

**NPC texture (new type)**:
```
feat(npcs): Add [type] NPC to Wetlands

- Texture: wetlands_npc_[type].png (64x64)
- Dialogues: greetings, about_work, education
- Trades: [brief list]
```

