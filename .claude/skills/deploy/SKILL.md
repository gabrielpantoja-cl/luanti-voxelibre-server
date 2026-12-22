---
name: deploy
description: "Desplegar a producción en el VPS: push, pull, reinicio del mundo y verificación. Usar con /deploy cuando Gabriel diga \"sube esto al server\", \"despliega\" o \"actualiza Valdivia\"."
argument-hint: "[original|valdivia|67|ctf|plano|mundo6]"
disable-model-invocation: true
---

# Deploy: $ARGUMENTS

`<VPS_USER>`/`<VPS_IP>` salen de `.env` (`set -a; source .env; set +a`, nunca imprimirlo).
`REPO=/home/<VPS_USER>/luanti-voxelibre-server`. Sin argumento, preguntar qué mundo.

| Mundo | Servicio | Contenedor | Puerto | Config |
|---|---|---|---|---|
| original | `luanti-server` | `luanti-voxelibre-server` | 30000 | `luanti-original.conf` |
| valdivia | `luanti-valdivia` | `luanti-valdivia-server` | 30001 | `luanti-valdivia.conf` |
| 67 | `luanti-67` | `luanti-67-server` | 30002 | `luanti-67.conf` |
| ctf | `luanti-ctf` | `luanti-ctf-server` | 30003 | `luanti-ctf.conf` |
| plano | `luanti-plano` | `luanti-plano-server` | 30004 | `luanti-plano.conf` |
| mundo6 | `luanti-mundo6` | `luanti-mundo6-server` | 30005 | `luanti-mundo6.conf` |

## 1. Pre-flight local

- `git status` limpio; si no, detenerse.
- `git log origin/main..HEAD --stat`: qué sube. Nada de `.env`, `*.sqlite` ni datos de mundos.
- Comparar `server/config/<conf>` con lo último desplegado (`git diff <HEAD del VPS>..HEAD -- ...`).
  **Solo avisar** qué ajustes cambiaron; nunca exigir valores fijos ni "corregir" la config.
- Si cambió `docker-compose.yml` en volúmenes de mods, avisar antes de seguir.

## 2. Push y estado del VPS

```bash
git push origin main
ssh <VPS_USER>@<VPS_IP> "cd $REPO && git fetch origin main && git status --short && git diff --name-only HEAD..origin/main"
```

Si hay cambios locales en el VPS, o el pull borraría algo que allá tiene modificaciones,
detenerse y mostrarlo.

## 3. Pre-chown y pull

Si el rango toca `server/mods/`, **antes** del pull (cada vez, un reinicio lo revierte):

```bash
ssh <VPS_USER>@<VPS_IP> "sudo chown -R <VPS_USER>:<VPS_USER> $REPO/server/mods"
ssh <VPS_USER>@<VPS_IP> "cd $REPO && git pull origin main"
```

Nunca `chown` sobre `server/worlds` ni `server/config`, ni `chown -R` del repo. Si el pull
falla o queda a medias: `docs/00-SHARED/operations/VPS_GIT_PULL.md`. Nunca
`git reset --hard` ni `git clean`.

## 4. Mod nuevo

Si el deploy agrega un mod, leer `.claude/skills/activar-mod/SKILL.md` y seguirla antes de
reiniciar.

## 5. Generar la config y reiniciar

Los contenedores montan `server/config/generated/luanti-<mundo>.conf`, no el `.conf`
versionado. Regenerarlo **siempre** antes de reiniciar (si falta, Docker crea un directorio en
esa ruta y el mundo no arranca):

```bash
ssh <VPS_USER>@<VPS_IP> "cd $REPO && scripts/build-conf.sh <mundo>"
```

El override privado (`server/config/private/<mundo>.conf`) existe solo en el VPS; nunca se
copia al repo. Si cambió un volumen en `docker-compose.yml`, usar `docker compose up -d
<servicio>` (recrea el contenedor) en vez de `restart`.

```bash
ssh <VPS_USER>@<VPS_IP> "cd $REPO && docker compose restart <servicio>"
ssh <VPS_USER>@<VPS_IP> "docker ps --filter name=<contenedor> --format '{{.Status}}'; docker logs --since='2m' <contenedor> 2>&1 | grep -iE 'error|warning|fatal'"
```

Informar `DEPLOY OK` o `DEPLOY FAILED` con el error concreto. `Couldn't save env meta` =
owner roto en `server/worlds` (ver VPS_GIT_PULL.md).
