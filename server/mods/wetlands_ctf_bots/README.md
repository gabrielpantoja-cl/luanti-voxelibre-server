# wetlands_ctf_bots

Bots para el CTF de rubenwardy (puerto 30003), para que un jugador solo (o dos)
tenga con quién jugar. Solo se carga en `luanti-ctf.conf` + `worlds/ctf/world.mt`.

## Uso

- Al entrar (con ≤ 2 jugadores conectados) aparece solo el menú **¿Jugar con bots?**:
  rivales (0–10), compañeros (0–10), dificultad (Fácil / Normal / Difícil) y
  **Bots con pistola** (Sí, la mitad / No, solo espada).
- `/bots` vuelve a abrir el menú; `/bots off` los apaga.
- La elección se guarda (mod_storage) y se reaplica en cada partida nueva.
- Los bots funcionan con cualquier cantidad de jugadores; no se retiran al conectarse más.

## Cómo juegan

Los roles se reparten en ciclo: rivales atacante → defensor → atacante → protector;
compañeros escolta → defensor → escolta. Con 10 por equipo: 5 atacantes, 3 defensores y
2 protectores contra 7 escoltas y 3 defensores.

| Rol | Equipo | Qué hace |
|---|---|---|
| Atacante | rival | Va por la bandera enemiga y la lleva a su base; dispara a los lejanos sin detenerse |
| Protector | rival | Acompaña al bot que lleva la bandera (o a un atacante); sin atacantes, avanza |
| Escolta | tu equipo | Te sigue, o sigue al humano de tu equipo que lleva la bandera, y lo cubre |
| Defensor | ambos | Patrulla a ~7 nodos de su bandera y enfrenta a quien se acerque |

Todos persiguen a quien lleve la bandera de su equipo. Escoltas y protectores toman un
puesto distinto alrededor de su protegido y no se alejan más de 20 nodos.

## Combate

| | Fácil | Normal | Difícil |
|---|---|---|---|
| Bots con pistola | la mitad | la mitad | la mitad |
| Daño por disparo (armadura 100) | 8 | 12 | 16 |
| Segundos entre disparos | 1,6 | 1,1 | 0,8 |
| Error de puntería | 5° | 3° | 1,8° |
| Reacción antes del primer tiro | 0,7 s | 0,45 s | 0,25 s |
| Golpe de espada (% de la vida) | 5 | 8 | 12 |
| Vida del bot (de 200) | 120 | 160 | 200 |

- Con la pistola activada, la mitad de cada equipo la lleva y el resto usa solo espada;
  en cada rol hay de ambos.
- Disparan entre 4 nodos y su alcance (12 / 18 / 24); más cerca usan la espada.
- Cargador de 6 tiros y 2,5 s de recarga. Caminando, el error se duplica.
- El bot que lleva la bandera **no dispara**.
- Las balas no rompen bloques, no hay fuego amigo y no afectan a jugadores inmunes.
- Daño a jugadores: `set_hp` con `reason = {type = "set_hp"}`.
- Daño a bots: con las armas normales del CTF. Reaparecen en su base a los 8 s.
- **Bandera**: si un bot toma la tuya, el poste queda como `flag_captured_top`; si lo
  eliminas, vuelve. Si llega a su base (y su bandera está en casa), **ganan los bots**
  y empieza otra partida (`ctf_modebase.start_new_match(5)`). Si tú capturas la de
  ellos, es la captura normal del CTF.
- **Navegación**: `minetest.find_path` por tramos de ~26 nodos; si se atasca salta,
  replanifica y a los 7 s se reubica unos nodos más adelante.
- **Mapas**: con bots activos, la rotación se limita a mapas abiertos (`MAPAS_BOTS`).
  Al activar bots estando solo en otro mapa, se cambia de partida a uno de esos.
- **Log**: despliegue, jugadores eliminados y un `resumen` de combate cada 5 min.

## Mensajes (menos ruido en el chat)

- Muertes humano↔bot: van al **kill feed** del CTF (abajo a la izquierda), no al chat.
  Las de bot contra bot no se anuncian.
- Aviso de bots activos (cada partida) y "Bots desactivados": aviso en pantalla, no en el chat.
- En el chat quedan solo eventos de bandera (un bot la toma, la bandera vuelve, ganan
  los bots) y el cambio de mapa.

## Botón "Cerrar" del resumen

`cerrar_resumen.lua` agrega un botón **Cerrar** a la pantalla de puntaje
(`ctf_modebase:summary`), que en celular no se podía cerrar (no hay Esc). Envuelve
`ctf_gui.show_formspec` en vez de parchear el juego, que está en `.gitignore`.

## Detalles técnicos

- Entidades, no jugadores falsos: el CTF ignora golpes de no-jugadores
  (`features.lua` `on_punchplayer`) y la toma de bandera exige jugador.
- `static_save = false` + forceload transitorio del bloque de cada bot y de ambas
  bases (`max_forceloaded_blocks = 48` en `luanti-ctf.conf`); si un bot igual se
  descarga, el gestor lo hace reaparecer.
- Cada bot guarda el id de partida; uno de una partida vieja se borra solo.
