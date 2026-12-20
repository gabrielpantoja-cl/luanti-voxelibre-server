# Valdivia en Luanti

**La ciudad de Valdivia, Chile, construida bloque a bloque a partir de OpenStreetMap. Se puede recorrer, construir y jugar en ella con amigos y en familia.**

> **[Sitio web](https://luanti.gabrielpantoja.cl/) | [Galería de fotos](https://luanti.gabrielpantoja.cl/galeria.html)**
>
> *A voxel recreation of Valdivia, Chile, generated from real OpenStreetMap data. Free to join on PC and Android.*

---

## Cómo entrar

1. **Instala Luanti** (gratis) en el [PC](https://www.luanti.org) (Windows, Linux o Mac) o en [Android](https://play.google.com/store/apps/details?id=net.minetest.minetest).
2. **Agrega el servidor:**
   - **Dirección:** `luanti.gabrielpantoja.cl`
   - **Puerto:** `30001`
3. Elige un nombre y una contraseña, y apareces en la **Plaza Chile**.

> iPhone y iPad: Luanti no tiene app oficial para iOS. Desde esos equipos todavía no se puede jugar.

## Qué hay en Valdivia

- **La ciudad real:** calles, plazas, edificios y ríos de Valdivia generados con [Arnis](https://github.com/louis-e/arnis) desde OpenStreetMap, a escala 1 bloque = 1 metro. Puedes buscar tu casa, tu colegio o la Costanera.
- **Cabinas de teletransporte:** cabinas rojas y un guía en el spawn llevan a los lugares conocidos de la ciudad. Desde el inventario se puede volver a **Mi casa**.
- **Autos y motos:** 10 vehículos para recorrer las calles (Vespa, Escarabajo, DeLorean y más).
- **Hotel Dreams:** un edificio de 15 pisos con discoteca, cartel directorio y una **sala gamer**.
- **Consola retro con 10 videojuegos**, entre ellos *Claudio's Game* y la **Carrera Claudio** multijugador (de 2 a 6 jugadores, con `/claudio`), además de Snake, Tetris, Breakout, Pong, 2048, Memoria, Atrapa al Topo y una **Trivia de Valdivia**. Guarda récords para todo el servidor. Se juega con teclado o con los controles táctiles del celular.
- **Ajedrez gigante y carreras de autos** con largada, checkpoints y tiempos.
- **Gente en las calles:** transeúntes y NPCs que le dan vida a la ciudad.
- **Música** en tocadiscos y en la discoteca.

## Reglas de convivencia

- El servidor es **para niños y familias**: hay que ser amable en el chat.
- **Tus construcciones están protegidas.** Usa un bloque protector, y un carabinero vigila que nadie destruya lo ajeno.
- No hay explosiones ni incendios.
- Para hablar con el administrador, escribe `/gabo <mensaje>` en el chat.

## Datos del mundo

| | |
|---|---|
| Dirección | `luanti.gabrielpantoja.cl:30001` |
| Juego base | VoxeLibre (MineClone2) |
| Mapa | Valdivia pregenerado desde OpenStreetMap (Arnis), `singlenode` |
| Jugadores | Hasta 20 a la vez |
| Spawn | Plaza Chile |
| Configuración | [`server/config/luanti-valdivia.conf`](server/config/luanti-valdivia.conf) |
| Documentación | [`docs/02-VALDIVIA-30001/`](docs/02-VALDIVIA-30001/) |

## Tecnología

- **Motor:** [Luanti](https://www.luanti.org) 5.18
- **Juego base:** VoxeLibre (MineClone2) v0.90.1
- **Mods:** Lua, en `server/mods/` (los de Valdivia empiezan con `valdivia_`)
- **Infraestructura:** Docker Compose en un VPS (Oracle Cloud, ARM aarch64)

## Contribuir

Este repositorio es una distribución que reúne juegos, mods, bibliotecas y medios
con licencias independientes. El código y la documentación originales están bajo
la [licencia MIT](LICENSE), salvo que un archivo o subdirectorio indique otra cosa.
Los componentes de terceros conservan sus propias licencias; la licencia MIT de la
raíz no los relicencia.

En [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) hay una lista, no exhaustiva,
de los componentes principales verificados y de los recursos cuya licencia o
procedencia aún falta verificar. Los archivos `LICENSE`, `COPYING`, `LEGAL`, README
y de atribución de cada componente son los que valen.

Para aportar:

- **Repositorio:** [GitHub](https://github.com/gabrielpantoja-cl/luanti-voxelibre-server)
- **Mods:** `server/mods/` (Lua)
- **Página web:** `server/landing-page/` (HTML/CSS/JS)
- **Documentación:** `docs/`

Se reciben issues y PRs que vayan con un servidor educativo para niños.

---

**¡Nos vemos en Valdivia!**
