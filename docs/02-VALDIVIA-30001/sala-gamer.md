# Sala Gamer del Hotel Dreams y `valdivia_gamer`

El piso 1 del Hotel Dreams (zona común) anuncia en el cartel "Rave Dreams, Sala Gamer y
más". Desde el 2026-12-19 todo lo jugable de Valdivia vive en un solo mod,
[`server/mods/valdivia_gamer`](../../server/mods/valdivia_gamer/README.md), que reemplazó a:

| Antes (mod suelto) | Ahora (módulo de `valdivia_gamer`) |
|---|---|
| `wetlands_snes` (consola, 8 juegos) | `arcade`: framework + 9 juegos, consola, máquinas, tablero |
| — | **Claudio's Game**: práctica sola y carrera de 2 a 6 en la misma sala (unificados el 2026-12-20) |
| `valdivia_juegos_muerte` | `juegos_muerte` (mismo comando y mismo archivo de estado) |
| `chess` (sin cargar) | `ajedrez` (nodos `chess:*` intactos) |
| `broom_racing` (escobas, sin cargar) | `carreras`: carreras de **autos** con postes y tiempos |

## Por qué este motor

- **Framework arcade de `wetlands_snes` como base.** Dibuja en el HUD y no toca el mapa
  OSM. Sirve a muchos jugadores a la vez, ya tenía récords y nunca tumbó el servidor.
- **Descartado: Pacmine / myArcade (ContentDB).** Usa una textura de Minetest Game
  (`wool_yellow.png`) que VoxeLibre no tiene, reescribe privilegios del jugador, estampa
  un schematic en el mapa y es un clon de Pac-Man.
- **El resto de ContentDB no sirve sin portarlo.** `myboardgames` y `deck` dependen de
  `default`, y `colour_jump` de `arena_lib`.
- **`voxelibre_tv` queda aparte**: también lo carga Wetlands y es decoración.

## Armar la sala (en el juego, admin)

Todo está en el inventario creativo:

- **Máquina Arcade** Claudio, Azul o Rosada. Ocupa 2 bloques de alto: colocas la de abajo
  y la pantalla aparece sola.
- **Tablero de Records**: placa de pared. Pasando el mouse muestra los líderes y con click
  derecho abre la tabla completa.
- **Consola Retro**: la de antes, sigue igual.
- **Ajedrez**: el bloque `chess:spawn` arma el tablero.

## Carreras de autos (zona plana bajo Valdivia)

1. Colocar un **Poste de Largada** al costado del camino. Con click derecho se le pone
   nombre de pista, por ejemplo `Costanera`.
2. Colocar los **Postes de Checkpoint** en el recorrido, con la misma pista y números
   1, 2, 3…
3. Opcional: un **Poste de Meta**. Sin meta, la pista es un circuito que termina al volver
   a la largada.
4. Probar: subirse a un auto y pasar por la largada. El cronómetro aparece arriba.

Los postes solo los coloca o rompe un admin (priv `server`) y aguantan explosiones. Las
pistas y tiempos se guardan en mod_storage. `/carreras` lista las pistas y sus récords.

## Despliegue y migración (una vez)

Orden importante: si `world.mt` sigue con `load_mod_wetlands_snes = true` y la carpeta ya
no existe, **Valdivia no arranca** (falta un mod activado). Hay que editar `world.mt` antes
de reiniciar.

1. `/deploy` normal. El pull mueve muchos archivos en `server/mods/`, así que antes hay que
   pre-chownear `server/mods`.
2. **Detener Valdivia** antes de tocar el mundo: `docker compose stop luanti-valdivia`.
3. Respaldar `mod_storage.sqlite` **fuera** de `server/worlds/`.
4. Migrar los récords de la consola, que hoy están en el mod_storage de `wetlands_snes`
   (`hs_memoria`, `hs_pong`, `hs_snake`, `hs_tetris`, `hs_topo`, `hs_trivia`):

   ```sql
   -- sqlite3 server/worlds/valdivia/mod_storage.sqlite  (con sudo)
   SELECT modname, CAST(key AS TEXT) FROM entries WHERE modname = 'wetlands_snes';
   UPDATE entries SET modname = 'valdivia_gamer' WHERE modname = 'wetlands_snes';
   SELECT modname, CAST(key AS TEXT) FROM entries WHERE modname = 'valdivia_gamer';
   ```

   Antes de la migración, `valdivia_gamer` no tiene claves (no hay choque de claves).
5. En `server/worlds/valdivia/world.mt` (sudo, dueño `1000:1000`):
   `load_mod_valdivia_gamer = true`, `load_mod_wetlands_snes = false` y
   `load_mod_valdivia_juegos_muerte = false`.
6. Verificar que el dueño de `mod_storage.sqlite` y `world.mt` siga siendo `1000:1000` y
   arrancar con `docker compose up -d luanti-valdivia`.
7. En los logs debe aparecer el warning
   `[valdivia_gamer] cargado: arcade, juegos_muerte, ajedrez, carreras (10 juegos)`.
8. Sincronizar el espejo con `./scripts/sync-world-mt.sh valdivia` y hacer commit.

Si algo falla, el rollback es devolver el respaldo de `mod_storage.sqlite`, volver
`world.mt` a como estaba y hacer `git revert` del commit del merge.

## Probar en el juego

- La consola que ya estaba colocada sigue funcionando (alias) y la tabla muestra los récords viejos.
- Claudio's Game solo: correr, caer, ver el récord en metros y volver a partir; S avisa por chat que buscas rival.
- Carrera con 2 cuentas (PC más tablet): `/claudio` en ambas, S (o joystick abajo) las dos, carrera, podio y vuelta a la práctica.
- Máquinas y tablero: colocar, abrir el menú y mirar el infotext.
- `/juegos_muerte estado` y el tablero de ajedrez.
- Pista de prueba con 2 checkpoints, recorrida en auto.
