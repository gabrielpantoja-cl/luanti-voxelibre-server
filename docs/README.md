# Documentación Wetlands — Servidor Luanti

Documentación técnica del servidor educativo Wetlands, con 5 mundos activos.

## Mundos

| Puerto | Mundo | Juego | Tipo | Creativo |
|--------|-------|-------|------|----------|
| 30000 | [Wetlands](01-ORIGINAL-30000/) | VoxeLibre | Supervivencia / Educación | No |
| 30001 | [Valdivia](02-VALDIVIA-30001/) | VoxeLibre | Ciudad OSM / Exploración | Sí |
| 30002 | [67](03-67-30002/) | Mineclonia (fork de VoxeLibre) | Supervivencia, semilla `apple`, PvP | Sí |
| 30003 | [CTF](04-CTF-30003/) | Capture The Flag (rubenwardy) | Equipos / captura la bandera | Sí |
| 30004 | [Plano](05-PLANO-30004/) | Mineclonia (fork de VoxeLibre) | Mundo plano / Construcción creativa | No |
| 30005 | [mundo6](06-MUNDO6-30005/) | Mineclonia | Importado desde tablet (en preparación) | Por definir |

Retirados (se conservan por historia): [GAELSIN](03-GAELSIN-30002/), [Plano 30003](04-PLANO-30003/), [Mineclonia](05-MINECLONIA-30004/).

## Documentación compartida ([00-SHARED/](00-SHARED/))

Solo mecánica del motor, técnicas y operaciones **agnósticas al mundo**. Ver el
[README de 00-SHARED](00-SHARED/README.md) para la nota de aplicabilidad por mundo (no todos comparten
la filosofía "sin violencia": CTF es un mundo de combate).

- [Inicio rápido](00-SHARED/quickstart/) — Cómo conectarse
- [Admin](00-SHARED/admin/) — Comandos, skins, troubleshooting
- [Config](00-SHARED/config/) — Jerarquía de config y mecánica de VoxeLibre
- [Mods](00-SHARED/mods/) — Desarrollo y guías de mods
- [Operaciones](00-SHARED/operations/) — Backups, clonar mundo, MCP
- [Web](00-SHARED/web/) — Landing page, API, nginx
- [Proyectos multi-mundo](projects/) — Iniciativas que cruzan varios mundos

## Enlaces útiles

- `<SERVER_HOST>:30000` — Wetlands
- `<SERVER_HOST>:30001` — Valdivia [Chile]
- `<SERVER_HOST>:30002` — 67
- `<SERVER_HOST>:30003` — CTF
- `<SERVER_HOST>:30004` — Plano
