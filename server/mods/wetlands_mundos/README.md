# wetlands_mundos

Comando interno para recordar las direcciones de los mundos del proyecto.

## Comando

```text
/mundos
```

El comando se registra en todos los mundos menos Valdivia (`30001`), que es el
unico mundo publico anunciado en la lista de servidores:

| Mundo | Puerto | Juego | `load_mod_wetlands_mundos` |
|---|---|---|---|
| Wetlands (original) | 30000 | VoxeLibre | `true` |
| Valdivia | 30001 | VoxeLibre | `false` (y el mod se salta si `port = 30001`) |
| 67 | 30002 | Mineclonia | `true` |
| CTF | 30003 | capturetheflag | `true` |
| Plano | 30004 | Mineclonia | `true` |
| Mundo6 | 30005 | Mineclonia | `true` |

El mod solo usa la API base de Luanti (sin dependencias), por eso funciona con
los tres juegos. Luanti lee `load_mod_*` del `world.mt` de cada mundo (espejos en
`server/config/world-mt/`), no del `.conf`. La lista de `/mundos` se lee al
arrancar: si se agrega un mundo, los demas lo muestran solo despues de reiniciarse.

El mod no registra nodos, texturas ni entidades. Para un mundo nuevo hay que
habilitarlo en su configuracion y en el `world.mt` correspondiente antes de
reiniciar el servidor.

## Licencia

Codigo original de Wetlands bajo MIT. Ver `LICENSE` en la raiz.
