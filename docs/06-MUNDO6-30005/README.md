# mundo6 (30005/UDP)

Mineclonia. El mundo se creó en una tablet y se importa: **nunca se genera en el servidor**.
Contenedor `luanti-mundo6-server`, config `server/config/luanti-mundo6.conf`.
Modo: creativo con daño y PvP, sin fuego ni TNT (desde 2026-12-28).
Solo el admin tiene `fly`, `fast` y `noclip`; los demás quedan con `interact,shout`.
Desplegado el 2026-12-22.

## Antes de importar (con el mundo en el Legion5)

1. Hecho (2026-12-22): `gameid = mineclonia`; todos los backends son `sqlite3`; sin mods propios.
   En la tablet el mundo se llama `h8hlijn`; al subirlo, la carpeta pasa a ser `mundo6`.
2. Hecho: Mineclonia 0.123.0 y Luanti 5.18.0, igual que el servidor.
3. Hecho: creativo sin daño, como en la tablet.
4. Jugador: en partida local se llama `singleplayer`. Su inventario y posición no pasan solos a la cuenta admin.
5. **Cuenta admin:** alojar el mundo en el Legion5 y crearla con contraseña antes de subirlo.
   `name` (en el override privado) da todos los privilegios a quien registre ese nombre primero.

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
4. Crear `server/config/private/mundo6.conf` desde `private.example/` (host y cuenta admin).
5. `scripts/build-conf.sh mundo6`
6. `docker compose up -d --no-deps luanti-mundo6 discord-notifier-mundo6`
   (`--no-deps`: no toca los otros mundos).
7. `./scripts/sync-world-mt.sh mundo6` desde el PC y commitear el espejo.

## Red

`ufw` permite 30005/udp (2026-12-21) y la Security List de Oracle Cloud también (2026-12-22).

## Cambios que requieren reiniciar otros servicios

- `/gabo` desde mundo6 necesita reiniciar `wetlands-contact-relay` (lista de mundos permitidos).
- `/mundos` muestra mundo6 en los demás mundos solo después de que cada uno se reinicie.

## Historial

- **2026-12-22:** importado y desplegado, creativo sin daño.
- **2026-12-28:** activados daño y PvP (`.conf` y `world.mt`) para que los jugadores puedan batallar;
  sigue en creativo. En `auth.sqlite` (contenedor detenido), todas las cuentas menos la del admin
  quedaron con `interact,shout`; varias tenían todos los privilegios. Respaldos previos en el home
  del VPS: `mundo6-auth.sqlite.bak-20261228` y `mundo6-world.mt.bak-20261228`.
