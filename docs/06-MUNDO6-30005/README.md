# mundo6 (30005/UDP)

Mineclonia. El mundo se creó en una tablet y se importa: **nunca se genera en el servidor**.
Contenedor `luanti-mundo6-server`, config `server/config/luanti-mundo6.conf`.
Estado al 2026-12-21: preparado en el repo, sin desplegar.

## Antes de importar (con el mundo en el Legion5)

1. Revisar `world.mt`: `gameid` (se asume `mineclonia`; si no, cambiar `CLI_ARGS` y `default_game`)
   y `backend`, `player_backend`, `auth_backend`, `mod_storage_backend`.
2. Comparar versiones: la Mineclonia de la tablet no debe ser más nueva que
   `server/games/mineclonia/` (0.123.0) ni Luanti más nuevo que 5.18.
3. Confirmar el modo de juego; el del `.conf` es provisorio (supervivencia sin PvP, fuego ni TNT).
4. Jugador: en partida local se llama `singleplayer`. Su inventario y posición no pasan solos a `gabo`.
5. **Contraseña de `gabo`:** alojar el mundo en el Legion5 y crear la cuenta `gabo` con contraseña
   (o `/setpassword gabo`) antes de subirlo. `name = gabo` da todos los privilegios a quien
   registre ese nombre primero.

## En el VPS (antes del primer arranque)

1. Copiar el mundo a `server/worlds/mundo6/` y dejarlo `1000:1000`. Sin `world.mt`,
   Luanti ignora el mount.
2. Agregar a su `world.mt`:

   ```
   load_mod_wetlands_mundos = true
   load_mod_wetlands_mineclonia_fixes = true
   load_mod_wetlands_contact = true
   load_mod_valdivia_aviso_entrada = true
   ```

3. `wetlands_contact.conf` (token de `/gabo`, fuera de git): copiarlo desde `server/worlds/67/`
   cambiando `world_name` y `world_id` a `mundo6`.
4. Crear `server/config/private/mundo6.conf` desde `private.example/`.
5. `scripts/build-conf.sh mundo6`
6. `docker compose up -d --no-deps luanti-mundo6 discord-notifier-mundo6`
   (`--no-deps`: no toca los otros mundos).
7. `./scripts/sync-world-mt.sh mundo6` desde el PC y commitear el espejo.

## Red

`ufw` permite 30005/udp (2026-12-21) y la Security List de Oracle Cloud también (2026-12-22).

## Cambios que requieren reiniciar otros servicios

- `/gabo` desde mundo6 necesita reiniciar `wetlands-contact-relay` (lista de mundos permitidos).
- `/mundos` muestra mundo6 en los demás mundos solo después de que cada uno se reinicie.
