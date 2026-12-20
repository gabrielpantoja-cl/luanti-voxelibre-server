# valdivia_gamer

Todos los videojuegos de **Valdivia (puerto 30001)** en un solo mod, para la Sala
Gamer del Hotel Dreams y para el resto de la ciudad. Reemplaza a cuatro mods que
estaban sueltos: `wetlands_snes`, `valdivia_juegos_muerte`, `chess` y
`broom_racing`, este último reescrito como carreras de autos.

## Módulos

Cada módulo se apaga con una línea propia en `luanti-valdivia.conf`, sin comentario
al final de la línea: `valdivia_gamer_<modulo> = false`.

| Módulo | Qué es | Archivos |
|---|---|---|
| `arcade` | Framework de consola retro (pantalla HUD de celdas, modo inmersivo, teclado y táctil, récords) con 9 juegos, la consola, 3 máquinas arcade y el tablero de récords | `arcade/`, `claudio/`, `consola.lua`, `maquinas.lua`, `ranking.lua` |
| `juegos_muerte` | Laberinto con zombies y premio (admin: `/juegos_muerte colocar`) | `juegos_muerte.lua`, [README_juegos_muerte.md](README_juegos_muerte.md) |
| `ajedrez` | Tablero grande de ajedrez de LissoBone (GPL-3, ver `chess/LICENSE`) | `chess/` |
| `carreras` | Carreras de autos de `automobiles_pck` con largada, checkpoints, meta y mejores tiempos | `carreras.lua` |

## Juegos de la consola

Claudio's Game (solo o en carrera de 2 a 6), Snake, Tetris, Breakout, Pong, 2048, Memoria,
Atrapa al Topo y la Trivia de Valdivia. Se abren con la consola, una máquina arcade,
el control de mano o `/arcade`.

### Modo inmersivo y controles (PC, celular y tablet)

Los juegos de tiempo real (Claudio, Carrera, Snake, Tetris, Breakout y Pong) tapan
el mundo con un fondo opaco y apagan su HUD: hotbar, vida, mira, minimapa y chat.
Mientras dura el juego, el jugador no puede picar, colocar, golpear nodos, pegar ni
recibir daño, y mira al cielo. Por eso un toque en la pantalla no alcanza un bloque.
Todo eso se deshace al salir. El bloqueo envuelve `minetest.node_dig`, `node_punch`
e `item_place`, **no** `is_protected`: una negativa de `is_protected` le mandaría el
carabinero (`valdivia_policia`) a un niño que solo está tocando la pantalla.

| Acción | PC | Celular o tablet (Android) |
|---|---|---|
| Mover | WASD | Joystick |
| Saltar o acción | ESPACIO o clic | Botón SALTO o tocar la pantalla |
| Menú de la consola (volver, reiniciar, otro juego, apagar) | I (inventario) | Botón INVENTARIO |
| Salir rápido | E | Botón INVENTARIO y luego **Apagar consola** |

El menú sale en el botón de inventario porque es el único botón que el control táctil
siempre muestra. Mientras se juega, el formspec de inventario se reemplaza por el
menú y al salir vuelve el de VoxeLibre. El juego **no** se pausa con el menú abierto,
porque el servidor no sabe cuándo se abre el inventario.

La rejilla y los textos se dimensionan con `get_player_window_information`: llenan la
pantalla del PC y caben en un celular de 6". El menú, la tabla de récords y los
juegos de formspec (2048, Memoria, Topo y Trivia) se diseñaron horizontales, de unos
12,6 × 7,4, para que Luanti no los achique en un celular. Con poco alto, el menú pasa a
filas compactas con scroll. Todos tienen botones **Otro juego** y **Apagar**.

iPhone y iPad: Luanti no tiene cliente oficial para iOS.

### Claudio's Game (solo o carrera de 2 a 6)

