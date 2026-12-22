---
name: activar-mod
description: "Activar o desactivar un mod en un mundo de producción (.conf + world.mt en el VPS + reinicio + confirmación + espejo). Usar con /activar-mod cuando Gabriel diga \"activa/apaga tal mod en Valdivia\"."
argument-hint: "<mod> <original|valdivia|67|ctf|plano|mundo6> [on|off]"
disable-model-invocation: true
---

# Activar o desactivar: $ARGUMENTS

`world.mt` es lo que manda; el `.conf` solo documenta. Contenedor y servicio de cada mundo:
tabla de `.claude/skills/deploy/SKILL.md`. Explicar el plan y pedir confirmación antes de
tocar el VPS.

1. `server/config/luanti-<mundo>.conf`: `load_mod_<mod> = true|false` (comentario en línea
   aparte). Commit, push y pull en el VPS (pre-chown si toca `server/mods`).
2. Ver la línea actual:
   `ssh <VPS_USER>@<VPS_IP> "sudo grep -n load_mod_<mod> <REPO>/server/worlds/<mundo>/world.mt"`
3. Si existe, `sudo sed -i 's/^load_mod_<mod> *=.*/load_mod_<mod> = <valor>/' .../world.mt`; si
   no, `echo 'load_mod_<mod> = <valor>' | sudo tee -a .../world.mt`.
4. `sudo stat -c '%u:%g' .../world.mt` debe seguir en `1000:1000`.
5. `docker compose restart <servicio>` y `docker logs --since=2m <contenedor>`. Confirmar con
   el log de carga a nivel `warning` o probando en el juego: la ausencia de errores no prueba
   que cargó.
6. `set -a; source .env; set +a; ./scripts/sync-world-mt.sh <mundo>` y commit de
   `server/config/world-mt/`.
