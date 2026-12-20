# Valdivia in Luanti

**The city of Valdivia, Chile, built block by block from OpenStreetMap. Explore it, build in it and play there with friends and family.**

> **[Website](https://luanti.gabrielpantoja.cl/) | [Photo gallery](https://luanti.gabrielpantoja.cl/galeria.html)**
>
> *A voxel recreation of Valdivia, Chile, generated from real OpenStreetMap data. Free to join on PC and Android. The in-game language is Spanish.*

---

## How to join

1. **Install Luanti** (free) on [PC](https://www.luanti.org) (Windows, Linux or Mac) or [Android](https://play.google.com/store/apps/details?id=net.minetest.minetest).
2. **Add the server:**
   - **Address:** `luanti.gabrielpantoja.cl`
   - **Port:** `30001`
3. Pick a name and a password, and you will spawn in **Plaza Chile**.

> iPhone and iPad: Luanti has no official iOS app, so those devices cannot play yet.

## What's in Valdivia

- **The real city:** Valdivia's streets, squares, buildings and rivers, generated with [Arnis](https://github.com/louis-e/arnis) from OpenStreetMap at a scale of 1 block = 1 meter. Look for your house, your school or the Costanera.
- **Teleport booths:** red booths and a guide at spawn take you to the city's landmarks. From the inventory you can go back to **My home** (*Mi casa*).
- **Cars and motorbikes:** 10 vehicles to drive around the streets (Vespa, Beetle, DeLorean and more).
- **Hotel Dreams:** a 15-floor building with a nightclub, a directory sign and a **gaming room**.
- **Retro console with 10 video games**, including *Claudio's Game* and the multiplayer **Claudio Race** (*Carrera Claudio*, 2 to 6 players, with `/claudio`), plus Snake, Tetris, Breakout, Pong, 2048, Memory, Whack-a-Mole and a **Valdivia Trivia**. Records are saved server-wide. Play with the keyboard or the phone's touch controls.
- **Giant chess and car races** with a starting line, checkpoints and lap times.
- **People in the streets:** passers-by and NPCs that bring the city to life.
- **Music** on record players and in the nightclub.

## House rules

- The server is **for kids and families**: be kind in the chat.
- **Your builds are protected.** Use a protector block, and a police officer (*carabinero*) makes sure nobody destroys other people's work.
- There are no explosions or fires.
- To talk to the admin, type `/admin <message>` in the chat.

## World details

| | |
|---|---|
| Address | `luanti.gabrielpantoja.cl:30001` |
| Base game | VoxeLibre (MineClone2) |
| Map | Valdivia pre-generated from OpenStreetMap (Arnis), `singlenode` |
| Players | Up to 20 at a time |
| Spawn | Plaza Chile |
| Configuration | [`server/config/luanti-valdivia.conf`](server/config/luanti-valdivia.conf) |
| Documentation | [`docs/02-VALDIVIA-30001/`](docs/02-VALDIVIA-30001/) (in Spanish) |

## Technology

- **Engine:** [Luanti](https://www.luanti.org) 5.18
- **Base game:** VoxeLibre (MineClone2) v0.90.1
- **Mods:** Lua, in `server/mods/` (Valdivia's mods start with `valdivia_`)
- **Infrastructure:** Docker Compose on a VPS (Oracle Cloud, ARM aarch64)

## Contributing

This repository is a distribution that bundles games, mods, libraries and media
under independent licenses. Original code and documentation are under the
[MIT license](LICENSE), unless a file or subdirectory says otherwise.
Third-party components keep their own licenses; the root MIT license does not
relicense them.

[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) has a non-exhaustive list of
the main verified components and of the assets whose license or origin is still
to be verified. Each component's own `LICENSE`, `COPYING`, `LEGAL`, README and
attribution files are authoritative.

To contribute:

- **Repository:** [GitHub](https://github.com/gabrielpantoja-cl/luanti-voxelibre-server)
- **Mods:** `server/mods/` (Lua)
- **Website:** `server/landing-page/` (HTML/CSS/JS)
- **Documentation:** `docs/`

Issues and PRs that fit an educational server for kids are welcome.

---

**See you in Valdivia!**