Port de [Claudio's Game](https://games.gabrielpantoja.cl/claudios-game/): Claudio
corre solo y hay que saltar entre plataformas. ESPACIO, SALTO o un toque saltan
(mantenerlo da un salto más alto), A frena y D acelera. El núcleo (`claudio/core.lua`) no usa la API de Luanti:
el mapa sale de una semilla (Park-Miller) y la física está portada de la versión web,
escalada a celdas. Hasta el 2026-12-20 la carrera era un juego aparte.

- **Práctica**: al entrar (consola o `/claudio`) corres solo en tu propio mapa
  infinito. Al caer se guarda el récord de distancia (el único récord del juego) y
  partes de nuevo a los 1,5 s, o antes con ESPACIO.
- **Sala**: todos los que juegan Claudio están en la sala, hasta 6, y cada uno tiene un
  color (naranjo, lavanda, celeste, verde, rosado, amarillo). **S** (en el celular,
  joystick abajo) marca listo para carrera. Si estás solo, S avisa por chat que buscas
  rival (máximo una vez por minuto).
- **Partida**: cuando todos los que practican están listos (2 o más), o 15 s después de
  que haya 2 listos. Los que no estaban listos siguen practicando.
- **Carrera**: meta a 500 m. Si caes, reapareces al inicio de tu última plataforma tras
  1,2 s y quedas 0,6 s quieto parpadeando. A la derecha hay una barra de progreso por
  color, y los rivales fuera de vista aparecen como una flecha de su color en el borde.
- **Final**: cuando todos llegan, o 45 s después del primero. Podio unos 4 s (sin
  récord), aviso del ganador por chat y de vuelta a la práctica. Durante 2 s ESPACIO no
  salta el podio, para que se alcance a ver el resultado.

## Carreras de autos

Un admin (priv `server`) coloca postes al costado del camino y los configura con
click derecho:

1. **Poste de Largada**, con nombre de pista.
2. **Postes de Checkpoint**, con la misma pista y números 1, 2, 3… (se pasan en orden).
3. **Poste de Meta** (opcional). Sin meta, la pista es un circuito que termina al
   volver a la largada.

Se detecta por distancia (radio 6) y solo para quien **maneja** un auto. Bajarse
cancela la carrera. Las pistas y el top 5 de tiempos se guardan en mod_storage.

`/carreras` lista las pistas, `/carreras <pista>` muestra el top 5,
`/carreras cancelar` abandona tu carrera y `/carreras borrar <pista>` borra una (admin).

## Pruebas (sin servidor)

```bash
cd server/mods/valdivia_gamer
lua tools/test_core.lua          # mapa determinista + todo salto alcanzable (300 mapas)
lua tools/sim_carrera.lua        # bots: 1P, carrera de 4, auto-partida, abandono, sala llena
lua tools/sim_carga.lua          # init.lua completo, nodos, aliases, texturas, recetas, autos
lua tools/sim_uso.lua            # uso desde PC, 4 Android y tablet: menus, 9 juegos, carrera PC+tablet
python tools/run_luajit.py       # las 4 de arriba sobre LuaJIT 2.1 (el motor de Luanti)
python tools/check_lua.py        # sintaxis de todos los .lua
```

`sim_uso.lua` mide con tamaños de pantalla **estimados** (la fórmula del formspec de
Luanti no es pública): marca con `OJO` los textos que se salen, los botones chicos para
un dedo y las pantallas que no caben. Sirve para detectar problemas gruesos, pero no
reemplaza probar en el teléfono.

`SIM_SEED=<n>` fija el azar de `sim_carrera.lua` y `sim_uso.lua`. `SIM_TRACE=<jugador>` imprime su
runner en cada paso.

Texturas: `python tools/generate_textures.py` genera las de la consola y la pantalla,
y `python tools/generate_textures_gamer.py` las de máquinas, tablero y postes.

## Compatibilidad con el mundo

- Las consolas ya colocadas eran `wetlands_snes:console`; un alias las convierte en
  `valdivia_gamer:console`, igual con el control. `wetlands_snes` no debe cargarse.
- Los récords de la consola estaban en el mod_storage de `wetlands_snes`. Se migran
  una vez, offline, al de `valdivia_gamer` (ver `docs/02-VALDIVIA-30001/sala-gamer.md`).
- Los nodos del ajedrez conservan sus nombres `chess:*`.
- El estado de Juegos de la Muerte sigue en `valdivia_juegos_muerte_state.json`
  dentro del mundo, igual que antes.
